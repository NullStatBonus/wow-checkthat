-- Offline level 9: CTProbe v17 recordings and the state models of the last calls addons make.
-- Split from the former tests/test_level9.lua by area; the helpers every area shares are in tests/level9_helpers.lua.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok
local both, withMeasured, J, withState, REC, tmpTree, final = W.both, W.withMeasured, W.J, W.withState, W.REC, W.tmpTree, W.final

-- ==== feat/l9-v17-consumers: CTProbe v17 recordings (tests/fake_recorded.lua, tests/fake_measured.lua) ====
-- The fixtures are small and invented (tests/fixtures/Level9Rec, tests/fixtures/measured-values-v17.json); the real recordings are not in the tests.
local MV17 = "tests/fixtures/measured-values-v17.json"

test("feat/l9-v17-consumers: a recorded atlas answers its size and coordinates; level 8 and an unrecorded atlas keep the 16 by 16 stub", function()
    local function f()
        local a = C_Texture.GetAtlasInfo("Fixture-Icon")
        local other = C_Texture.GetAtlasInfo("Not-Recorded")
        return a.width, a.height, a.rawSize.x, a.rightTexCoord, a.file, other and other.width
    end
    T.eq(ok(9, f, nil, REC), "returned [24, 32, 24, 0.5, 12345, 16]")
    T.eq(ok(8, f, nil, REC), "returned [16, 16, 16, 1, 0, 16]")
    T.eq(ok(9, function() return C_Texture.GetAtlasInfo("fixture-icon").height end, nil, REC), "returned [32]", "the name is not case sensitive")
    T.eq(ok(9, f), "returned [16, 16, 16, 1, 0, 16]", "no recording: the answer before")
end)

test("feat/l9-v17-consumers: SetAtlas with useAtlasSize takes the recorded atlas size, and the markup helper reads it", function()
    local function f()
        local t = CreateFrame("Frame"):CreateTexture()
        t:SetAtlas("Fixture-Icon")
        local plain = t:GetWidth()
        t:SetAtlas("Fixture-Icon", true)
        return plain, t:GetWidth(), t:GetHeight(), t:GetAtlas()
    end
    T.eq(ok(9, f, nil, REC), "returned [0, 24, 32, Fixture-Icon]")
    T.eq(ok(9, function() return CreateAtlasMarkupWithAtlasSize("Fixture-Icon", 1, 2, nil, nil, nil, 2) end, FOREVER, REC), "returned [|A:Fixture-Icon:64:48:1:2|a]")
end)

for _, client in ipairs({ ERA, FOREVER }) do
    for _, recorded in ipairs({ false, true }) do
        test(client .. " configured spell flags override idle answers, recordings=" .. tostring(recorded), function()
            if recorded then withRealData() end
            final(function(ctx, st)
                local function usable(id, expected, mana)
                    local function check(...)
                        T.eq(select("#", ...), 2)
                        T.eq(select(1, ...), expected, "usable")
                        T.eq(select(2, ...), mana, "insufficient power")
                    end
                    check(C_Spell.IsSpellUsable(id))
                end
                local idle, power = C_Spell.IsSpellUsable(133)
                local previous, match = st.onMeasured
                st.onMeasured = function(path, kind)
                    if path == "C_Spell.IsSpellHarmful" then match = kind end
                end
                for _, id in ipairs({ 2, "player", "target" }) do
                    usable(id, false, false)
                    T.eq(C_Spell.IsSpellPassive(id), false)
                    T.eq(C_Spell.IsSpellHelpful(id), false)
                    T.eq(C_Spell.IsSpellHarmful(id), false)
                end
                st.onMeasured = previous
                if recorded then T.eq(match, "exact", "single target argument") end
                local spell = { id = 133, name = "Fixture", noMana = true, harmful = false, helpful = true }
                local function update()
                    ctx.character({ spellbook = { tabs = { { spells = { spell } } } } })
                end
                update()
                usable(133, false, true)
                usable("Fixture", false, true)
                T.eq(C_Spell.IsSpellHarmful(133), false)
                T.eq(C_Spell.IsSpellHelpful("Fixture"), true)
                spell.noMana, spell.passive = false, true
                update()
                usable(133, false, false)
                T.eq(C_Spell.IsSpellPassive(133), true)
                spell.passive, spell.disabled = false, true
                update()
                T.eq(C_Spell.IsSpellPassive(133), false)
                usable(133, false, false)
                local frame, seen = CreateFrame("Frame"), {}
                frame:RegisterEvent("SPELL_UPDATE_USABLE")
                frame:SetScript("OnEvent", function() seen[#seen + 1] = J(C_Spell.IsSpellUsable(133)) end)
                spell.disabled = false
                update()
                update()
                spell.noMana = true
                update()
                T.eq(table.concat(seen, ","), "true|false,false|true")
                usable(133, false, true)
                ctx.character({ spellbook = { tabs = {} } })
                if recorded then
                    usable(133, idle, power)
                    T.eq(C_Spell.IsSpellHarmful(133), true)
                end
            end, client)
        end)
    end
end

test("feat/l9-v17-consumers: spell flags and text come from the recording; an unrecorded spell keeps the old answer", function()
    local function f()
        return IsPassiveSpell(1001), IsHarmfulSpell(1002), IsHelpfulSpell(1001), SpellHasRange(1001), IsAutoRepeatSpell(1002), GetSpellSubtext(1001),
            GetSpellDescription and GetSpellDescription(1001), (GetSpellBaseCooldown(1001)), select(2, GetSpellBaseCooldown(1001)), GetSpellPowerCost(1001)[1].cost,
            (IsPassiveSpell(99999999)) -- an id neither the fixture nor the bundled Era recording has
    end
    T.eq(ok(9, f, nil, REC), "returned [true, true, true, true, true, Rank 3, Fixture spell text, 6000, 1500, 25, false]")
    T.eq(ok(9, function() return IsPassiveSpell(1001, "spell") end, nil, REC) ~= "returned [true]", true, "a spell book slot is not a spell id")
    T.eq(ok(9, function() return GetSchoolString(4), GetSchoolString(1) end, nil, REC), "returned [Fire, Physical]")
    -- gap S10: a mask of several schools has the recorded name in C_Spell too (Era and Forever answer "Holystrike" for 3)
    T.eq(ok(9, function() return C_Spell.GetSchoolString(3), C_Spell.GetSchoolString(4), C_Spell.GetSchoolString(64) end, nil, REC), "returned [Holystrike, Fire, Arcane]")
    T.eq(ok(8, function() return IsPassiveSpell(1001) end, nil, REC), "returned []")
end)

test("feat/l9-v17-consumers: Era talents come from the recorded trees with no points until the character has some", function()
    local function f()
        local _, name, _, _, spent, bg = GetTalentTabInfo(1)
        local tn, ti, tier, col, rank, max, avail, _, _, exc = GetTalentInfo(1, 2)
        local pt, pc = GetTalentPrereqs(1, 2)
        return GetNumTalentTabs(), name, spent, bg, GetNumTalents(1), tn, tier, col, rank, max, exc, avail, pt, pc
    end
    T.eq(ok(9, f, nil, REC), "returned [2, Fixture Tree, 0, FixtureBackground, 2, Second, 2, 2, 0, 1, true, true, 1, 2]") -- gap S5: available is true at every tier (measured)
    T.eq(ok(9, function() GetNumTalents(1); return (select(5, GetTalentInfo(2, 1))) end, nil, REC), "returned [0]")
    T.ok(ok(8, function() return GetNumTalentTabs() end, nil, REC) ~= "returned [2]", "level 8 does not read the recording")
end)

test("feat/l9-v17-consumers: Forever traits come from the recorded specializations", function()
    local function f()
        local tree = C_ClassTalents.GetTraitTreeForSpec(9001)
        local nodes = C_Traits.GetTreeNodes(tree)
        local n = C_Traits.GetNodeInfo(1, nodes[1])
        local e = C_Traits.GetEntryInfo(1, n.entryIDs[1])
        local d = C_Traits.GetDefinitionInfo(e.definitionID)
        local specID, name, _, icon, role = GetSpecializationInfoForClassID(7, 1)
        return tree, #nodes, n.posX, n.currentRank, e.maxRanks, d.spellID, specID, name, role
    end
    T.eq(ok(9, f, FOREVER, REC), "returned [77, 1, 100, 0, 2, 1001, 9001, Fixture Spec, DAMAGER]")
end)

test("feat/l9-v17-consumers: item class names come from the recording", function()
    local function f() return GetItemClassInfo(2), (GetItemSubClassInfo(2, 7)), select(2, GetItemSubClassInfo(4, 1)), select(2, GetItemSubClassInfo(2, 7)), GetItemClassInfo(0) end
    local r9 = ok(9, f, nil, REC)
    T.ok(r9:find("^returned %[Fixture Weapon, Fixture Sword, true, false, "), r9)
    T.ok(ok(8, f, nil, REC):find("Fixture", 1, true) == nil)
end)

test("recorded stack limits govern item info and quest payout", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ bags = { [0] = { size = 2, slots = { { id = 905003, count = 4 } } } },
            questgiver = { active = { { id = 52, title = "Cloth", rewards = { { id = 905003, count = 3 } } } } } })
        SelectActiveQuest(1)
        GetQuestReward()
        local slots = ctx.character().bags[0].slots
        return (select(8, GetItemInfo(905003))), slots[1].count, slots[2].count
    end, ERA, REC), "returned [5, 5, 2]")
