-- Offline level 9: the Blizzard Lua helpers, load on demand, XML and region semantics, census frames of measured kind, typed arrays, error handler, secure handlers, undocumented globals and the ButtonGroup and $parent fixes.
-- Split from the former tests/test_level9.lua by area; the helpers every area shares are in tests/level9_helpers.lua.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok
local both, helpers, handled, HB = W.both, W.helpers, W.handled, W.HB

-- === Blizzard Lua helpers (feat/l9-helpers) ===
-- Ports of getglobal, FauxScrollFrame_*, MouseIsOver, UIDropDownMenu_*, ChatEdit_InsertLink, CloseSpecialWindows, AuraUtil,
-- ItemLocation, MinimalSliderWithSteppersMixin, MenuVariants and DropdownButton:SetupMenu. Level 8 keeps the stubs (answer nothing).

helpers("level 9: getglobal and setglobal read and write a global", function()
    setglobal("CTHelperVar", 5)
    return getglobal("CTHelperVar"), CTHelperVar, getglobal("NoSuchGlobalAtAll")
end, "returned [5, 5, nil]", "returned [nil, nil]")

helpers("level 9: FauxScrollFrame offset, update and vertical scroll", function()
    local f = CreateFrame("ScrollFrame")
    local before = FauxScrollFrame_GetOffset(f)
    FauxScrollFrame_SetOffset(f, 4)
    local set = FauxScrollFrame_GetOffset(f)
    local updated
    FauxScrollFrame_OnVerticalScroll(f, 40, 16, function(self) updated = FauxScrollFrame_GetOffset(self) end)
    local show = FauxScrollFrame_Update(f, 30, 10, 16)
    local hide = FauxScrollFrame_Update(f, 5, 10, 16)
    return before, set, updated, show, hide, f:IsShown()
end, "returned [0, 4, 3, 1, nil, false]", "returned [nil, nil, nil, nil, nil, true]")

helpers("level 9: CloseSpecialWindows hides the shown frames named in UISpecialFrames", function()
    local a = CreateFrame("Frame", "CTHelperSpecialA"); a:Show()
    local b = CreateFrame("Frame", "CTHelperSpecialB")
    UISpecialFrames = { "CTHelperSpecialA", "CTHelperSpecialB" }
    local first = CloseSpecialWindows()
    local second = CloseSpecialWindows()
    return first, second, a:IsShown()
end, "returned [1, nil, false]", "returned [nil, nil, true]")

helpers("level 9: ChatEdit_InsertLink is false when no chat edit box is active", function()
    return ChatEdit_InsertLink("|cff0070dd|Hitem:6948::::::::1:::::|h[Hearthstone]|h|r"), ChatEdit_InsertLink()
end, "returned [false, false]", "returned [nil]")

test("level 9: MouseIsOver is false for a region the mouse is not over (era)", function()
    T.eq((ok(9, function() return MouseIsOver(CreateFrame("Frame")), MouseIsOver(CreateFrame("Frame"), 1, -1, -1, 1) end)), "returned [false, false]")
    T.eq((ok(8, function() return select("#", MouseIsOver(CreateFrame("Frame"))) end)), "returned [0]")
end)

helpers("level 9: UIDropDownMenu records buttons, text, width and the selected value", function()
    local dd = CreateFrame("Frame", "CTHelperDropDown", UIParent)
    local seen
    UIDropDownMenu_Initialize(dd, function(self, level, menuList)
        seen = level
        local info = UIDropDownMenu_CreateInfo()
        info.text, info.value = "One", 1
        UIDropDownMenu_AddButton(info)
        info = UIDropDownMenu_CreateInfo()
        info.text, info.value = "Two", 2
        UIDropDownMenu_AddButton(info, 1)
    end)
    UIDropDownMenu_SetWidth(dd, 100)
    UIDropDownMenu_SetSelectedValue(dd, 2)
    local text, value = UIDropDownMenu_GetText(dd), UIDropDownMenu_GetSelectedValue(dd)
    UIDropDownMenu_DisableDropDown(dd)
    local off = dd.dropDownEnabled
    UIDropDownMenu_EnableDropDown(dd)
    UIDropDownMenu_SetText(dd, "Custom")
    return seen, #dd.dropDownButtons[1], dd.dropDownButtons[1][2].text, text, value, off, dd.dropDownEnabled, UIDropDownMenu_GetText(dd), dd:GetWidth()
end, "returned [nil, 2, Two, Two, 2, false, true, Custom, 150]")

helpers("level 9: ToggleDropDownMenu opens DropDownList1 with the buttons added, as measured (gap W15)", function()
    local dd = CreateFrame("Frame", nil, UIParent, "UIDropDownMenuTemplate")
    UIDropDownMenu_Initialize(dd, function(self, level)
        local info = UIDropDownMenu_CreateInfo()
        info.text, info.value = "CTProbe A", 1
        UIDropDownMenu_AddButton(info, level)
        info = UIDropDownMenu_CreateInfo()
        info.text, info.checked = "CTProbe B", true
        UIDropDownMenu_AddButton(info, level)
    end)
    ToggleDropDownMenu(1, nil, dd, "cursor", 0, 0)
    return DropDownList1.numButtons, DropDownList1Button1:GetText(), DropDownList1:GetFrameStrata(), DropDownList1:GetNumPoints(), DropDownList1:GetHeight()
end, "returned [2, CTProbe A, FULLSCREEN_DIALOG, 1, 62]")

helpers("level 9: ShowUIPanel lays a left panel out at TOPLEFT 16, -116 and sets UIPanelLayout-defined (measured, gap W24)", function()
    local f = CreateFrame("Frame", "CTW24Panel", UIParent)
    f:SetPoint("CENTER")
    f:Hide()
    local before = f:GetAttribute("UIPanelLayout-defined")
    UIPanelWindows.CTW24Panel = { area = "left", pushable = 3, whileDead = 1 }
    ShowUIPanel(f)
    local point, rel, relPoint, x, y = f:GetPoint(1)
    local out = { tostring(before), point, tostring(rel == UIParent), relPoint, x, y, f:GetNumPoints(), tostring(f:GetAttribute("UIPanelLayout-defined")), tostring(f:IsShown()) }
    HideUIPanel(f)
    UIPanelWindows.CTW24Panel = nil
    return table.concat(out, ","), tostring(f:IsShown()), type(PixelUtil.SetStatusBarValue)
end, "returned [nil,TOPLEFT,true,TOPLEFT,16,-116,1,true,true, false, nil]")

helpers("level 9: an opened chat box is the active window and takes a link, as measured (gap W18)", function()
    local link = "|cffffffff|Hitem:6948::::::::1:::::::|h[Hearthstone]|h|r"
    local before = ChatEdit_GetActiveWindow()
    ChatFrame_OpenChat("")
    local box = ChatEdit_GetActiveWindow()
    local inserted = ChatEdit_InsertLink(link)
    return before, box:GetObjectType(), box:GetAttribute("chatType"), box:HasFocus(), box:IsShown(), inserted, box:GetText() == link
end, "returned [nil, EditBox, SAY, true, true, true, true]")

helpers("level 9: AuraUtil finds nothing on an idle character and unpacks aura data", function()
    local calls = 0
    AuraUtil.ForEachAura("player", "HELPFUL", nil, function() calls = calls + 1 end)
    local found = AuraUtil.FindAuraByName("Power Word: Fortitude", "player")
    local byPredicate = AuraUtil.FindAura(function() return true end, "player", "HARMFUL")
    local name, icon, count = AuraUtil.UnpackAuraData({ name = "A", icon = 1, applications = 2, points = {} })
    return calls, found, byPredicate, name, icon, count, AuraUtil.UnpackAuraData(nil), AuraUtil.CreateFilterString("HELPFUL", "PLAYER")
end, "returned [0, nil, nil, A, 1, 2, nil, HELPFUL|PLAYER]", "returned [0, nil, nil, nil, nil, nil, nil]")