end)

test("feat/l9-v17-consumers: item fields feed GetItemInfo and the item functions; the arity and nil positions are the recorded ones", function()
    local function f()
        local r = { GetItemInfo(5001) }
        local n = select("#", GetItemInfo(5001))
        return n, r[1], r[3], r[4], r[6], r[7], r[9], r[10], r[12], r[13], r[16], (r[2] or ""):find("Fixture Blade", 1, true) ~= nil
    end
    T.eq(ok(9, f, nil, REC), "returned [17, Fixture Blade, 3, 20, Fixture Weapon, Fixture Sword, INVTYPE_WEAPON, 135349, 2, 7, nil, true]")
    T.eq(ok(9, function() return GetItemFamily(5001), GetItemSpell(5001) end, nil, REC), "returned [0, Fixture Strike, 1001]")
    T.eq(ok(9, function() return IsUsableItem(5001), GetItemSetInfo(5001), GetItemStats("item:5001").ITEM_MOD_STRENGTH_SHORT end, nil, REC), "returned [true, 99, 4]")
    T.eq(ok(9, function() return GetItemInfoInstant(5002) end, nil, REC), "returned [5002, Fixture Weapon, Fixture Sword, INVTYPE_WEAPON, 135350, 2, 7]")
    T.eq(ok(9, function() return GetItemInfoInstant(5001) end, nil, REC), "returned [5001, Fixture Weapon, Fixture Sword, INVTYPE_WEAPON, 135349, 2, 7]")
    T.eq(ok(9, function() return GetItemInfo(5999) end, nil, REC), "returned []", "an item the recording lacks answers as before")
    T.eq(ok(8, function() return GetItemInfo(5001) end, nil, REC), "returned []", "level 8 answers nothing for it")
end)

test("feat/l9-v17-consumers: map groups and the area id come from the recorded maps", function()
    local function f()
        local list = C_Map.GetMapGroupMembersInfo(12)
        return C_Map.GetMapGroupID(100), C_Map.GetMapGroupID(102), #list, list[1].mapID, list[2].mapID, list[2].relativeHeightIndex, C_Map.GetMapInfo(100).areaID
    end
    T.eq(ok(9, f, nil, REC), "returned [12, nil, 2, 101, 100, 2, 4321]", "a map the recording gives no group has none (the map model, tests/fake_capi_state.lua)")
    T.eq(ok(8, function() return C_Map.GetMapGroupID(100), C_Map.GetMapInfo(100) and C_Map.GetMapInfo(100).areaID end, nil, REC), "returned [nil, nil]")
end)

test("feat/l9-v17-consumers: new frames answer the measured defaults, and a setter changes them", function()
    local function f()
        local fr, b = CreateFrame("Frame"), CreateFrame("Button")
        local before = { fr:IsMouseEnabled(), b:IsMouseEnabled(), fr:IsMovable(), fr:IsUserPlaced() }
        fr:EnableMouse(true); fr:SetMovable(true)
        return before[1], before[2], before[3], before[4], fr:IsMouseEnabled(), fr:IsMovable(), fr:IsForbidden(), fr.HasSecretValues and fr:HasSecretValues()
    end
    T.eq(ok(9, f, nil, REC), "returned [false, true, false, false, true, true, false, false]")
    T.eq(ok(9, function() return CreateFrame("Button"):IsMouseEnabled() end), "returned [true]", "no recording: the widget state model's default, which agrees with the recording")
end)

test("feat/l9-v17-consumers: frame level and strata follow the measured rules", function()
    local function f()
        local plain = CreateFrame("Frame")
        local parent = CreateFrame("Frame")
        parent:SetFrameStrata("DIALOG"); parent:SetFrameLevel(7)
        local child = CreateFrame("Frame", nil, parent)
        local a, b = child:GetFrameLevel(), child:GetFrameStrata()
        parent:SetFrameStrata("TOOLTIP"); parent:SetFrameLevel(20)
        child:SetFrameLevel(3)
        return plain:GetFrameLevel(), plain:GetFrameStrata(), a, b, child:GetFrameStrata(), child:GetFrameLevel(), UIParent:GetFrameLevel()
    end
    T.eq(ok(9, f, nil, REC), "returned [1, MEDIUM, 8, DIALOG, TOOLTIP, 3, 0]")
end)

for _, client in ipairs(W.BOTH) do
    test(client[1] .. " recorded texture defaults preserve supplied regions and clearing", function()
        W.withRealData()
        W.final(function()
            local button = CreateFrame("Button")
            local texture = button:CreateTexture()
            T.eq(button:GetNormalTexture(), nil)
            button:SetNormalTexture(texture)
            T.eq(button:GetNormalTexture(), texture)
            button:SetNormalTexture(1234)
            T.eq(texture:GetTexture(), 1234)
            T.eq(button:GetNumRegions(), 1)
            button:ClearNormalTexture()
            T.eq(button:GetNormalTexture(), nil)
            button:SetNormalTexture(1235)
            T.eq(button:GetNormalTexture():GetTexture(), 1235)
        end, client[2])
    end)
    test(client[1] .. " native picker and cooldown reads preserve region counts", function()
        W.final(function()
            local picker = CreateFrame("ColorSelect")
            local cooldown = CreateFrame("Cooldown")
            T.eq(cooldown:GetCountdownFontString(), (cooldown:GetRegions()))
            T.eq(cooldown:GetNumRegions(), 1)
            T.eq(picker:GetColorWheelThumbTexture(), nil)
            T.eq(picker:GetColorWheelTexture(), nil)
            T.eq(picker:GetNumRegions(), 0)
            local wheel = picker:CreateTexture()
            picker:SetColorWheelTexture(wheel)
            T.eq(picker:GetColorWheelTexture(), wheel)
        end, client[2])
    end)
end

test("feat/l9-v17-consumers: a button has no normal texture until one is set; a slider has a thumb at once", function()
    local function f()
        local b, s = CreateFrame("Button"), CreateFrame("Slider")
        local none = b:GetNormalTexture()
        b:SetNormalTexture("Interface\\Fixture\\Normal")
        local got = b:GetNormalTexture()
        return none, got and got:GetObjectType(), got and got:GetTexture(), s:GetThumbTexture() and s:GetThumbTexture():GetObjectType()
    end
    T.eq(ok(9, f, nil, REC), "returned [nil, Texture, Interface\\Fixture\\Normal, Texture]")
end)

test("fix/l9-test-isolation: the widget state model wins over a recorded reading: a button part keeps its blend mode and clears", function()
    local function f()
        local b = CreateFrame("Button")
        b:SetHighlightTexture("Interface\\Fixture\\H", "ADD")
        b:SetNormalTexture("Interface\\Fixture\\N")
        local nt = b:GetNormalTexture()
        b:ClearNormalTexture()
        return b:GetHighlightTexture():GetBlendMode(), b:GetNormalTexture() ~= nt
    end
    T.eq(ok(9, f, nil, REC), "returned [ADD, true]")
end)

test("feat/l9-v17-consumers: font string metrics scale from the measured sizes and wrap at a width", function()
    local function f()
        local fs = CreateFrame("Frame"):CreateFontString()
        fs:SetFont("Fonts\\FRIZQT__.TTF", 20, "")
        fs:SetText("abcd")
        local w20, h20 = fs:GetStringWidth(), fs:GetStringHeight()
        fs:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
        local w10 = fs:GetStringWidth()
        fs:SetText("abcdefgh")
        local w8 = fs:GetStringWidth()
        fs:SetText("The quick brown fox jumps over the lazy dog and keeps running")
        fs:SetWidth(60)
        local wrapLines, trunc = fs:GetNumLines(), fs:IsTruncated()
        fs:SetWordWrap(false)
        return w20, h20, w10, w8, wrapLines, trunc, fs:GetNumLines(), fs:IsTruncated()
    end
    T.eq(ok(9, f, nil, REC), "returned [40, 20, 20, 40, 6, false, 1, true]")
end)

test("feat/l9-v17-consumers: each paragraph wraps independently, including blank lines", function()
    local function f()
        local fs = CreateFrame("Frame"):CreateFontString()
        fs:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
        fs:SetWidth(24)
        fs:SetText("abcdefgh\n\nabcdefgh")
        local n, h = fs:GetNumLines(), fs:GetStringHeight()
        fs:SetWordWrap(false)
        return n, h, fs:GetNumLines(), fs:GetStringHeight(), fs:IsTruncated()
    end
    T.eq(ok(9, f, nil, REC), "returned [5, 50, 3, 30, true]")
end)