helpers("level 9: AuraUtil.ForEachAura stops when the callback answers true", function()
    local data = { { name = "A" }, { name = "B" }, { name = "C" } }
    local real = C_UnitAuras
    local seen = {}
    C_UnitAuras = setmetatable({
        GetAuraSlots = function(_, _, _, token) if not token then return nil, 1, 2, 3 end end,
        GetAuraDataBySlot = function(_, slot) return data[slot] end,
        GetAuraDataBySpellName = function(_, n) for _, a in ipairs(data) do if a.name == n then return a end end end,
    }, { __index = real })
    AuraUtil.ForEachAura("player", "HELPFUL", nil, function(name) seen[#seen + 1] = name; return name == "B" end)
    local byName = AuraUtil.FindAuraByName("C", "player")
    C_UnitAuras = real
    return table.concat(seen, ","), byName
end, "returned [A,B, C]", "returned [, nil]")

-- AuraUtil.lua, classic_era 1.15.9.71313 and forever 1.60.1.71309: the same C_UnitAuras path on both clients (#402).
helpers("level 9: AuraUtil.ForEachAura walks the character's auras, packed or unpacked, and FindAura stops at the predicate (#402)", function(ctx)
    ctx.character({ auras = { player = { { name = "Fort", spellId = 21562, duration = 30, expires = 130, source = "player" },
        { name = "Curse", spellId = 1, harmful = true, dispelName = "Curse", source = "target" } } } })
    local names, packed, harmful = {}, {}, {}
    AuraUtil.ForEachAura("player", "HELPFUL", nil, function(name, icon, count, dispel, duration) names[#names + 1] = name .. ":" .. tostring(duration) end)
    AuraUtil.ForEachAura("player", "HELPFUL|HARMFUL", nil, function(a) packed[#packed + 1] = a.auraInstanceID .. a.name end, true)
    AuraUtil.ForEachAura("player", "HARMFUL", nil, function(name) harmful[#harmful + 1] = name end)
    local seen
    local n, _, _, dispel = AuraUtil.FindAura(function(arg1, arg2, arg3, name) seen = arg1 .. arg2 .. arg3 .. name; return name == "Curse" end, "player", "HELPFUL|HARMFUL", "a", "b", "c")
    return table.concat(names, ","), table.concat(packed, ","), table.concat(harmful, ","), n, dispel, seen
end, "returned [Fort:30, 1Fort,2Curse, Curse, Curse, Curse, abcCurse]", nil, true)

helpers("level 9: AuraUtil.SetDataProvider swaps the aura source and ClearDataProvider restores C_UnitAuras (#402)", function()
    local fake = { GetAuraDataByAuraInstanceID = function(unit, id) return { name = unit .. id } end,
        GetAuraDataBySpellName = function(_, n) return { name = n .. "!" , points = {} } end }
    AuraUtil.SetDataProvider(fake)
    local viaProvider, byName = AuraUtil.GetAuraDataByAuraInstanceID("player", 7).name, AuraUtil.FindAuraByName("X", "player")
    AuraUtil.ClearDataProvider()
    return viaProvider, byName, AuraUtil.FindAuraByName("X", "player")
end, "returned [player7, X!, nil]", nil, true)

helpers("level 9: AuraUtil compare functions order the player's auras, priority, then id (#402)", function()
    local function sorted(cmp, list) table.sort(list, cmp); local o = {} for _, a in ipairs(list) do o[#o + 1] = a.auraInstanceID end return table.concat(o, "") end
    local function A(id, t) t.auraInstanceID = id; return t end
    local default = sorted(AuraUtil.DefaultAuraCompare, { A(1, {}), A(2, { sourceUnit = "player" }), A(3, { isPriorityAura = true }), A(4, { canApplyAura = true }), A(5, { sourceUnit = "target" }) })
    local big = sorted(AuraUtil.BigDefensiveAuraCompare, { A(1, { sourceUnit = "player", expirationTime = 90 }), A(2, { sourceUnit = "target", expirationTime = 10 }), A(3, { sourceUnit = "target", expirationTime = 50 }), A(4, { sourceUnit = "target", expirationTime = 50 }) })
    local frame = sorted(AuraUtil.UnitFrameDebuffComparator, { A(1, { debuffType = 2 }), A(2, { debuffType = 1, sourceUnit = "target" }), A(3, { debuffType = 1, sourceUnit = "player" }) })
    return default, big, frame
end, "returned [23415, 3421, 321]", nil)

helpers("level 9: AuraUtil.ProcessAura sorts an aura into buff, debuff or dispel and sets its type (#402)", function()
    local T_, U = AuraUtil.AuraUpdateChangedType, AuraUtil.UnitFrameDebuffType
    local boss = { isBossAura = true, isHarmful = true, spellId = 1 }
    local debuff = { isHarmful = true, spellId = 2, sourceUnit = "target" }
    local onlyDispel = { isHarmful = true, spellId = 2 }
    local mine = { isHelpful = true, spellId = 3, sourceUnit = "player", canApplyAura = true }
    local other = { isHelpful = true, spellId = 3, sourceUnit = "target" }
    local raid = { isHarmful = true, isRaid = true, dispelName = "Magic", spellId = 4 }
    return AuraUtil.ProcessAura(nil), AuraUtil.ProcessAura({ isNameplateOnly = true, isHarmful = true }), AuraUtil.ProcessAura(boss), boss.debuffType == U.BossDebuff,
        AuraUtil.ProcessAura(debuff), debuff.debuffType == U.NonBossDebuff, AuraUtil.ProcessAura(onlyDispel, true), AuraUtil.ProcessAura(mine), mine.isBuff,
        AuraUtil.ProcessAura(other), AuraUtil.ProcessAura(debuff, false, false, true), AuraUtil.ProcessAura(raid), raid.debuffType == U.NonBossRaidDebuff,
        AuraUtil.ProcessAura({ isHarmful = true, isRaid = true, dispelName = "Magic" }, false, false, false, true), AuraUtil.IsRoleAura({ isHealerRoleAura = true }),
        T_.Dispel
end, "returned [1, 1, 2, true, 2, true, 1, 3, true, 1, 1, 4, true, 1, true, 4]", nil)

test("level 9: AuraUtil.IsPriorityDebuff names Forbearance for a paladin, and Weakened Soul for a priest on Era only (#402)", function()
    local function f(class)
        return function(ctx)
            ctx.character({ player = { class = class } })
            return AuraUtil.IsPriorityDebuff(25771), AuraUtil.IsPriorityDebuff(6788), AuraUtil.IsPriorityDebuff(1)
        end
    end
    T.eq(ok(9, f("PALADIN"), ERA), "returned [true, false, false]")
    T.eq(ok(9, f("PRIEST"), ERA), "returned [false, true, false]")
    T.eq(ok(9, f("PALADIN"), FOREVER), "returned [true, false, false]")
    T.eq(ok(9, f("PRIEST"), FOREVER), "returned [false, false, false]")
end)

test("level 9: AuraUtil carries the compare functions of each client's source: Era has two and Forever has the sorting set (#402)", function()
    local function f() return AuraUtil.DefaultAuraCompare ~= nil, AuraUtil.ExpirationAuraCompare ~= nil, AuraUtil.NameAuraCompare ~= nil, AuraUtil.GetUnitAuras ~= nil end
    T.eq(ok(9, f, ERA), "returned [true, false, false, false]")
    T.eq(ok(9, f, FOREVER), "returned [true, true, true, true]")
    local function g()
        local function A(id, t) t.auraInstanceID = id; return t end
        local function sorted(cmp, list) table.sort(list, cmp); local o = {} for _, a in ipairs(list) do o[#o + 1] = a.auraInstanceID end return table.concat(o) end
        return sorted(AuraUtil.ExpirationOnlyAuraCompare, { A(1, { expirationTime = 0 }), A(2, { expirationTime = 50 }), A(3, { expirationTime = 20 }) }),
            sorted(AuraUtil.NameOnlyAuraCompare, { A(1, { name = "b" }), A(2, { name = "a" }) }), sorted(AuraUtil.NameAuraCompare, { A(1, { name = "a" }), A(2, { name = "b", sourceUnit = "player" }) }),
            sorted(AuraUtil.AuraInstanceIDOnlyAuraCompare, { A(2, {}), A(1, {}) }), sorted(AuraUtil.ExpirationAuraCompare, { A(1, { expirationTime = 0 }), A(2, { expirationTime = 9 }) })
    end
    T.eq(ok(9, g, FOREVER), "returned [321, 21, 21, 12, 21]")
end)

helpers("level 9: AuraUtil.RefreshAuras shows a button for each aura and hides the rest (#402)", function(ctx)
    ctx.character({ auras = { player = { { name = "Fort", icon = 135987, spellId = 21562, duration = 30, expires = 130 }, { name = "Bad", icon = 1, harmful = true, dispelName = "Magic", duration = 10, expires = 20 } } } })
    local function button(name)
        local b = CreateFrame("Frame", name, UIParent)
        b.icon, b.cd = CreateFrame("Frame", name .. "Icon", UIParent), nil
        b.icon.SetTexture = function(self, t) self.tex = t end
        b.border = CreateFrame("Frame", name .. "Border", UIParent)
        b.border.SetVertexColor = function(self, r, g, bl) self.rgb = { r, g, bl } end
        b:Hide()
        return b
    end
    local frame = CreateFrame("Frame", "AUFrame", UIParent)
    local buffs = { button("AUFrameBuff1"), button("AUFrameBuff2") }
    local debuffs = { button("AUFrameDebuff1"), button("AUFrameDebuff2") }
    buffs[2]:Show()
    debuffs[2]:Show()
    AuraUtil.RefreshAuras(frame, "player", 2, nil, false, true)
    AuraUtil.RefreshAuras(frame, "player", 2, nil, false, false)
    return buffs[1]:IsShown(), buffs[1].icon.tex, buffs[2]:IsShown(), debuffs[1]:IsShown(), debuffs[1].icon.tex, debuffs[1].border.rgb ~= nil, debuffs[2]:IsShown(), frame.debuffTotal, frame.hasDispellable
end, "returned [true, 135987, false, true, 1, true, false, 1, 1]", nil, true)

-- AuraUtil.lua, classic_era 1.15.9.71313 and forever 1.60.1.71309 (#402): the debuff display table, symbol, border and dispel icon helpers.
test("level 9: AuraUtil debuff display helpers follow each client's source: Era colors the border, Forever sets atlases and a dispel icon (#402)", function()
    local function f()
        local fs = { SetText = function(s, t) s.text = t end, Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end }
        AuraUtil.SetAuraSymbol(fs, "Magic")
        local symbolOff = tostring(fs.shown) .. tostring(fs.text)
        SetCVar("colorblindMode", "1")
        AuraUtil.SetAuraSymbol(fs, "Magic")
        local symbolOn = tostring(fs.shown) .. tostring(fs.text == DEBUFF_SYMBOL_MAGIC) .. type(fs.text)
        local border = { SetVertexColor = function(s) s.colored = true end, SetAtlas = function(s, a) s.atlas = a end, Show = function(s) s.shown = true end, Hide = function(s) s.shown = false end }
        AuraUtil.SetAuraBorderAtlas(border, "Magic", true)
        local a = tostring(border.atlas) .. tostring(border.colored)
        border.atlas, border.colored = nil, nil
        AuraUtil.SetAuraBorderAtlas(border, "Unknown", true)
        local b = tostring(border.atlas) .. tostring(border.colored)
        border.atlas = nil
        AuraUtil.SetAuraBorderAtlasFromAura(border, { isHarmful = true, dispelName = "Curse" }, false)
        local c = tostring(border.shown) .. tostring(border.atlas)
        AuraUtil.SetAuraBorderAtlasFromAura(border, { isHarmful = false })
        local t = AuraUtil.GetDebuffDisplayInfoTable()
        SetCVar("colorblindMode", "0")
        return symbolOff, symbolOn, a, b, c, tostring(border.shown), t.Magic.basicAtlas, t.Magic.dispelAtlas, tostring(t.None.dispelAtlas), tostring(t.None.basicAtlas), tostring(t.Magic.dispelIconAtlas), t.Bleed.color == DEBUFF_TYPE_BLEED_COLOR
    end
    T.eq(ok(9, f, ERA), "returned [falsenil, truetruestring, niltrue, niltrue, truenil, false, ui-debuff-border-magic-noicon, ui-debuff-border-magic-icon, nil, ui-debuff-border-default-noicon, nil, true]")
    T.eq(ok(9, f, FOREVER), "returned [falsenil, truetruestring, ui-debuff-border-magic-iconnil, ui-debuff-border-default-noiconnil, trueui-debuff-border-curse-noicon, false, ui-debuff-border-magic-noicon, ui-debuff-border-magic-icon, nil, ui-debuff-border-default-noicon, RaidFrame-Icon-DebuffMagic, true]")
end)

test("level 9: AuraUtil dispel type icons and filter string checks exist on Forever only and follow its source (#402)", function()
    local function f()
        local t = { SetAtlas = function(s, a) s.atlas = a end, SetTexture = function(s, v) s.tex = v; s.atlas = nil end }
        local keep = C_Texture.GetAtlasInfo
        C_Texture.GetAtlasInfo = function(name) if name == "RaidFrame-Icon-DebuffMagic" then return { width = 1, height = 1 } end end
        AuraUtil.SetAuraDispelTypeIcon(t, "Magic")
        local known = tostring(t.atlas)
        t.tex = "unset"
        AuraUtil.SetAuraDispelTypeIcon(t, "None")
        C_Texture.GetAtlasInfo = keep
        local none = tostring(t.atlas) .. tostring(t.tex)
        local v1, v2, v3, v4 = AuraUtil.IsValidFilterString("HELPFUL|PLAYER"), AuraUtil.IsValidFilterString("HARMFUL | !PLAYER ||"), AuraUtil.IsValidFilterString("")
        local bad, why = AuraUtil.IsValidFilterString("HELPFUL|BOGUS")
        local bang, why2 = AuraUtil.IsValidFilterString("HELPFUL|!")
        return AuraUtil.GetAuraDispelTypeIcon("Poison"), tostring(AuraUtil.GetAuraDispelTypeIcon("None")), known, none, v1, v2, v3, bad, why, bang, why2
    end
    T.eq(ok(9, f, FOREVER), "returned [RaidFrame-Icon-DebuffPoison, nil, RaidFrame-Icon-DebuffMagic, nilnil, true, true, true, false, Unknown aura filter component: 'BOGUS', false, A negation prefix ('!') must be followed by a filter component.]")
    T.eq(ok(9, function() return AuraUtil.GetAuraDispelTypeIcon, AuraUtil.SetAuraDispelTypeIcon, AuraUtil.IsValidFilterString, AuraUtil.GetAuraBorderColor end, ERA), "returned [nil, nil, nil, nil]")
end)

test("level 9: AuraUtil.IsBigDefensive asks C_UnitAuras itself, not the data provider, and reads isBigDefensive of the aura first (#402)", function()
    local function f()
        local keep = C_UnitAuras.AuraIsBigDefensive
        C_UnitAuras.AuraIsBigDefensive = function(id) return id == 7 end
        AuraUtil.SetDataProvider({ AuraIsBigDefensive = function() return "provider" end })
        local r = { AuraUtil.IsBigDefensive({ spellId = 7 }), AuraUtil.IsBigDefensive({ spellId = 8 }), AuraUtil.IsBigDefensive({ spellId = 8, isBigDefensive = true }) }
        AuraUtil.ClearDataProvider()
        C_UnitAuras.AuraIsBigDefensive = keep
        return r[1], r[2], r[3]
    end
    T.eq(ok(9, f, ERA), "returned [true, false, true]")
    T.eq(ok(9, f, FOREVER), "returned [true, false, true]")
end)

test("level 9: AuraUtil.RefreshAuras tints the status overlay of a party frame, and only of a party frame (#402)", function()
    local function f(ctx)
        ctx.character({ group = { type = "party", members = { { name = "Anna", class = "PRIEST" } } },
            auras = { party1 = { { name = "Bad", icon = 1, harmful = true, dispelName = "Magic", duration = 10, expires = 20 } },
            player = { { name = "Bad", icon = 1, harmful = true, dispelName = "Magic", duration = 10, expires = 20 } } } })
        local function button(name)
            local b = CreateFrame("Frame", name, UIParent)
            CreateFrame("Frame", name .. "Icon", UIParent).SetTexture = function() end
            CreateFrame("Frame", name .. "Border", UIParent).SetVertexColor = function() end
            return b
        end
        local function frame(name)
            local fr = CreateFrame("Frame", name, UIParent)
            button(name .. "Debuff1")
            local status = CreateFrame("Frame", name .. "Status", UIParent)
            status.SetVertexColor = function(s, r, g, b) s.rgb = r .. "," .. g .. "," .. b end
            return fr, status
        end
        local pf, ps = frame("AUParty")
        local qf, qs = frame("AUPlayer")
        AuraUtil.RefreshAuras(pf, "party1", 1, nil, false, false)
        local untinted = tostring(ps.rgb)
        debuffColor = { r = 1, g = 0.5, b = 0 }
        AuraUtil.RefreshAuras(pf, "party1", 1, nil, false, false)
        AuraUtil.RefreshAuras(qf, "player", 1, nil, false, false)
        local r = tostring(ps.rgb) .. "|" .. tostring(qs.rgb)
        debuffColor = nil
        return untinted, r
    end
    T.eq(ok(9, f, ERA), "returned [nil, 1,0.5,0|nil]")
    T.eq(ok(9, f, FOREVER), "returned [nil, 1,0.5,0|nil]")
end)

helpers("level 9: ItemLocation from a bag slot and an equipment slot", function()
    local bag = ItemLocation:CreateFromBagAndSlot(0, 3)
    local eq = ItemLocation:CreateFromEquipmentSlot(16)
    local empty = ItemLocation:CreateEmpty()
    local b, s = bag:GetBagAndSlot()
    return b, s, bag:IsBagAndSlot(), bag:IsEquipmentSlot(), eq:GetEquipmentSlot(), eq:IsEquipmentSlot(), empty:HasAnyLocation(),
        bag:IsEqualTo(ItemLocation:CreateFromBagAndSlot(0, 3)), bag:IsEqualTo(eq), bag:IsEqualToBagAndSlot(0, 4), bag:IsValid() == true
end, "returned [0, 3, true, false, 16, true, false, true, false, false, false]")

helpers("level 9: MinimalSliderWithSteppersMixin keeps the value and calls OnValueChanged", function()
    local s = CreateFromMixins(MinimalSliderWithSteppersMixin)
    s:Init(5, 0, 10, 10)
    local got = {}
    s:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(owner, v) got[#got + 1] = v end, s)
    s:SetValue(7)
    s:SetValue(7)
    local lo, hi = s:GetMinMaxValues()
    return s:GetValue(), table.concat(got, ","), lo, hi, MinimalSliderWithSteppersMixin.Label.Top
end, "returned [7, 7, 0, 10, 3]")

helpers("level 9: MenuVariants has the shared constants", function()
    return MenuVariants.DisabledHighlightOpacity, type(MenuVariants.GetDefaultMenuMixin())
end, "returned [0.4, table]")

helpers("level 9: DropdownButton:SetupMenu runs the generator with a root description", function()
    local d = CreateFrame("DropdownButton", nil, UIParent)
    d:Hide()
    local order = {}
    d:SetupMenu(function(owner, root)
        order[#order + 1] = owner == d and "owner" or "other"
        root:CreateTitle("Pick")
        root:CreateButton("One", function() end)
    end)
    local shownEarly = #order
    d:GenerateMenu()
    local desc = d:GetMenuDescription()
    return shownEarly, table.concat(order, ","), desc and #desc.elements, d:HasElements(), desc.elements[2].text
end, "returned [0, owner, 2, true, One]")
test("level 9: DropdownButton:SetupMenu runs the generator at once for a shown dropdown", function()
    for _, c in ipairs(HB) do
        T.eq((ok(9, function() local n = 0; CreateFrame("DropdownButton", nil, UIParent):SetupMenu(function() n = n + 1 end); return n end, c[2])), "returned [1]", c[1])
    end
end)
test("level 8: the stubbed helpers keep answering nothing", function()
    T.eq((ok(8, function() return CreateFrame("Frame", "CTL8DD", UIParent).dropDownButtons, UIDropDownMenu_Initialize(CreateFrame("Frame", "CTL8DD2", UIParent), function() end), ItemLocation:CreateFromBagAndSlot(0, 3) end)), "returned [nil, nil]")
end)
-- === end of Blizzard Lua helpers ===

-- === load on demand (feat/l9-lod) === #400
local LOADER = FX .. "L9Loader/L9Loader_Vanilla.toc"
local function lodRun(level)
    local seen
    local r = Runner.run({ toc = LOADER, level = level, steps = { { hook = "t" } } }, { hooks = { t = function(ctx)
        local R = rawget(_G, "L9_LOADER")
        local function s(v) local o = {} for i = 1, #v do o[i] = tostring(v[i]) end return table.concat(o, "/") end
        seen = table.concat({ s(R.first), s(R.second), tostring(R.global), s(R.loaded), s(R.legacy), s(R.plain), s(R.bad), s(R.none),
            tostring(rawget(_G, "L9_LOD_CHILD")), tostring(rawget(_G, "L9_LOD_SELF")), table.concat(rawget(_G, "L9_LOD_EVENTS") or {}, ","),
            tostring(C_AddOns.IsAddOnLoaded("L9LodDep")), tostring(C_AddOns.DoesAddOnExist("L9Lod")) }, " | ")
        return seen
    end } })
    return r, r.steps[#r.steps]
end
test("level 9: LoadAddOn loads a load-on-demand sibling, its dependency first, and fires ADDON_LOADED once", function()
    local r, s = lodRun(9)
    T.ok(s.ok, tostring(s.detail))
    T.eq(s.detail:match("returned %[(.*)%]"),
        "true | true | dep first, 2 | true/true | true | false/NOT_DEMAND_LOADED | false/CORRUPT | false/MISSING | true | true | L9Lod,L9LodChild | true | true")
    local warned = false
    for _, w in ipairs(r.warnings or {}) do if w:find("L9BadLod", 1, true) then warned = true end end
    T.ok(warned, "a compile error in the load-on-demand addon is a run warning")
end)
test("level 8: LoadAddOn loads no load-on-demand addon", function()
    local _, s = lodRun(8)
    T.ok(s.ok, tostring(s.detail))
    T.ok(not s.detail:find("dep first", 1, true) and not s.detail:find("L9LodDep", 1, true), s.detail) -- level 8 answers nothing and loads nothing
    T.eq(rawget(_G, "L9_LOD_CHILD"), nil)
end)
-- === end of load on demand ===

-- fix/l9-regress-loads
test("level 9: getmetatable(f).__index of a census frame is a table of methods (EllesmereUI PixelPerfect)", function()
    local function f()
        local mk = getmetatable(SettingsPanel).__index
        local tx = getmetatable(SettingsPanel:CreateTexture()).__index
        return type(mk), type(tx.SetTexture)
    end
    T.eq(ok(9, f, FOREVER), "returned [table, function]")
    -- #410: the metatable is not protected: a library sets its own (DBM-GUI_DropDownNEW).
    T.eq(ok(9, function()
        local fr = CreateFrame("ItemButton")
        setmetatable(fr, { __index = getmetatable(fr).__index })
        return type(fr.GetFoo), type(fr._x), type(fr.Border)
    end, FOREVER), "returned [function, nil, table]")
end)

test("level 9: hooksecurefunc on a mixin method the child-frame guess took for a frame hooks it (GameMenuFrame.Layout, MoveAny)", function()
    local function f()
        local called = 0
        local ok1 = pcall(hooksecurefunc, GameMenuFrame, "Layout", function() called = called + 1 end)
        local fn = type(GameMenuFrame.Layout)
        GameMenuFrame.Layout(GameMenuFrame)
        return ok1, fn, called
    end
    T.eq(ok(9, f, FOREVER), "returned [true, function, 1]")
    -- a real child frame the addon never read as a method still errors in a hook on a non-function
    T.eq(ok(9, function() return (pcall(hooksecurefunc, {}, "Nope", function() end)) end, FOREVER), "returned [false]")
end)

-- === loop until nil (fix/l9-regress-timeouts) ===
test("level 9: a loop that reads an index-taking function until it answers nil ends at the first call", function()
    withRealData()
    local _, r = ok(9, function()
        if not GetSpecializationInfoForClassID then return "missing" end
        local n = 0
        while GetSpecializationInfoForClassID(1, n + 1) ~= nil do n = n + 1; if n > 100000 then return "endless" end end
        return n
    end)
    local detail = r.steps[#r.steps].detail
    T.eq(detail, "returned [2]") -- the measured Era values answer (1, 1) and (1, 2) and nothing after: the loop ends
end)
-- === end of loop until nil ===

test("level 9: the runner's own work while a load-on-demand addon loads is not charged to the running script (EllesmereUI timer)", function()
    local function work() for i = 1, 3000 do math.floor(i) end end
    local ok1 = H.budgeted(20000, function() work() end)
    T.ok(not ok1, "unpaused work trips a small budget")
    local ok2, err = H.budgeted(20000, function() H.budgetPaused = true; work(); H.budgetPaused = false end)
    T.ok(ok2, tostring(err))
    T.eq(H.budgetPaused, false)
    local r, s = (function()
        local rr = Runner.run({ toc = FOREVER, level = 9, steps = { { hook = "t" } } }, { hooks = { t = function() return C_AddOns.LoadAddOn("Nope") end } })
        return rr, rr.steps[#rr.steps]
    end)()
    T.ok(s.ok, tostring(s.detail))
    T.eq(H.budgetPaused, false)
end)

-- === feat/l9-docobj: documented functions that answer nilable values, tables and objects ===
test("level 9: unit queries answer for the player and for a unit that is not there (docobj)", function()
    local function f()
        return UnitHealthPercent("player"), UnitHealthPercent("target"), UnitPowerPercent("player"), UnitReaction("player", "player"),
            UnitReaction("target", "player") == nil, UnitThreatSituation("player") == nil, UnitCastingDuration("player"):IsZero(),
            UnitChannelDuration("player"):IsZero(), GetRaidTargetIndex("player") == nil, UnitTokenFromGUID(UnitGUID("player")),
            UnitTokenFromGUID("Creature-0") == nil, GetPlayerFacing(), GetXPExhaustion() == nil
    end
    T.eq(ok(9, f, FOREVER), "returned [1, 0, 0, 5, true, true, true, true, true, player, true, 0, true]") -- gap U4: a fresh Warrior has no rage
    T.eq(ok(8, function() return UnitHealthPercent("player") end, FOREVER), "returned []")
end)

-- 1006948: an item no data knows (6948 is in the recordings since feat/bar-capi, so it answers its icon).
test("level 9: the nameplate, range and item lookups answer nil and the list functions answer an empty table (docobj)", function()
    local function f()
        return C_NamePlate.GetNamePlateForUnit("target") == nil, C_Spell.IsSpellInRange(133, "target") == nil,
            C_Item.IsItemInRange(6948, "target") == nil, C_Item.GetItemIconByID(1006948) == nil, C_Spell.GetSpellCharges(133) == nil,
            #C_NamePlate.GetNamePlates(), #C_GossipInfo.GetOptions(), #C_EquipmentSet.GetEquipmentSetIDs(), #C_Spell.GetSpellPowerCost(133),
            C_UnitAuras.GetPlayerAuraBySpellID(133) == nil, C_QuestLog.GetLogIndexForQuestID(1) == nil
    end
    T.eq(ok(9, f, FOREVER), "returned [true, true, true, true, true, 0, 0, 0, 0, true, true]")
end)

test("level 9: a class colour comes from RAID_CLASS_COLORS and an unknown class has none (docobj)", function()
    local function f()
        local c = C_ClassColor.GetClassColor("DRUID")
        local none = C_ClassColor.GetClassColor("NOTACLASS")
        return c and c.r, c and c.g, none == nil, c and type(c.GetRGB)
    end
    T.eq(ok(9, f, FOREVER), "returned [1, 0.48627451062202, true, function]")
end)

test("level 9: a currency the character never earned has zero quantity (docobj)", function()
    local function f()
        local i = C_CurrencyInfo.GetCurrencyInfo(1792)
        return i.quantity, i.maxQuantity, i.discovered, C_CurrencyInfo.GetCurrencyInfo("x") == nil
    end
    T.eq(ok(9, f, FOREVER), "returned [0, 0, false, true]")
end)

test("level 9: a duration object keeps its span, a spell off cooldown has a zero one (docobj)", function()
    local function f()
        local z = C_Spell.GetSpellCooldownDuration(133)
        local dur = C_DurationUtil.CreateDuration()
        local now = GetTime()
        dur:SetTimeFromStart(now - 2, 10)
        local c = dur:Copy()
        return z:IsZero(), z:HasExpired(), z:GetRemainingDuration(), dur:GetTotalDuration(), dur:IsActive(), dur:HasExpired(),
            math.floor(dur:GetRemainingDuration() + 0.5), c:GetTotalDuration(), dur:GetEndTime() - dur:GetStartTime()
    end
    T.eq(ok(9, f, FOREVER), "returned [true, false, 0, 10, true, false, 8, 10, 10]")
end)

test("level 9: the numeric rule formatter, abbreviate config, text binding and heal calculator keep what they are given (docobj)", function()
    local function f()
        local fm = C_StringUtil.CreateNumericRuleFormatter()
        fm:AddBreakpoint({ breakpoint = 1000 })
        local cfg = CreateAbbreviateConfig({ { breakpoint = 1 } })
        local bind = C_DurationUtil.CreateDurationTextBinding()
        bind:SetExpiredText("gone")
        local calc = CreateUnitHealPredictionCalculator()
        calc:SetIncomingHealClampMode(2)
        return #fm:GetBreakpoints(), fm:FormatNumber(5), #cfg:GetAbbreviateNumberData(), bind:GetExpiredText(), bind:IsEnabled(),
            calc:GetIncomingHealClampMode(), calc:GetTotalIncomingHeals(), calc:HasSecretValues(), bind.NotAMethod == nil
    end
    T.eq(ok(9, f, FOREVER), "returned [1, 5, 1, gone, false, 2, 0, false, true]")
end)

test("level 9: a loop over the answered idle functions ends (docobj)", function()
    T.eq(ok(9, function() return IsKeyDown and IsKeyDown("A"), C_PlayerInfo.IsConnected and C_PlayerInfo.IsConnected("x") end, FOREVER),
        "returned [false, false]")
end)

-- ===== fix/l9-405: XML and region engine semantics (#405) =====
local X405 = FX .. "L9Xml405/L9Xml405_Vanilla.toc"

test("#405 level 9: a virtual root's parentArray, hidden and parentKey reach an instance that does not set them", function()
    local function f()
        local h = L9Host
        return #h.Layouts, h.Layouts[1]:IsShown(), h.Layouts[2]:IsShown(), type(h.Keyed), type(h.Own), h.Keyed ~= h.Own
    end
    T.eq(ok(9, f, X405), "returned [2, false, true, table, table, true]")
    local function g() return L9Host.Layouts, L9Host.Keyed end
    T.eq(ok(8, g, X405), "returned [nil, nil]")
end)

test("#405 level 9: a Lua CreateFrame with a template applies the template's parentArray to the parent", function()
    local function f()
        local p = CreateFrame("Frame")
        CreateFrame("Frame", nil, p, "L9RootTemplate")
        return p.Layouts and #p.Layouts, p.Layouts and p.Layouts[1]:IsShown()
    end
    T.eq(ok(9, f, X405), "returned [1, false]")
    T.eq(ok(8, f, X405), "returned [nil, nil]")
end)

test("#405 level 9: element and attribute names are read without regard to case, and DropdownButton is a Button", function()
    local function f()
        local h = L9Host
        return type(h.Lower), type(h.Lowers) == "table" and #h.Lowers, type(h.Menu), h.Menu and h.Menu:IsObjectType("Button")
    end
    T.eq(ok(9, f, X405), "returned [table, 1, table, true]")
    T.eq(ok(8, f, X405), "returned [function, false, nil, nil]")
end)

test("#405 level 9: a named texture or font string is a global with $parent filled in; level 8 sets none", function()
    local function f()
        local p = CreateFrame("Frame", "L9Named")
        local fs = p:CreateFontString("$parentText")
        local tx = p:CreateTexture("L9Tex")
        local mk = p:CreateMaskTexture("$parentMask")
        return L9NamedText == fs, fs:GetName(), L9Tex == tx, L9NamedMask == mk, tx:GetObjectType(), mk:GetObjectType()
    end
    T.eq(ok(9, f), "returned [true, L9NamedText, true, true, Texture, MaskTexture]")
    T.eq(ok(8, function() local p = CreateFrame("Frame", "L9Named"); p:CreateFontString("$parentText"); return L9NamedText end), "returned [nil]")
end)

test("#405 level 9: an EditBox has a text font string and a caret texture; level 8 has none", function()
    local function f()
        local eb = CreateFrame("EditBox")
        local a, b = eb:GetRegions()
        return eb:GetNumRegions(), a and a:GetObjectType(), b and b:GetObjectType()
    end
    T.eq(ok(9, f), "returned [2, FontString, Texture]")
    T.eq(ok(8, f), "returned [0, nil, nil]")
end)
-- === census frames of measured kind (fix/l9-410) === #410
test("fix/l9-410 level 9: a census tooltip has the tooltip model and a census frame has its widget type", function()
    local f = function()
        return type(ItemRefTooltip:NumLines()), ItemRefTooltip:GetObjectType(), type(PlayerFrame.healthBar), type(PlayerFrame._textOverlay),
            type(PlayerFrame.SetAlpha), type(PlayerFrame.UpdateSomething)
    end
    T.eq(ok(9, f, FOREVER), "returned [number, GameTooltip, nil, nil, function, function]")
    T.ok(ok(8, function() return type(PlayerFrame.healthBar) end, FOREVER):find("function", 1, true), "level 8 keeps the stub")
end)

test("fix/l9-410 level 9: a frame of unknown kind answers a function for a method-shaped key only", function()
    T.eq(ok(9, function()
        local f = CreateFrame("ItemButton")
        return type(f.count), type(f._x), type(f:GetFoo()), type(f.UpdateFoo), type(f.Border)
    end, FOREVER), "returned [nil, nil, table, function, table]")
end)
test("fix/l9-410 level 9: Minimap, a type the census lists with no method, keeps the Frame methods", function()
    T.eq(ok(9, function() return type(Minimap.SetScript), type(Minimap.HookScript), type(Minimap._x) end, FOREVER), "returned [function, function, nil]")
end)

test("fix/l9-410 level 9: a census Frame has no method of another widget type (FriendsTooltip:NumLines)", function()
    T.eq(ok(9, function() return type(FriendsTooltip.NumLines), type(FriendsTooltip.UpdateFoo), type(FriendsTooltip.SetAlpha) end, FOREVER),
        "returned [nil, function, function]")
end)

test("fix/l9-410: a registered settings category has SettingsCategoryMixin's methods", function()
    local function f()
        local c = Settings.RegisterCanvasLayoutCategory(CreateFrame("Frame"), "Spoken")
        c:SetExpanded(true)
        local sub = Settings.RegisterCanvasLayoutSubcategory(c, CreateFrame("Frame"), "Page")
        local v = Settings.RegisterVerticalLayoutCategory("V")
        v:SetShouldSortAlphabetically(true)
        return c:IsExpanded(), sub:HasParentCategory(), c:HasSubcategories(), v:ShouldSortAlphabetically(), c:GetOrder() == c:GetID(),
            sub:GetQualifiedName() ~= nil, c:CreateSubcategory("X"):GetParentCategory() == c
    end
    T.eq(ok(9, f, FOREVER), "returned [true, true, true, true, true, true, true]")
    T.eq(ok(9, f, ERA), "returned [true, true, true, true, true, false, true]") -- Era: no SETTINGS_SUBCATEGORY_FMT, no value (gap W21)
end)

test("level 9: a subcategory's qualified name is Child (Parent) on Forever and no value on Era (measured, gap W21)", function()
    local function f()
        local c = Settings.RegisterVerticalLayoutCategory("CTProbe Parent")
        local sub = c:CreateSubcategory("CTProbe Child")
        return select("#", sub:GetQualifiedName()), sub:GetQualifiedName(), c:GetQualifiedName()
    end
    T.eq(ok(9, f, FOREVER), "returned [1, CTProbe Child (CTProbe Parent), CTProbe Parent]")
    T.eq(ok(9, f, ERA), "returned [0, nil, CTProbe Parent]")
end)
test("fix/l9-410 level 9: a walk down a same-named key ends (frame.NineSlice.NineSlice)", function()
    T.eq(ok(9, function()
        local f, n = FriendsTooltip, 0
        while f.NineSlice and n < 50 do f = f.NineSlice; n = n + 1 end
        return n < 50
    end, FOREVER), "returned [true]")
end)
test("fix/l9-410 level 9: a ScrollBox answers its values (ScrollBox.lua)", function()
    local function f()
        local sb = CreateFrame("Frame", nil, UIParent, "WowScrollBoxList")
        local a, b = sb:CalculateEdgeFade()
        local before = sb:HasScrollableExtent()
        local ok1, err = pcall(sb.SetDataProvider, sb, CreateDataProvider({ 1 }))
        local view = CreateScrollBoxListLinearView(1, 2, 3, 4, 0)
        sb:Init(view)
        sb:SetDataProvider(CreateDataProvider({ "a", "b", "c" }))
        sb:ScrollToEnd()
        local p1 = sb:GetScrollPercentage()
        local c, d = sb:CalculateEdgeFade()
        sb:ScrollToBegin()
        return a, b, before, ok1, sb:GetVisibleExtentPercentage(), sb:GetDerivedScrollRange(), sb:GetDerivedExtent(), p1, c, d,
            sb:GetDataProviderSize(), sb:FindElementDataByPredicate(function(v) return v == "b" end), sb:GetScrollPercentage(),
            sb:GetTopPadding(), sb:GetRightPadding(), sb:HasEdgeFade(), sb:GetDataProvider():GetSize()
    end
    T.eq(ok(9, f, FOREVER), "returned [0, 1, false, false, 0, 0, 0, 1, 1, 0, 3, b, 0, 1, 4, false, 3]")
end)
test("fix/l9-410 level 9: a child key named ScrollBox has the ScrollBox methods", function()
    T.eq(ok(9, function()
        local sb = SettingsPanel.Container.SettingsList.ScrollBox
        return sb:CalculateEdgeFade()
    end, FOREVER), "returned [0, 1]")
end)
test("fix/l9-410 level 9: a chat frame has the font methods, a ScrollBar has its getters, a CloseButton key is a frame", function()
    T.eq(ok(9, function()
        local sb = SettingsPanel.Container.SettingsList.ScrollBar
        local c = SettingsPanel.Container
        return type(ChatFrame1.SetFont), sb:GetVisibleExtentPercentage(), sb:GetScrollPercentage(), sb:HasScrollableExtent(),
            type(c.CloseButton), type(c.ShowText), type(c.SetTitle), WorldMapFrame.questLogWidth
    end, FOREVER), "returned [function, 0, 0, false, table, table, table, 333]")
end)

test("fix/l9-410 level 9: a number getter answers 0; a stub frame is no number", function()
    T.eq(ok(9, function()
        local frame = CreateFrame("ItemButton")
        local v = frame:UpdateSomething()
        return frame:GetSettingValue(3) > 0, frame:GetValidFrameLevel("X") + 1, type(frame:GetWidth()), (pcall(function() return v + 1 end))
    end, FOREVER), "returned [false, 1, number, false]")
end)
test("fix/l9-410 level 9: a ScrollingMessageFrame and a chat frame keep ScrollingMessageFrameMixin's values", function()
    T.eq(ok(9, function()
        local m = CreateFrame("ScrollingMessageFrame")
        m:SetFading(false); m:SetMaxLines(50); m:SetTimeVisible(12)
        local c = ChatFrame2
        c:SetFading(true); c:SetFadeDuration(3)
        return m:GetFading(), m:GetMaxLines(), m:GetTimeVisible(), c:GetFading(), c:GetFadeDuration(), c:GetNumMessages(), type(c.AtBottom)
    end, FOREVER), "returned [false, 50, 12, true, 3, 0, function]")
    T.eq(ok(8, function() return type(CreateFrame("ScrollingMessageFrame").SetFading) end, FOREVER), "returned [nil]")
end)
-- === end of census frames of measured kind ===

-- ===== #407: typed arrays, spec groups, loaded item names (branch fix/l9-407) =====

test("#407 level 9: a documented non-nilable list answers a fresh empty table, level 8 answers nothing", function()
    local function f()
        local a, b = C_PartyInfo.GetAvailableLootMethods(), C_PartyInfo.GetAvailableLootMethods()
        a[1] = "x"
        local n = 0
        for _ in ipairs(b) do n = n + 1 end
        return type(a), #b, n, a ~= b
    end
    T.eq(ok(9, f, FOREVER), "returned [table, 0, 0, true]")
    T.eq(ok(8, function() return C_PartyInfo.GetAvailableLootMethods() end, FOREVER), "returned []")
end)

test("#407 level 9: GetNumSpecGroups and GetActiveSpecGroup answer 1 where the client has them", function()
    local function f() return GetNumSpecGroups and GetNumSpecGroups(), C_SpecializationInfo.GetActiveSpecGroup() end
    T.eq(ok(9, f, FOREVER), "returned [1, 1]")
    T.eq(ok(8, function() return GetNumSpecGroups and GetNumSpecGroups() end, FOREVER), "returned [nil]")
end)

test("#407 level 9: after Item:ContinueOnItemLoad a loaded item has a name, before it has none", function()
    local function f(ctx)
        local before = C_Item.GetItemNameByID(1006948)
        local item = Item:CreateFromItemID(1006948)
        local called
        item:ContinueOnItemLoad(function() called = C_Item.GetItemNameByID(1006948) end)
        ctx.advance(0)
        local name = C_Item.GetItemNameByID(1006948)
        return before, called, name, C_Item.GetItemNameByID(424242)
    end
    T.eq(ok(9, f, FOREVER), "returned [nil, Item 1006948, Item 1006948]")
    T.eq(ok(8, function(ctx)
        Item:CreateFromItemID(1006948):ContinueOnItemLoad(function() end); ctx.advance(0); return C_Item.GetItemNameByID(1006948)
    end, FOREVER), "returned []")
    local function g(ctx)
        Item:CreateFromItemID(1006948):ContinueOnItemLoad(function() end); ctx.advance(0)
        return (GetItemInfo(1006948)), (GetItemInfo(6948))
    end
    T.eq(ok(9, g, ERA), "returned [Item 1006948, Hearthstone]") -- a recorded item has its measured name
end)

test("#407 function-returns.json lists the documented arrays, and an older file without the key still loads", function()
    local _, _, arrays = H.functionReturns("forever")
    T.same(arrays["C_PartyInfo.GetAvailableLootMethods"], { 1 })
    local st, calls = { generated = {} }, nil
    rawset(_G, "C_Fake", { Rows = function() end }); st.generated["C_Fake.Rows"] = C_Fake.Rows
    T.finally(function() rawset(_G, "C_Fake", nil) end)
    local paths = dofile("tests/fake_typed.lua")(st, { ["C_Fake.Rows"] = { { "table", false, "struct" } } }, nil, nil)
    T.eq(#paths, 0, "no arrays key: a table stays nil")
end)

test("#405 level 9: a file an XML names is looked for from the addon folder when it is not beside the XML; level 8 skips it", function()
    local function f() return L9FromAddonRoot end
    local ROOTTOC = FX .. "L9Xml405/L9Xml405Root_Vanilla.toc"
    T.eq(ok(9, f, ROOTTOC), "returned [true]")
    T.eq(ok(8, f, ROOTTOC), "returned [nil]")
end)

test("#405 level 9: CreateScrollBoxListGridView keeps stride, padding and spacing; SetStrideExtent checks its argument", function()
    local function f()
        local v = CreateScrollBoxListGridView(3, 1, 2, 3, 4, 5, 6)
        v:SetElementInitializer("X", function() end)
        local bad = pcall(v.SetStrideExtent, v, 0)
        v:SetStrideExtent(40)
        return v:GetStride(), v:GetStrideExtent(), v:GetHorizontalSpacing(), v:GetVerticalSpacing(), bad, v:GetPadding().top
    end
    T.eq(ok(9, f), "returned [3, 40, 5, 6, false, 1]")
end)

test("#405 level 9: ScrollUtil drag behaviors keep what is set; there is no grid drag function", function()
    local function f()
        local sb = CreateFrame("Frame")
        local d = ScrollUtil.InitDefaultLinearDragBehavior(sb)
        d:SetReorderable(true)
        d:SetAreaIntersectMargin(4)
        local tree = ScrollUtil.InitDefaultTreeDragBehavior(sb)
        ScrollUtil.AddInitializedFrameCallback(sb, function() end, sb)
        return d:GetReorderable(), d:GetAreaIntersectMargin(), tree:GetAreaIntersectMargin(), ScrollUtil.InitDefaultGridDragBehavior
    end
    T.eq(ok(9, f), "returned [true, 4, 5, nil]")
end)

test("#405 level 9: C_Calendar answers the month SetAbsMonth names, with no events; GetNumPetSources is a count", function()
    local function f()
        C_Calendar.SetAbsMonth(2, 2024)
        local m, n = C_Calendar.GetMonthInfo(), C_Calendar.GetMonthInfo(1)
        return m.month, m.year, m.numDays, m.firstWeekday, n.month, n.numDays, C_Calendar.GetNumDayEvents(0, 1), C_PetJournal.GetNumPetSources()
    end
    T.eq(ok(9, f), "returned [2, 2024, 29, 5, 3, 31, 0, 12]") -- gap I16: 12 pet sources measured on both clients
    T.eq(ok(8, function() return C_Calendar.GetMonthInfo() end), "returned []")
end)
-- === fix/l9-409: errors that reach the error handler ===
test("an error that reaches the default handler is a warning at every level, and the step still passes (#409)", function()
    for _, lv in ipairs({ 5, 8, 9 }) do
        local r, s = at(lv, function()
            xpcall(function() error("boom409", 0) end, geterrorhandler())
            xpcall(function() error("viaxpcall409", 0) end, geterrorhandler())
            if lv == 9 then CallErrorHandler("called409") end
        end)
        local w = handled(r)
        if lv < 9 then T.eq(#w, 0, "level " .. lv .. " keeps main's report: no handler warning")
        else
            T.ok(#w >= 2, "level " .. lv .. ": " .. #w)
            T.ok(table.concat(w, "\n"):find("viaxpcall409", 1, true), "xpcall")
        end
    end
end)
test("CallErrorHandler calls the current handler; an addon's own handler gets it and nothing is warned (#409)", function()
    local seen
    local r, s = at(9, function() seterrorhandler(function(e) seen = e; return "h" end); return CallErrorHandler("mine409") end)
    T.eq(seen, "mine409")
    T.eq(#handled(r), 0)
    T.ok(s.ok, tostring(s.detail))
end)
-- === end of fix/l9-409 ===

-- === fix/l9-409 (cont.): secure handlers (#408) and template children of an intrinsic type ===
test("level 9: a SecureHandler*Template frame has SetFrameRef, Execute, WrapScript and UnwrapScript; level 8 keeps none (#408)", function()
    local function f()
        local a = CreateFrame("Frame", "CT408A", UIParent, "SecureHandlerStateTemplate")
        local b = CreateFrame("Button", "CT408B", UIParent, "SecureActionButtonTemplate")
        a:SetFrameRef("other", b)
        a:Execute([[ local o = self:GetFrameRef("other"); o:SetAttribute("hit", "x"); count = (count or 0) + 1; seen = count ]])
        a:Execute([[ owner:SetAttribute("count", count) ]])
        a:SetAttribute("_onstate-foo", [[ self:SetAttribute("seen", newstate .. stateid) ]])
        a:SetAttribute("state-foo", "on")
        a:WrapScript(b, "OnClick", [[ return false ]], [[ owner:SetAttribute("post", message) ]])
        local clicked = 0
        local h, pre = a:UnwrapScript(b, "OnClick")
        return tostring(b:GetAttribute("hit")), a:GetAttribute("seen"), a:GetAttribute("count"), h == nil and "nowrap" or "wrapped"
    end
    local d9, r9 = ok(9, f, FOREVER)
    T.eq(d9, "returned [x, onfoo, 1, wrapped]")
    T.eq(#handled(r9), 0)
    local _, s8 = at(8, f, FOREVER)
    T.ok(not s8.ok and tostring(s8.detail):find("SetFrameRef", 1, true), tostring(s8.detail))
end)

test("level 9: a wrapped click runs the pre snippet, can block the handler, and an unwrap restores it (#408)", function()
    local d = ok(9, function()
        local a = CreateFrame("Frame", "CT408H", UIParent, "SecureHandlerBaseTemplate")
        local b = CreateFrame("Button", "CT408C", UIParent, "SecureActionButtonTemplate")
        local ran = 0
        b:SetScript("OnClick", function() ran = ran + 1 end)
        a:WrapScript(b, "OnClick", [[ if button == "RightButton" then return false end ]])
        b:GetScript("OnClick")(b, "LeftButton", false)
        b:GetScript("OnClick")(b, "RightButton", false)
        local header, pre = a:UnwrapScript(b, "OnClick")
        b:GetScript("OnClick")(b, "RightButton", false)
        return ran, header == a, pre ~= nil
    end, FOREVER)
    T.eq(d, "returned [2, true, true]")
end)

test("level 9: a snippet error goes to the error handler as a warning and the caller goes on (#408)", function()
    local d, r = ok(9, function()
        local a = CreateFrame("Frame", "CT408E", UIParent, "SecureHandlerBaseTemplate")
        a:Execute([[ nosuchfunction() ]])
        return "went on"
    end, FOREVER)
    T.eq(d, "returned [went on]")
    T.eq(#handled(r), 1)
end)

test("level 9: SetFrameRef is refused in combat and for a frame that is no frame (#408)", function()
    local d = ok(9, function()
        local a = CreateFrame("Frame", "CT408F", UIParent, "SecureHandlerBaseTemplate")
        local ok1, e1 = pcall(a.SetFrameRef, a, "x", "notaframe")
        return tostring(ok1), tostring(e1):find("Invalid reference frame", 1, true) and "invalid" or tostring(e1)
    end, FOREVER)
    T.eq(d, "returned [false, invalid]")
end)

test("level 9: SetAttributeNoHandler sets the attribute and runs no script (#408)", function()
    local d = ok(9, function()
        local f = CreateFrame("Frame", "CT408N", UIParent)
        local n = 0
        f:SetScript("OnAttributeChanged", function() n = n + 1 end)
        f:SetAttributeNoHandler("k", 5)
        return f:GetAttribute("k"), n
    end, FOREVER)
    T.eq(d, "returned [5, 0]")
end)

test("level 9: UIDropDownMenuTemplate has its Button child; level 8 keeps the old entry (#408)", function()
    local function f()
        CreateFrame("Frame", "CT408D", UIParent, "UIDropDownMenuTemplate")
        local b = _G.CT408DButton
        return b ~= nil and b.GetObjectType ~= nil, b and b:GetObjectType()
    end
    local d9 = ok(9, f, FOREVER)
    T.ok(d9:find("true", 1, true), d9)
    local _, s8 = at(8, f, FOREVER)
    T.ok(s8.ok and tostring(s8.detail):find("returned [false", 1, true), tostring(s8.detail))
end)
-- === end of fix/l9-409 (cont.) ===
-- === feat/l9-undoc: undocumented globals (wiki signatures, tools/clients/undocumented-returns.json) ===
test("level 9: an undocumented number answers its typed default, level 8 answers nothing (feat/l9-undoc)", function()
    local function f() return GetParryChance(), GetCritChance() end
    T.eq(ok(9, f), "returned [0, 0]")
    T.eq(ok(8, f), "returned [nil]")
end)

test("level 9: an undocumented function the wiki lists with no return counts as answered, marked defaulted (feat/l9-undoc)", function()
    local _, r = ok(9, function() return AcceptDuel() end)
    local found
    for _, e in ipairs(r.emptyCalls or {}) do if e.name == "AcceptDuel" then found = e end end
    T.ok(found and found.defaulted, "defaulted entry")
end)

test("level 9: an undocumented lookup by index or by id stays a stub, so a loop that reads until nil ends (feat/l9-undoc)", function()
    T.eq(ok(9, function() return GetLootSlotLink(1), GetAchievementInfo and GetAchievementInfo(5) end), "returned [nil, nil]")
end)

test("level 9: a naked idle character has no gear, no auras, no quests, no form and no gold (feat/l9-undoc)", function()
    local function f()
        return GetInventoryItemLink("player", 16), GetInventoryItemID("player", 16), GetInventoryItemTexture("player", 16),
            UnitAura("player", 1), GetNumQuestLogEntries(), GetShapeshiftForm(), GetNumShapeshiftForms(), GetMoney()
    end
    T.eq(ok(9, f), "returned [nil, nil, nil, nil, 0, 0, 0, 0]")
end)

test("level 9: CombatLogGetCurrentEventInfo answers the payload of the last combat log event a hook fired (feat/l9-undoc)", function()
    local function f(ctx)
        local before = { CombatLogGetCurrentEventInfo() }
        ctx.fire("COMBAT_LOG_EVENT_UNFILTERED", 1, "SPELL_DAMAGE", false, "guid")
        local a, b, c, d = CombatLogGetCurrentEventInfo()
        return #before, a, b, c, d
    end
    T.eq(ok(9, f), "returned [0, 1, SPELL_DAMAGE, false, guid]")
end)

test("level 9: an undocumented nilable value stays nil: the first return of UnitSelectionColor is a number, a link is not (feat/l9-undoc)", function()
    T.eq(ok(9, function() return UnitSelectionColor("player") end), "returned [0, 0, 1, 1]") -- the measured Era answer (tools/clients/measured-values.json)
end)

test("the undocumented data has the raid profile, chat window position and static constants globals, each answered as nothing (#413)", function()
    for _, client in ipairs({ "era", "forever" }) do
        local u = H.undocumentedReturns(client)
        for _, name in ipairs({ "SetRaidProfileOption", "SetRaidProfileSavedPosition", "SetChatWindowSavedPosition", "SetChatWindowSavedDimensions", "RegisterStaticConstants" }) do
            T.ok(u.voids[name], client .. " " .. name .. " is a void")
        end
    end
    local f = function()
        SetChatWindowSavedPosition(1, "TOPLEFT", 0, 0); SetChatWindowSavedDimensions(1, 400, 120); SetRaidProfileOption("Primary", "keepGroupsTogether", true)
        SetRaidProfileSavedPosition("Primary", false, "TOP", 0, "BOTTOM", 0); RegisterStaticConstants({})
        return "done"
    end
    T.eq(ok(9, f), "returned [done]")
end)

test("the undocumented data file reads in the shape the harness expects", function()
    local u = H.undocumentedReturns("era")
    T.same(u.returns.GetMoney, { { "number", false } })
    T.ok(u.voids.CloseLoot, "a function with no return is a void")
    T.ok(u.voids.GetLootSlotLink == nil, "an index lookup stays a stub")
    T.ok(u.voids.GetInventoryItemLink, "a function whose returns can all be nil answers nothing")
    T.ok(not u.voids.GetMoney, "a number that cannot be nil is typed")
    T.same(u.args.GetLootSlotLink, { { "index", "number" } })
    T.eq(#H.undocumentedReturns("nothing").returns, 0)
end)
-- === end of feat/l9-undoc ===

-- === AllowLoadGameType on each client (fix/l9-406) ===
test("AllowLoadGameType: Forever reads camelot, forever and mainline but not standard; the companion TOC loads what the wiki says (#406)", function()
    local toc = assert(io.open("tools/ctprobe/CTProbeGameType/CTProbeGameType_Camelot.toc")):read("*a")
    local function loaded(client)
        local set = {}
        for line in toc:gmatch("[^\r\n]+") do
            if line:find("^Types") then
                local kept = H.tocLine(line, client)
                if kept then set[line:match("Types\\(%a+)%.lua")] = true end
            end
        end
        return set
    end
    local f = loaded("forever")
    for _, k in ipairs({ "camelot", "forever", "mainline", "notstandard", "nosuchtype" }) do T.ok(f[k], "forever loads " .. k) end
    for _, k in ipairs({ "standard", "classic", "vanilla", "tbc", "wrath", "cata", "mists" }) do T.ok(not f[k], "forever skips " .. k) end
    local e = loaded("era")
    -- gap H1, measured (CTProbe: Era 1.15.9.71313, Forever 1.60.1.71309): Era does not know forever and camelot, so a file that names only them loads
    for _, k in ipairs({ "classic", "vanilla", "notstandard", "nosuchtype", "forever", "camelot" }) do T.ok(e[k], "era loads " .. k) end
    for _, k in ipairs({ "standard", "mainline", "tbc", "wrath", "cata", "mists" }) do T.ok(not e[k], "era skips " .. k) end
end)
test("AllowLoadGameType: a file for standard only is skipped on Forever (the DBM LibKeystone line)", function()
    T.eq(H.tocLine("Libs\\LibKeystone\\LibKeystone.lua [AllowLoadGameType standard]", "forever"), nil)
end)
-- === end of AllowLoadGameType ===

-- gap H7, measured (CTProbe companion CTProbeQuirks: Era 1.15.9.71313, Forever 1.60.1.71309): a TOC line whose file is missing is skipped and the next line loads, a
-- path with a forward slash loads, XML tags and attributes read in any case, an XML file in a folder finds a file named from the addon folder, and an extension in
-- upper case (real.LUA) runs the file again.
test("the CTProbeQuirks companion loads in the order the game ran it (gap H7)", function()
    local order = "afterMissing,real,tocForwardSlash,xmlMixedCaseTag,xmlUpperCaseAttribute,xmlRootPathInSubfolder,xmlNamesFileInRoot,xmlRootPathBesideXml,xmlNamesFileBesideXml,real"
    local f = function() return table.concat(CTProbeQuirks.order, ",") end
    T.eq(ok(9, f, "tools/ctprobe/CTProbeQuirks/CTProbeQuirks_Vanilla.toc"), "returned [" .. order .. "]")
    T.eq(ok(9, f, "tools/ctprobe/CTProbeQuirks/CTProbeQuirks_Camelot.toc"), "returned [" .. order .. "]")
end)

-- === lower-case <script> and <include> in XML (fix/l9-406) ===
-- DBM's LibLatency.xml and LibDurability.xml are written <script file=...>; DBM-Core needs both libraries, and the game loads them.
test("level 9: <ui>, <script> and <include> in lower case load their files; level 8 skips them", function()
    local f = function() return L9LOWER end
    T.eq(ok(9, f, FX .. "L9LowerXml/L9LowerXml_Vanilla.toc"), "returned [11]")
    T.eq(ok(8, f, FX .. "L9LowerXml/L9LowerXml_Vanilla.toc"), "returned [nil]")
end)
-- === end of lower-case XML tags ===

-- === ButtonGroup (fix/l9-406) ===
test("level 9: CreateRadioButtonGroup selects one button at a time and fires Selected and Unselected; level 8 answers nothing", function()
    local f = function()
        local g = CreateRadioButtonGroup()
        local a, b = CreateFrame("Button"), CreateFrame("Button")
        for _, x in ipairs({ a, b }) do -- a template button: the mixin and its OnClick
            for k, v in pairs(SelectableButtonMixin) do x[k] = v end
            x:SetScript("OnClick", x.OnClick)
        end
        g:AddButton(a); g:AddButton(b)
        local log = {}
        g:RegisterCallback("Selected", function(_, btn, i) log[#log + 1] = "S" .. i end)
        g:RegisterCallback("Unselected", function(_, btn, i) log[#log + 1] = "U" .. i end)
        g:SelectAtIndex(1); g:SelectAtIndex(2)
        a:GetScript("OnClick")(a) -- a click on the first button selects it
        local before = #g:GetSelectedButtons()
        a:GetScript("OnClick")(a) -- the selected button cannot be deselected in a radio group
        return table.concat(log, ",") .. " n=" .. before .. "/" .. #g:GetSelectedButtons() .. " " .. tostring(g:GetButtonIndex(b))
    end
    T.eq(ok(9, f), "returned [S1,U1,S2,U2,S1 n=1/1 2]")
    local _, s = at(8, f)
    T.ok(not (s.detail or ""):find("S1", 1, true), "level 8 keeps the stub")
end)
-- === end of ButtonGroup ===

-- === $parent in a CreateFrame name (fix/l9-406) ===
test("level 9: CreateFrame fills in $parent from the nearest named ancestor; level 8 keeps the literal name", function()
    local f = function()
        local top = CreateFrame("Frame", "L9Top", UIParent)
        local wrap = CreateFrame("Frame", nil, top)
        local child = CreateFrame("ScrollFrame", "$parentBox", wrap)
        local fs = child:CreateFontString("$parentText", "OVERLAY")
        return tostring(child:GetName()) .. " " .. type(_G.L9TopBox) .. " " .. type(_G["$parentBox"]) .. " " .. tostring(_G.L9TopBoxText == fs)
    end
    T.eq(ok(9, f), "returned [L9TopBox table nil true]")
    T.eq(ok(8, f), "returned [$parentBox nil table false]")
end)
-- === end of $parent ===
-- feat/ctprobe-shapes: the harvested items (tools/recordings/<client>-items.json) reach env.data.items, the shape the level 9 loaded item names read.
test("feat/ctprobe-shapes: H.harvestData reads <client>-items.json beside maps and spells", function()
    local dir = os.tmpname(); os.remove(dir); os.execute("mkdir -p " .. dir)
    local f = assert(io.open(dir .. "/era-items.json", "w")); f:write('{"format":1,"client":"era","build":"1","items":{"6948":{"name":"Hearthstone","icon":134414}}}'); f:close()
    local data = H.harvestData("era", { dir })
    T.eq(data.items[6948].name, "Hearthstone"); T.eq(data.items[6948].icon, 134414)
    os.execute("rm -rf " .. dir)
end)

test("#403 level 9: UIDropDownMenu button click, SetSelectedName, DropdownButton Pick/Rotate, MinimalSlider steppers, and ChatEdit_ActivateChat", function()
    local function f()
        -- UIDropDownMenu
        local dd = CreateFrame("Frame", "CT403DD", UIParent, "UIDropDownMenuTemplate")
        local picked
        UIDropDownMenu_Initialize(dd, function(self, level)
            local info = UIDropDownMenu_CreateInfo()
            info.text = "Alpha"; info.value = "a"; info.arg1 = 42
            info.func = function(_, a1) picked = a1 end
            UIDropDownMenu_AddButton(info, level)
        end)
        ToggleDropDownMenu(1, nil, dd)
        DropDownList1Button1:Click()
        UIDropDownMenu_SetSelectedName(dd, "Alpha")
        local ddName = UIDropDownMenu_GetSelectedName(dd)
        -- DropdownButton
        local d = CreateFrame("DropdownButton", nil, UIParent)
        local cur = "One"
        d:SetupMenu(function(_, root)
            root:CreateRadio("One", function() return cur == "One" end, function() cur = "One" end)
            root:CreateRadio("Two", function() return cur == "Two" end, function() cur = "Two" end)
        end)
        d:OpenMenu()
        local wasOpen = d:IsMenuOpen()
        d:Pick("Two")
        local afterPick = cur
        d:Rotate(1)
        local afterRotate = cur
        -- MinimalSliderWithSteppers
        local sl = CreateFrame("Frame", nil, UIParent)
        Mixin(sl, MinimalSliderWithSteppersMixin)
        sl:OnLoad()
        sl:Init(5, 0, 10, 10)
        sl.Forward:Click()
        local v1 = sl:GetValue()
        sl.Back:Click()
        local v2 = sl:GetValue()
        -- ChatEdit_ActivateChat + ChatEdit_InsertLink
        ChatEdit_ActivateChat(ChatFrame1EditBox)
        local inserted = ChatEdit_InsertLink("|cff00ff00[Link]|r")
        local active = ChatEdit_GetActiveWindow() == ChatFrame1EditBox
        ChatEdit_DeactivateChat(ChatFrame1EditBox)
        return picked, ddName, wasOpen, d:IsMenuOpen(), afterPick, afterRotate, v1, v2, inserted, active
    end
    T.eq(ok(9, f, FOREVER), "returned [42, Alpha, true, false, Two, One, 6, 5, true, true]")
end)

test("#404 level 9: C_AddOns.LoadAddOn loads known Blizzard_* LoD addons and fires ADDON_LOADED", function()
    local function f()
        local loaded = {}
        local fr = CreateFrame("Frame")
        fr:RegisterEvent("ADDON_LOADED")
        fr:SetScript("OnEvent", function(_, _, name) loaded[#loaded + 1] = name end)
        local ok1 = C_AddOns.LoadAddOn("Blizzard_MacroUI")
        local ok2 = C_AddOns.IsAddOnLoaded("Blizzard_MacroUI")
        local ok3, why = C_AddOns.LoadAddOn("Blizzard_Nothing")
        return ok1, ok2, ok3, why, table.concat(loaded, ",")
    end
    T.eq(ok(9, f, FOREVER), "returned [true, true, false, MISSING, Blizzard_MacroUI]")
end)

test("#377 level 9: ScrollBox lays out row frames on SetDataProvider and provider mutations", function()
    local function f()
        local sb = CreateFrame("Frame", nil, UIParent, "WowScrollBoxList")
        local view = CreateScrollBoxListLinearView(0, 0, 0, 0, 0)
        local resets = 0
        view:SetElementExtent(24)
        view:SetElementInitializer("Frame", function(frame, elem) frame._label = elem.name end)
        view:SetElementResetter(function() resets = resets + 1 end)
        sb:Init(view)
        local a, b = { name = "Alpha" }, { name = "Beta" }
        local dp = CreateDataProvider({ a, b })
        sb:SetDataProvider(dp)
        local seen = {}
        sb:ForEachFrame(function(fr, data) seen[#seen + 1] = fr._label .. ":" .. fr:GetHeight() .. ":" .. data.name end)
        local fB = sb:FindFrame(b)
        local idxB = sb:FindFrameElementDataIndex(fB)
        local fPred = sb:FindFrameByPredicate(function(fr) return fr._label == "Alpha" end)
        dp:Insert({ name = "Gamma" })
        local countAfter = sb:GetFrameCount()
        local beginIdx, endIdx = sb:GetDataIndexBegin(), sb:GetDataIndexEnd()
        sb:Flush()
        return table.concat(seen, ","), fB and fB:GetElementData().name, idxB, fPred and fPred._label, countAfter, beginIdx, endIdx, resets > 0, sb:GetFrameCount()
    end
    T.eq(ok(9, f, FOREVER), "returned [Alpha:24:Alpha,Beta:24:Beta, Beta, 2, Alpha, 3, 1, 3, true, 0]")
end)

test("#377 level 8/9: dependency SavedVariables can be seeded in savedVariables and cross-folder XML includes load", function()
    local dir = W.tmpTree({
        ["DepAddon/DepAddon_Vanilla.toc"] = "## Interface: 11509\n## SavedVariables: DepAddonDB\nDep.lua\n",
        ["DepAddon/Dep.lua"] = "local f = CreateFrame('Frame'); f:RegisterEvent('ADDON_LOADED'); f:SetScript('OnEvent', function(_, _, n) if n == 'DepAddon' then DEP_SEEN = DepAddonDB and DepAddonDB.flag or 'empty' end end)\n",
        ["DepAddon/Shared.xml"] = "<Ui><Script>SIBLING_XML_RAN = true</Script></Ui>\n",
        ["MainAddon/MainAddon_Vanilla.toc"] = "## Interface: 11509\n## Dependencies: DepAddon\n## SavedVariables: MainAddonDB\n..\\DepAddon\\Shared.xml\nMain.lua\n",
        ["MainAddon/Main.lua"] = "local f = CreateFrame('Frame'); f:RegisterEvent('ADDON_LOADED'); f:SetScript('OnEvent', function(_, _, n) if n == 'MainAddon' then MAIN_SEEN = tostring(DEP_SEEN) .. ':' .. tostring(SIBLING_XML_RAN) .. ':' .. tostring(MainAddonDB and MainAddonDB.ok) end end)\n",
    })
    local r = Runner.run({
        toc = dir .. "/MainAddon/MainAddon_Vanilla.toc",
        level = 9,
        savedVariables = { DepAddonDB = { flag = "seeded" }, MainAddonDB = { ok = true } },
        steps = { { hook = "check" } },
    }, { hooks = { check = function() return _G.MAIN_SEEN end } })
    local last = r.steps[#r.steps]
    T.ok(last and last.ok, tostring(last and last.detail))
    T.eq(last.detail, "returned [seeded:true:true]")
end)

W.finish()