test("feat/l9-v17-consumers: the mouse is over the world, and a PlayerModel keeps what was set", function()
    T.eq(ok(9, function() WorldFrame = WorldFrame or CreateFrame("Frame"); local list = GetMouseFoci(); return #list, list[1] == WorldFrame end, nil, REC), "returned [1, true]")
    local function f()
        local m = CreateFrame("PlayerModel")
        local a = m:GetDisplayInfo()
        m:SetDisplayInfo(77)
        local b = m:GetDisplayInfo()
        m:SetModel(123)
        local c = m:GetModelFileID()
        m:SetModel("path.m2")
        local d = m:GetModelFileID()
        m:ClearModel()
        return a, b, c, d, m:GetModelFileID()
    end
    T.eq(ok(9, f, nil, REC), "returned [nil, 77, 123, 166, nil]")
end)

test("feat/l9-v17-consumers: SimpleHTML content height follows the recorded paragraphs", function()
    local function f()
        local h = CreateFrame("SimpleHTML")
        h:SetWidth(200)
        h:SetText("<html><body><p>a</p><p>b</p></body></html>")
        local two = h:GetContentHeight()
        h:SetText("<html><body><p>a</p></body></html>")
        local one = h:GetContentHeight()
        h:SetWidth(0)
        return one, two, h:GetContentHeight()
    end
    T.eq(ok(9, f, nil, REC), "returned [14, 28, 15]")
end)

test("feat/l9-v17-consumers: new measured values answer by exact template, the formatter, the daily reset and the minimap zoom", function()
    withMeasured(MV17)
    T.eq(ok(9, function() return C_Map.GetAreaInfo(4321), C_Map.GetAreaInfo(4322) end), "returned [Fixture Area, nil]", "another area is not the nearest one: the area model answers it (nothing)")
    T.eq(ok(9, function()
        local shortcut = C_ChatInfo.GetChannelShortcutForChannelID
        return J(shortcut(1), select("#", shortcut(2)), shortcut(2))
    end), "returned [G|1|nil]", "a missing channel keeps the modeled nil, never the nearest shortcut")
    T.eq(ok(9, function() local id, name, _, icon, role = GetSpecializationInfoForClassID(7, 1); return id, name, icon, role, GetSpecializationInfoForClassID(8, 1) end),
        "returned [9001, Fixture Spec, 135000, DAMAGER]")
    T.eq(ok(9, function() local f = CreateFromMixins(SecondsFormatterMixin); f:Init(0, 2); return f:Format(93), f:Format(93, 2), f:Format(5, 2) end),
        "returned [1m 33s, 1m 33s, 5 |4Sec:Secs;]")
    -- 3600 s left at server time 1000000: the reset is at 1003600; a day apart from there
    T.eq(ok(9, function()
        local now = 1000600
        _G.GetServerTime = function() return now end
        local a = C_DateAndTime.GetSecondsUntilDailyReset()
        now = 1003700
        return a, C_DateAndTime.GetSecondsUntilDailyReset()
    end), "returned [3000, 86300]", "the next reset is a day on")
    T.eq(ok(9, function() return C_GameRules.IsGameRuleActive(10), C_GameRules.IsGameRuleActive(213) end, FOREVER), "returned [true, false]")
    T.eq(ok(9, function() return C_Minimap.GetViewRadius() end, FOREVER), "returned [300]", "zoom 0")
end)
test("recorded answers preserve return values but reject ambiguous measurement keys", function()
    withMeasured(MV17)
    local forever = false
    local function check(_, st)
        local kinds = {}
        st.onMeasured = function(_, kind) kinds[#kinds + 1] = kind end
        if forever then
            C_Minimap.GetViewRadius()
            C_Minimap.GetViewRadius(1)
        else
            local f = CreateFromMixins(SecondsFormatterMixin)
            f:Init(0, 2)
            f:Format(93)
            f:Format("93")
            f:Format(93, 2, 3)
            C_DateAndTime.GetSecondsUntilDailyReset()
            C_DateAndTime.GetSecondsUntilDailyReset(1)
            C_Map.GetAreaInfo(4321)
            C_Map.GetAreaInfo("4321")
            C_ChatInfo.GetChannelShortcutForChannelID(1)
            C_ChatInfo.GetChannelShortcutForChannelID("1")
        end
        return table.concat(kinds, ",")
    end
    T.eq(W.withState(9, check, ERA), "returned [exact,nearest,nearest,derived,nearest,exact,nearest,exact,nearest]")
    forever = true
    T.eq(W.withState(9, check, FOREVER), "returned [exact,nearest]")
end)

-- === end of feat/l9-v17-consumers ===

-- === feat/bar-final: state models of the last calls addons make, and the Blizzard source the fake client reads for them ===

test("feat/bar-final: a TOC lists a [Family] and a [Game] folder, an XML file's Lua and a vanilla-only line", function()
    local U = dofile("tests/fake_uisource.lua")
    U.loadfile = loadfile
    local dir = tmpTree({
        ["Blizzard_X/Classic/MapUtil.lua"] = "MapUtil = {}", ["Blizzard_X/Vanilla/Quest.lua"] = "A = 1", ["Blizzard_X/Vec.xml"] = '<Ui><Script file="Vector.lua"/><Include file="Sub\\More.xml"/></Ui>',
        ["Blizzard_X/Vector.lua"] = "V = 1", ["Blizzard_X/Sub/More.xml"] = '<Ui><Script file="Deep.lua"/></Ui>', ["Blizzard_X/Sub/Deep.lua"] = "D = 1",
    })
    local toc = "[Family]\\MapUtil.lua\n[Game]\\Quest.lua [AllowLoadGameType vanilla, tbc]\n[Game]\\Cata.lua [AllowLoadGameType cata]\nVec.xml\nVector.lua\n"
    T.same(U.luaFiles(dir, "Blizzard_X", toc, U.GAME_TYPES.era, "era", true), { "Classic/MapUtil.lua", "Vanilla/Quest.lua", "Vector.lua", "Sub/Deep.lua" }, "late: folders resolve, XML Lua joins in order")
    T.same(U.luaFiles(dir, "Blizzard_X", toc, U.GAME_TYPES.era, "era", false), { "Vector.lua", "Sub/Deep.lua" }, "first pass: the folders stay unresolved, the XML Lua is read")
end)

test("feat/bar-final: a flavored TOC is read by the late pass only, for an addon with no plain TOC", function()
    local U = dofile("tests/fake_uisource.lua")
    local dir = tmpTree({ ["Blizzard_A/Blizzard_A_Vanilla.toc"] = "A.lua", ["Blizzard_B/Blizzard_B.toc"] = "B.lua", ["Blizzard_B/Blizzard_B_Vanilla.toc"] = "Other.lua",
        ["Blizzard_C/Blizzard_C_Classic.toc"] = "C.lua" })
    T.eq(U.readToc(dir, "Blizzard_A", "era", false), nil)
    T.eq(U.readToc(dir, "Blizzard_A", "era", true), "A.lua")
    T.eq(U.readToc(dir, "Blizzard_B", "era", false), "B.lua", "the plain TOC wins")
    T.eq(U.readToc(dir, "Blizzard_C", "era", true), "C.lua", "a family TOC is read too")
    T.eq(U.readToc(dir, "Blizzard_C", "forever", true), nil, "another client has no such suffix")
end)

test("feat/bar-final: the sandbox gives the files of one addon one private table", function()
    local U = dofile("tests/fake_uisource.lua")
    local dir = tmpTree({ ["Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc"] = "One.lua\nTwo.lua\n", ["Blizzard_SharedXMLBase/One.lua"] = "local _, ns = ...; ns.style = { atlas = 'x' }",
        ["Blizzard_SharedXMLBase/Two.lua"] = "local _, ns = ...; SeenAtlas = ns.style and ns.style.atlas" })
    local restore = H.snapshot()
    T.finally(restore)
    local st = H.stubClient({ client = assert(H.clientSurface("era", ".")), widgets = true, gameData = true, level8 = true, level9 = true })
    U.loadfile = loadfile
    local E = U.sandbox(U.index(dir, "era"), st)
    T.eq(rawget(E, "SeenAtlas"), "x")
end)


test("sound state: legacy, kit and file handles stop independently", function()
    local function f()
        local _, a = PlaySound(856, "SFX")
        local _, b = PlaySoundFile(567482, "SFX")
        local _, c = C_Sound.PlaySound(857)
        local before = J(C_Sound.IsPlaying(a), C_Sound.IsPlaying(b), C_Sound.IsPlaying(c))
        StopSound(a)
        return J(before, C_Sound.IsPlaying(a), C_Sound.GetSoundScaledVolume(a), C_Sound.IsPlaying(b), C_Sound.IsPlaying(c))
    end
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(final(f, toc), "returned [true|true|true|false|0|true|true]")
    end
end)

test("sound state: options, duplicate suppression and restart use the same handles", function()
    T.eq(final(function()
        local _, h = C_Sound.PlaySoundWithOptions({ soundKitID = 856, volumeOverride = .25 })
        local again = PlaySound(856, "SFX", true)
        local v = C_Sound.GetSoundScaledVolume(h)
        Sound_GameSystem_RestartSoundSystem()
        return J(v, not again, C_Sound.IsPlaying(h), PlaySound(856, "SFX", true) == true)
    end, FOREVER), "returned [0.25|true|false|true]")
end)

test("sound state: item and vocal playback record separate sources without returning handles", function()
    local function f(ctx, st)
        ctx.character({ bags = { [0] = { slots = { { id = 11836 } } } } })
        local drop = Enum.ItemSoundType.Drop
        local voice = Enum.Vocalerrorsounds.Abilitycooling
        local empty = ItemLocation:CreateFromBagAndSlot(0, 2)
        local filled = ItemLocation:CreateFromBagAndSlot(0, 1)
        C_Sound.PlayItemSound(drop, empty)
        C_Sound.PlayItemSound(-1, filled)
        SetCVar("Sound_EnableErrorSpeech", "0")
        C_Sound.PlayVocalErrorSound(voice)
        local silent = next(st.activeSounds) == nil
        SetCVar("Sound_EnableErrorSpeech", "1")
        C_Sound.PlayVocalErrorSound(-1)
        local itemReturns = select("#", C_Sound.PlayItemSound(drop, filled))
        local voiceReturns = select("#", C_Sound.PlayVocalErrorSound(voice))
        local _, kitHandle = PlaySound(voice, "SFX", true)
        local itemSound, voiceSound = st.activeSounds[1] or {}, st.activeSounds[2] or {}
        return J(silent, itemReturns, voiceReturns, itemSound.itemID, itemSound.itemSoundType,
            voiceSound.vocalErrorSoundID, C_Sound.IsPlaying(kitHandle), #st.activeSounds)
    end
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(final(f, toc), "returned [true|0|0|11836|1|50|true|3]")
    end
end)

test("sound state: entry counts come from sound kit data", function()
    local function f(_, st)
        st.character.set({ sounds = { entryCounts = { [856] = 3, [857] = 1 } } })
        return J(GetSoundEntryCount(856), GetSoundEntryCount(857), GetSoundEntryCount(858))
    end
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(final(f, toc), "returned [3|1|nil]")
    end
end)

test("sound state: zero-based drivers and case-insensitive registered settings", function()
    local function f(ctx, st)
        st.character.state().sounds = { outputDrivers = { "Headphones", "Speakers" } }
        C_CVar.RegisterCVar("TestAudio", "1")
        local initial = GetCVar("testaudio")
        C_CVar.SetCVar("testAudio", "0")
        C_CVar.RegisterCVar("TestAudio", "2")
        local driver = Sound_GameSystem_GetOutputDriverNameByIndex
        return J(initial, GetCVarDefault("TestAudio"), GetCVar("TESTAUDIO"), Sound_GameSystem_GetNumOutputDrivers(), driver(0), driver(1), driver(2))
    end
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(final(f, toc), "returned [1|1|0|2|Headphones|Speakers|nil]")
    end
end)

test("sound state: chat drivers read zero-based input and output lists", function()
    local function f(ctx, st)
        local countInput = Sound_ChatSystem_GetNumInputDrivers
        local countOutput = Sound_ChatSystem_GetNumOutputDrivers
        local input = Sound_ChatSystem_GetInputDriverNameByIndex
        local output = Sound_ChatSystem_GetOutputDriverNameByIndex
        local empty = J(countInput(), countOutput(), input(0), output(0))
        st.character.state().sounds = {
            inputDrivers = { "Microphone" },
            outputDrivers = { "Headphones", "Speakers" },
        }
        return J(empty, countInput(), countOutput(), input(-1), input(0), input(1), output(0), output(1), output(2))
    end
    for _, toc in ipairs({ ERA, FOREVER }) do
        T.eq(final(f, toc), "returned [0|0|nil|nil|1|2|nil|Microphone|nil|Headphones|Speakers|nil]")
    end
end)

test("feat/bar-final: StopSound keeps the handle, a portrait is the unit's texture and a texture file clears it", function()
    T.eq(final(function(ctx, st)
        local tex = CreateFrame("Frame"):CreateTexture()
        SetPortraitTexture(tex, "player")
        local shown = st.character.state().portraits
        local a = shown[tex] ~= nil
        SetPortraitTexture(tex, "target") -- no target: no portrait
        local b = shown[tex] ~= nil
        SetPortraitTexture(tex, "player")
        SetPortraitToTexture(tex, 136116)
        StopSound(7, 250)
        return J(a, b, shown[tex], tex:GetTexture(), st.character.state().sounds.stopped[7])
    end), "returned [true|false|nil|136116|250]")
end)

test("feat/bar-final: the specialization role comes from the class, the tab's own role wins, and a group answers the active spec", function()
    local f = function(ctx)
        local fresh = J(GetSpecializationRole(1), GetSpecializationRole(3), GetNumSpecializations())
        ctx.character({ talents = { tabs = { { name = "Arms", talents = { { name = "a", rank = 0, maxRank = 3 } } },
            { name = "Fury", talents = { { name = "b", rank = 0, maxRank = 3 } } },
            { name = "Protection", role = "TANK", talents = { { name = "c", rank = 5, maxRank = 5 } } } } } })
        return J(fresh, GetSpecializationRole(), GetTalentGroupRole(1), GetTalentGroupRole(2), GetNumSpecializations())
    end
    T.eq(final(f, ERA), "returned [DAMAGER|TANK|0|DAMAGER|TANK|nil|0]") -- Era answers 0, and its specialization is always 1 (measured)
    T.eq(final(function() return GetNumSpecializations() end, FOREVER), "returned [1]") -- gap S6: one specialization for a Warrior on Forever 1.60.1 (measured)
end)

test("feat/bar-final: a talent is found by its id and preview points stop at the rank limit", function()
    T.eq(final(function(ctx, st)
        ctx.character({ talents = { tabs = { { name = "Arms", talents = { { name = "Deflection", id = 77, rank = 1, maxRank = 3, tier = 1, column = 2 } } } } } })
        local id, name, _, selected = GetTalentInfoByID(77)
        AddPreviewTalentPoints(1, 1, 5)
        local up = st.character.state().talentPreview["1:1"]
        AddPreviewTalentPoints(1, 1, -9)
        return J(id, name, selected, up, st.character.state().talentPreview["1:1"], GetTalentInfoByID(78))
    end, ERA), "returned [77|Deflection|true|2|0]", "preview points stop at the rank limit and at zero")
end)

test("feat/bar-final: heal prediction splits the heals and absorbs from the unit's state", function()
    T.eq(final(function(ctx)
        ctx.character({ target = { name = "Ally", level = 60, incomingHeal = 40 } })
        local mine, others = UnitGetDetailedHealPrediction("target", "player")
        local noHealer, others2 = UnitGetDetailedHealPrediction("target")
        return J(mine, others, noHealer, others2, UnitBattlePetLevel("target"))
    end, ERA), "returned [40|0|0|40|0]")
end)

test("feat/bar-final: a unit's selection type follows its reaction, a missing unit is the player's own", function()
    T.eq(final(function(ctx)
        local none = J(UnitSelectionType("target"), UnitSelectionType("target", true), UnitSelectionType("player"))
        ctx.character({ target = { name = "Defias Thug", level = 12, hostile = true } })
        local r, g, b = UnitSelectionColor("player")
        return J(none, UnitSelectionType("target"), r, g, b, UnitInBattleground("player"))
    end, FOREVER), "returned [4|5|4|0|0|0|1|nil]")
end)

test("a quest data request answers with QUEST_DATA_LOAD_RESULT on Forever, which has the function (gap M16)", function()
    local function f(ctx)
        local got = {}
        local fr = CreateFrame("Frame")
        fr:RegisterEvent("QUEST_DATA_LOAD_RESULT")
        fr:SetScript("OnEvent", function(_, e, id, okay) got[#got + 1] = e .. ":" .. id .. ":" .. tostring(okay) end)
        local r = C_QuestLog.RequestLoadQuestByID(1)
        local before = #got
        ctx.advance(1)
        return J(r, before, table.concat(got, ","))
    end
    T.eq(final(f, FOREVER), "returned [nil|0|QUEST_DATA_LOAD_RESULT:1:true]")
end)

test("feat/bar-final: a data request answers with its load event, true for an item (through the item queue) and a spell the client has data for", function()
    T.eq(final(function(ctx)
        local got = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("ITEM_DATA_LOAD_RESULT"); f:RegisterEvent("SPELL_DATA_LOAD_RESULT")
        f:SetScript("OnEvent", function(_, e, id, okay) got[#got + 1] = e .. ":" .. id .. ":" .. tostring(okay) end)
        C_Item.RequestLoadItemData(12640)
        C_Spell.RequestLoadSpellData(1459)
        local before = #got
        ctx.advance(1)
        return J(before, table.concat(got, ","))
    end, FOREVER), "returned [0|ITEM_DATA_LOAD_RESULT:12640:true,SPELL_DATA_LOAD_RESULT:1459:true]")
end)

test("feat/bar-final: a trainer service is bought once, for its cost, and the filters are kept", function()
    T.eq(final(function(ctx, st)
        ctx.character({ money = 500 })
        st.character.state().trainer = { services = { { name = "Heroic Strike", rank = 2, category = "available", cost = 300 }, { name = "Rend", category = "unavailable", cost = 10 } } }
        BuyTrainerService(2); local a = GetMoney()
        BuyTrainerService(1); local b = GetMoney()
        BuyTrainerService(1)
        SetTrainerServiceTypeFilter("used", 0)
        return J(a, b, GetMoney(), st.character.state().trainer.services[1].category, GetTrainerServiceTypeFilter("used"), GetTrainerServiceTypeFilter("available"))
    end, ERA), "returned [500|200|200|used|0|1]")
end)

test("feat/bar-final: the Encounter Journal answers from its tiers, instances and encounters, and nothing when empty", function()
    T.eq(final(function(ctx, st)
        local empty = J(EJ_GetNumTiers(), EJ_GetInstanceByIndex(1, false))
        st.character.state().journal = { tier = 1, tiers = { { name = "Classic", instances = { { id = 63, name = "Deadmines", isRaid = false, mapID = 36, link = "L",
            encounters = { { id = 89, name = "Edwin", description = "D", creatures = { { id = 1, name = "Edwin VanCleef", displayInfo = 11 } } } } },
            { id = 741, name = "Molten Core", isRaid = true } } } }, sections = { [5] = { title = "Phase" } } }
        local id, name = EJ_GetInstanceByIndex(1, false)
        local rid, rname = EJ_GetInstanceByIndex(1, true)
        local ename, _, eid = EJ_GetEncounterInfoByIndex(1, 63)
        return J(empty, EJ_GetNumTiers(), EJ_GetTierInfo(1), id, name, rid, rname, EJ_GetInstanceInfo(63), ename, eid, EJ_GetEncounterInfo(89), EJ_GetCreatureInfo(1, 89), C_EncounterJournal.GetSectionInfo(5).title)
    end, ERA), "returned [0|1|Classic|63|Deadmines|741|Molten Core|Deadmines|Edwin|89|Edwin|1|Phase]")
end)

test("feat/bar-final: a flyout lists its spells and is known when one is", function()
    T.eq(final(function(ctx, st)
        st.character.state().flyouts = { [9] = { name = "Poisons", description = "d", slots = { 8679, 2823 } } }
        local before = J(GetFlyoutInfo(9))
        ctx.character({ known = { 8679 } })
        local _, _, n, known = GetFlyoutInfo(9)
        local spell, override, slotKnown = GetFlyoutSlotInfo(9, 1)
        return J(before, n, known, spell, override, slotKnown, FlyoutHasSpell(9, 2823), FlyoutHasSpell(9, 555), GetFlyoutSlotInfo(9, 3), GetFlyoutInfo(1))
    end, ERA), "returned [Poisons|d|2|false|2|true|8679|8679|true|true|false|nil|nil|nil|0|false]")
end)

test("feat/bar-final: the item family, quest info and link come from the item data and the bags", function()
    withRealData()
    T.eq(final(function(ctx)
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 11836, count = 1 }, [2] = { id = 10006, count = 1 } } } }, equipment = { [1] = { id = 10037, quality = 1 } } })
        local q, plain = C_Container.GetContainerItemQuestInfo(0, 1), C_Container.GetContainerItemQuestInfo(0, 2)
        return J(C_Item.GetItemFamily(3043), C_Item.GetItemFamily(19285), C_Item.GetItemFamily(10006), C_Item.GetItemFamily(424242), q.isQuestItem, plain.isQuestItem,
            C_Container.GetContainerItemQuestInfo(0, 5).isQuestItem, C_Item.GetItemLink({ bagID = 0, slotIndex = 1 }) == C_Container.GetContainerItemLink(0, 1),
            C_Item.GetItemLink({ equipmentSlotIndex = 1 }) == GetInventoryItemLink("player", 1), C_Item.GetItemLink({}))
    end, ERA), "returned [1|2|0|nil|true|false|false|true|true]")
    T.eq(withState(8, function() return (C_Item.GetItemFamily(3043)) end, ERA), "returned [nil]", "level 8 answers nothing")
    T.eq(final(function(ctx)
        ctx.character({ bags = { [0] = { slots = { [1] = { id = 12640 } } } }, equipment = { [1] = { id = 12640, quality = 4 } } })
        local bagGUID, worn = C_Item.GetItemGUID({ bagID = 0, slotIndex = 1 }), C_Item.GetItemGUID({ equipmentSlotIndex = 1 })
        return J(bagGUID ~= worn, C_Item.GetItemIDByGUID(bagGUID), C_Item.GetItemLinkByGUID(bagGUID) == C_Container.GetContainerItemLink(0, 1), C_Item.GetItemIDByGUID(worn),
            C_Item.GetItemGUID({ bagID = 0, slotIndex = 9 }), C_Item.GetItemIDByGUID("Item-9"))
    end, FOREVER), "returned [true|12640|true|12640|nil]", "a GUID resolves the current item and an empty slot has none")
end)

test("feat/bar-final: a boolean picks a color value, the combat log call is the combat log's, CVar info is the CVar's", function()
    T.eq(final(function()
        SetCVar("autoLootDefault", "1")
        local value, default = C_CVar.GetCVarInfo("autoLootDefault")
        return J(C_CurveUtil.EvaluateColorValueFromBoolean(true, 0.25, 0.75), C_CurveUtil.EvaluateColorValueFromBoolean(false, 0.25, 0.75),
            value, default, C_CVar.GetCVarInfo("noSuchCVar"))
    end, FOREVER), "returned [0.25|0.75|1|0]")
    T.eq(final(function() return select("#", C_CombatLog.GetCurrentEventInfo()), select("#", CombatLogGetCurrentEventInfo()) end, ERA), "returned [0, 0]")
end)

test("feat/bar-final: AbbreviateLargeNumbers follows the breakpoint data and counts in whole thousands and millions without it (gap M8)", function()
    -- measured (CTProbe, Era 1.15.9.71313 and Forever 1.60.1.71309): from 100,000 " K", from 100,000,000 " M"; below that BreakUpLargeNumbers
    local body = function()
        local data = { { breakpoint = 1000000, abbreviation = "M", significandDivisor = 100000, fractionDivisor = 10 }, { breakpoint = 1000, abbreviation = "K", significandDivisor = 100, fractionDivisor = 10 } }
        return J(AbbreviateLargeNumbers(1234567, { breakpointData = data }), AbbreviateLargeNumbers(15500, { breakpointData = data }), AbbreviateLargeNumbers(999, { breakpointData = data }),
            AbbreviateLargeNumbers(1234), AbbreviateLargeNumbers(99999), AbbreviateLargeNumbers(123456), AbbreviateLargeNumbers(1234567), AbbreviateLargeNumbers(12345678901),
            AbbreviateLargeNumbers(-1234567), AbbreviateLargeNumbers(1234.5), AbbreviateLargeNumbers("x"))
    end
    T.eq(final(body, FOREVER), "returned [1.2M|15.5K|999|1,234|99,999|123 K|1234 K|12345 M|-1,234,567|1,234|nil]")
    T.eq(final(body, ERA), "returned [1.2M|15.5K|999|1234|99999|123 K|1234 K|12345 M|1234567|1234.5|nil]")
end)

-- gap M8: AbbreviateNumbers past the K and M rows (Era 1.15.9.71313 reads the bare number, Forever 1.60.1.71309 reads B and T)
test("AbbreviateNumbers reads 1e10 and more as the client does", function()
    local body = function() return J(AbbreviateNumbers(1234567), AbbreviateNumbers(12345678901), AbbreviateNumbers(1e12), AbbreviateNumbers(-1234567)) end
    T.eq(final(body, FOREVER), "returned [1.2M|12B|1T|-1234567]")
    T.eq(final(body, ERA), "returned [1.2M|12|1|-1234567]")
end)

test("feat/bar-final: spell overrides also reach existing flyout records", function()
    T.eq(final(function(ctx, st)
        local s = st.character.state()
        s.spellOverrides = { [8679] = 999 }
        s.flyouts = { [9] = { slots = { 8679 } } }
        local _, override = GetFlyoutSlotInfo(9, 1)
        return J(override, C_Flyout.GetFlyoutSlotInfo(9, 1).overrideSpellID)
    end, FOREVER), "returned [999|999]")
end)

test("feat/bar-final: spell overrides, spellbook membership and the spellbook item type come from the character", function()
    T.eq(final(function(ctx, st)
        ctx.character({ known = { 8679 } })
        st.character.state().spellOverrides = { [8679] = 999 }
        return J(C_Spell.GetOverrideSpell(8679), C_Spell.GetOverrideSpell(1459), C_SpellBook.IsSpellKnownOrInSpellBook(8679), C_SpellBook.IsSpellKnownOrInSpellBook(1459),
            C_SpellBook.IsSpellKnownOrInSpellBook("x"), C_SpellBook.GetSpellBookItemType(99, 0))
    end, FOREVER), "returned [999|1459|true|false|false]")
end)

test("feat/bar-final: tracking, the user waypoint, nameplate insets, a cinematic, a taxi and a shared quest keep their state", function()
    T.eq(final(function(ctx, st)
        C_ContentTracking.StartTracking(2, 11); C_ContentTracking.StartTracking(2, 5)
        local ids = J(unpack(C_ContentTracking.GetTrackedIDs(2)))
        C_ContentTracking.StopTracking(2, 5)
        C_SuperTrack.SetSuperTrackedUserWaypoint(true)
        C_NamePlateManager.SetNamePlateHitTestInsets(1, 2, 3, 4, 5)
        local s = st.character.state()
        s.cinematic = { playing = true }; StopCinematic()
        s.sharedQuest = { id = 4001, title = "Shared Errand" }
        ConfirmAcceptQuest()
        return J(ids, C_ContentTracking.IsTracking(2, 5), C_ContentTracking.IsTracking(2, 11), C_SuperTrack.IsSuperTrackingUserWaypoint(),
            C_NamePlateManager.GetNamePlateHitTestInsets(1), s.cinematic.playing, s.sharedQuest, s.quests[1].title)
    end, FOREVER), "returned [5|11|false|true|true|2|false|nil|Shared Errand]")
end)

test("feat/bar-final: a guild faction, a score row and an unguilded character", function()
    T.eq(final(function(ctx)
        local none = J(C_Reputation.GetGuildFactionData(), C_PvP.GetScoreInfo(1), UnitInBattleground("player"))
        ctx.character({ guild = { name = "Order" }, reputation = { factions = { { name = "Order", factionID = 1168, standingID = 5, min = 0, max = 100, value = 40 } } },
            pvp = { scores = { { name = UnitName("player"), killingBlows = 3 } } } })
        local g = C_Reputation.GetGuildFactionData()
        return J(none, g.factionID, g.currentStanding, C_PvP.GetScoreInfo(1).killingBlows, C_PvP.GetScoreInfo(2), UnitInBattleground("player"))
    end, FOREVER), "returned [nil|nil|nil|1168|40|3|nil|1]")
end)

test("feat/bar-final: issecure is true in Blizzard's own code only, StaticPopup walks the shown dialogs, a font family takes its first member", function()
    T.eq(final(function()
        local shown = {}
        for i = 1, 2 do local p = CreateFrame("Frame", "StaticPopup" .. i); if i == 2 then p:Hide() else p:Show() end end
        StaticPopup_ForEachShownDialog(function(d) shown[#shown + 1] = d:GetName() end)
        local fam = CreateFontFamily("FinalFamily", { { alphabet = "roman", file = "Fonts\\FRIZQT__.TTF", height = 13, flags = "" } })
        local file, size = fam:GetFont()
        local fromBlizzard = loadstring("local secure = issecure(); return secure", "@Interface/AddOns/Blizzard_Fake/Fake.lua")
        setfenv(fromBlizzard, { issecure = issecure })
        return J(issecure(), fromBlizzard(), table.concat(shown, ","), size, #fam.members)
    end, ERA), "returned [false|true|StaticPopup1|13|1]", "the caller's own file decides: Blizzard's is secure, the test's is not")
end)

test("feat/bar-final: a duration comes from the action, totem or aura state, a color from the dispel type", function()
    T.eq(final(function(ctx)
        ctx.character({ player = { totems = { [1] = { name = "Stoneclaw", start = 100, duration = 15, icon = 1 } } },
            auras = { player = { { name = "Weakened Soul", spellId = 6788, harmful = true, dispelName = "Curse", duration = 30, expires = 130 } } } })
        local totem, none = GetTotemDuration(1), GetTotemDuration(2)
        local aura = C_UnitAuras.GetAuraDataByIndex("player", 1, "HARMFUL")
        local d = C_UnitAuras.GetAuraDuration("player", aura.auraInstanceID)
        return J(totem:GetTotalDuration(), none, d:GetTotalDuration(), C_UnitAuras.GetAuraDuration("player", 424242), C_ActionBar.GetActionCooldownDuration(1))
    end, FOREVER), "returned [15|nil|30|nil|nil]")
end)

test("feat/bar-final: the inspect specialization, the equipped artifact and a private aura sound", function()
    T.eq(final(function(ctx)
        local id = C_UnitAuras.AddPrivateAuraAppliedSound({ unitToken = "player", spellID = 1, soundFileID = 5 })
        local before = C_SpecializationInfo.GetInspectSpecialization("player")
        ctx.character({ equipment = { [16] = { id = 19019, quality = 6, artifactDisabled = true } } })
        local a = J(HasArtifactEquipped(), C_ArtifactUI.IsEquippedArtifactDisabled())
        C_UnitAuras.RemovePrivateAuraAppliedSound(id)
        return J(id, before, a, C_SpecializationInfo.GetInspectSpecialization("target"))
    end, FOREVER), "returned [1|0|true|true|0]")
end)

test("feat/bar-final: the coverage report counts these calls modeled, a mock still wins, and level 8 has none of them", function()
    local restore = H.snapshot()
    T.finally(restore)
    local st = H.stubClient({ client = assert(H.clientSurface("forever", ".")), widgets = true, gameData = true, level8 = true, level9 = true,
        clock = { start = 1, precise = true, frameStep = H.FRAME_STEP } })
    for _, name in ipairs({ "StopSound", "EJ_GetNumTiers", "UnitSelectionType", "C_Spell.GetOverrideSpell", "C_Item.GetItemFamily" }) do
        T.eq(st.installedFrom[name], "fake_final.lua", name)
    end
    restore() -- the level 9 client above installed its globals: the level 8 run starts from the client's own
    T.eq(withState(8, function() return (C_Item.GetItemFamily(3043)) end, ERA), "returned [nil]", "level 8 answers nothing")
end)


test("feat/bar-final: a rarity color is the step at or under the score from the season's steps, nothing for an idle character or a low score", function()
    local f = function(ctx, st)
        local none = J((C_ChallengeMode.GetSpecificDungeonOverallScoreRarityColor(500)))
        st.character.state().challenge = { scoreColors = { { 0, 0.5, 0.5, 0.5 }, { 1000, 0, 1, 0 }, { 2000, 0, 0.5, 1 } } }
        local c, d, e = C_ChallengeMode.GetSpecificDungeonOverallScoreRarityColor(1500), C_ChallengeMode.GetSpecificDungeonOverallScoreRarityColor(2500), C_ChallengeMode.GetSpecificDungeonOverallScoreRarityColor(-1)
        return J(none, c.g, d.b, e)
    end
    T.eq(final(f, ERA), "returned [nil|1|1|nil]")
    T.eq(final(f, FOREVER), "returned [nil|1|1|nil]")
end)

test("feat/bar-final: a watched unit frame is registered until it is unregistered", function()
    T.eq(final(function()
        local a, b = CreateFrame("Frame"), CreateFrame("Frame")
        RegisterUnitWatch(a); RegisterUnitWatch(b, true)
        local both = J(UnitWatchRegistered(a), UnitWatchRegistered(b), UnitWatchRegistered(CreateFrame("Frame")))
        UnregisterUnitWatch(a)
        return J(both, UnitWatchRegistered(a), UnitWatchRegistered(b), UnitWatchRegistered(nil))
    end, FOREVER), "returned [true|true|false|false|true|false]")
end)

test("feat/bar-final: a template the census names is read from the XML of the source, with its type, parent template and key values", function()
    local U = dofile("tests/fake_uisource.lua")
    U.loadfile = loadfile
    local dir = tmpTree({ ["Blizzard_AuraContainer/Blizzard_AuraContainer.toc"] = "Thing.xml\n",
        ["Blizzard_AuraContainer/Thing.xml"] = '<Ui><AuraContainer name="CustomThingTemplate" inherits="BaseTemplate" virtual="true"><KeyValues><KeyValue key="a" value="1" type="number"/></KeyValues></AuraContainer>'
            .. '<Frame name="Other" virtual="true"/><Frame name="NotWanted" virtual="true"/></Ui>' })
    local got = U.sourceTemplates(dir, "forever", { CustomThingTemplate = true, Other = true, Missing = true })
    T.eq(got.CustomThingTemplate.type, "AuraContainer")
    T.eq(got.CustomThingTemplate.inherits, "BaseTemplate")
    T.same(got.CustomThingTemplate.keyValues, { { "a", "1", "number" } })
    T.eq(got.Other.type, "Frame")
    T.eq(got.NotWanted, nil, "a name the census does not list is left")
    T.eq(got.Missing, nil)
end)

test("#419: harvested Forever item bindType answers as GetItemInfo return 14", function()
    withRealData()
    T.eq(final(function()
        return (select(14, C_Item.GetItemInfo(6948))), (select(14, C_Item.GetItemInfo(2589))), (select(14, C_Item.GetItemInfo(19019)))
    end, FOREVER), "returned [1, 0, 1]")
end)

for _, client in ipairs({"era", "forever"}) do
    local function scrollClient()
        T.finally(H.snapshot())
        return H.stubClient({ client = assert(H.clientSurface(client, ".")), widgets = true, gameData = true,
            level8 = true, level9 = true, uiSource = H.uiSourceDir(client) })
    end
    test("list extent: " .. client .. " abstract views require layout and extent implementations", function()
        local st = scrollClient()
        local function check(name, keys, suffix)
            local view = _G[name]
            for _, key in ipairs(keys) do
                local path = name .. "." .. key
                -- Late UI source reports errors by path and suppresses their text.
                local failed
                st.onUIFailure = function(method) failed = method end
                local success, message = pcall(view[key], view)
                if failed then
                    T.eq(st.installedFrom[path], "blizzard-ui")
                    T.eq(failed, path)
                else
                    local expected = key .. " implementation required" .. (suffix or "")
                    T.ok(not success and tostring(message):sub(-#expected) == expected, path .. " got " .. tostring(message))
                end
            end
        end
        check("ScrollBoxListStrideMixin", {"GetStride", "HasIdenticalStrideExtent", "GetIdenticalStrideExtent"}, ".")
        check("ScrollBoxViewMixin", {"HasBiaxalLayout"}, ".")
        check("ScrollBoxListViewMixin", {"HasBiaxalLayout"}, ".")
        check("ScrollBoxListViewMixin", {"CalculateFrameExtent", "ClearCachedData", "GetElementExtent",
            "GetExtentSpacing", "HasAnyExtentOrSizeCalculator", "RecalculateExtent"})
        local indices = {"CalculateDataIndices", "GetExtentTo", "GetExtentUntil"}
        check("ScrollBoxListViewMixin", indices)
        check("ScrollBoxListBiaxalViewMixin", indices)
        T.eq(ScrollBoxListLinearViewMixin:HasBiaxalLayout(), false)
        T.eq(ScrollBoxListBiaxalViewMixin:HasBiaxalLayout(), true)
    end)
    test("list extent: " .. client .. " layout and resize update scrollbar anchors only on visibility changes", function()
        local st = scrollClient()
        st.onUIFailure = function(path) error(path) end
        local box, bar = CreateFromMixins(CallbackRegistryMixin), CreateFrame("Frame")
        box:GenerateCallbackEvents({"OnLayout", "OnSizeChanged"})
        box:OnLoad()
        local visible, cleared, anchors, events = true, 0, "", ""
        function box:HasScrollableExtent() return visible end
        function box:ClearAllPoints() cleared = cleared + 1 end
        local function anchor(label)
            return { SetPoint = function(_, target, clear)
                T.eq(target, box)
                T.eq(clear, false)
                anchors = anchors .. label
            end }
        end
        local behavior = CreateFromMixins(ManagedScrollBarVisibilityBehaviorMixin)
        behavior:Init(box, bar, {anchor("a"), anchor("b")}, {anchor("c")})
        T.eq(behavior:GetScrollBox(), box)
        T.eq(behavior:GetScrollBar(), bar)
        T.eq(anchors, "ab")
        behavior:RegisterCallback(behavior.Event.OnVisibilityChanged, function(_, shown)
            events = events .. (shown and "+" or "-")
        end, box)
        visible = false
        box:TriggerEvent("OnLayout")
        T.eq(bar:IsShown(), false)
        behavior:EvaluateVisibility(true)
        visible = true
        box:TriggerEvent("OnSizeChanged", 20, 40, .5)
        T.eq(bar:IsShown(), true)
        T.eq(cleared, 3)
        T.eq(anchors, "abcab")
        T.eq(events, "-+")
    end)
end

W.finish()
