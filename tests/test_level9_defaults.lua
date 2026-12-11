-- Offline level 9: the answers that came from defaults and now come from state, widget state part two, API answers that read the state, casts, nameplates, gossip, friends and the group finder.
-- Split from the former tests/test_level9.lua by area; the helpers every area shares are in tests/level9_helpers.lua.
local ns, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local Runner, FAKE_MEASURED, withRealData, FX, ERA, FOREVER, at, ok = W.Runner, W.FAKE_MEASURED, W.withRealData, W.FX, W.ERA, W.FOREVER, W.at, W.ok
local J, watch, charError = W.J, W.watch, W.charError

-- === feat/bar-defaults: the fake_defaults answers the coverage report counted defaulted now come from state or data ===
-- The screen from the CVars and the screen area, the character's place from the map tree, the mouse and keyboard from the widget model, raid
-- markers, the season and the addon list's enable state. The idle answers stay what level 8 and the idle level 9 character answered.
do
    local function J(...) local o = {}; for i = 1, select("#", ...) do o[i] = tostring((select(i, ...))) end; return table.concat(o, "|") end
    local function watch(...)
        local got = {}
        local f = CreateFrame("Frame")
        for _, ev in ipairs({ ... }) do f:RegisterEvent(ev) end
        f:SetScript("OnEvent", function(_, ev, ...) got[#got + 1] = J(ev, ...) end)
        return got
    end

    test("level 9 bar: the idle character keeps its old answers for the screen, the place, the mouse and the season", function()
        T.eq(ok(9, function()
            return J(GetScreenWidth(), GetScreenHeight(), GetPhysicalScreenSize(), GetZoneText(), GetRealZoneText(), GetSubZoneText(), GetMinimapZoneText(),
                C_Map.GetBestMapForUnit("player"), UnitOnTaxi("player"), GetPlayerFacing(), UnitXP("player"), UnitXPMax("player"),
                IsMouseButtonDown("LeftButton"), #GetMouseFoci(), GetShapeshiftForm(), C_Seasons.GetActiveSeason(), GetFramerate(), IsModifiedClick("CHATLINK"),
                IsMetaKeyDown(), tostring(GetCurrentKeyBoardFocus()), tostring(GetRaidTargetIndex("player")), GetMaxPlayerLevel())
        end, ERA), "returned [1920|1080|1920|Stormwind City|Stormwind City||Stormwind City|1453|false|0|0|60000|false|0|0|0|60|false|false|nil|nil|60]")
    end)

    test("level 9 bar: the screen follows the resolution CVar and the screen area, and the UI scale divides 768 into the height", function()
        T.eq(ok(9, function(ctx)
            local got = watch("DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED")
            SetCVar("gxWindowedResolution", "1280x720")
            local a = J(GetPhysicalScreenSize()) .. "/" .. J(GetScreenWidth(), GetScreenHeight())
            ctx.character({ screen = { width = 1024, height = 768, uiScale = 0.5, framerate = 144 } })
            local b = J(GetPhysicalScreenSize()) .. "/" .. J(GetScreenWidth(), GetScreenHeight(), GetFramerate())
            ctx.character({ screen = false })
            return a .. "#" .. b .. "#" .. table.concat(got, ",") .. "#" .. J(GetScreenHeight())
        end, ERA), "returned [1280|720/1280|720#1024|768/2048|1536|144#DISPLAY_SIZE_CHANGED,UI_SCALE_CHANGED,DISPLAY_SIZE_CHANGED,UI_SCALE_CHANGED#720]")
    end)

    test("level 9 bar: a UI scale CVar sets the screen height when the scale is in use", function()
        T.eq(ok(9, function()
            SetCVar("useUiScale", "1"); SetCVar("uiScale", "0.64")
            return J(GetScreenHeight(), GetScreenWidth())
        end, ERA), "returned [1200|2133.3333333333]")
    end)

    test("level 9 bar: the character's map names the zone, gives the position and the world position, and fires the zone events", function()
        T.eq(ok(9, function(ctx)
            local got = watch("ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED")
            ctx.character({ location = { mapID = 1411, subzone = "Razor Hill", x = 0.5, y = 0.5, facing = 1.5, taxi = true } })
            local x, y, z, instance = UnitPosition("player")
            local pos = C_Map.GetPlayerMapPosition(1411, "player")
            local kal = C_Map.GetPlayerMapPosition(1414, "player")
            local off = C_Map.GetPlayerMapPosition(1415, "player") -- another instance
            local outside = C_Map.GetPlayerMapPosition(1412, "player") -- Mulgore: the same instance, a place the character is not in
            return J(C_Map.GetBestMapForUnit("player"), GetZoneText(), GetRealZoneText(), GetSubZoneText(), GetMinimapZoneText(), GetPlayerFacing(), UnitOnTaxi("player"),
                ("%.2f"):format(x), ("%.2f"):format(y), z, instance, ("%.2f"):format(pos.x), ("%.2f"):format(pos.y), ("%.3f"):format(kal.x), ("%.3f"):format(kal.y),
                tostring(off), tostring(outside)) .. "#" .. table.concat(got, ",")
        end, ERA), "returned [1411|Durotar|Durotar|Razor Hill|Razor Hill|1.5|true|45.83|-4606.25|0|1|0.50|0.50|0.589|0.520|nil|nil#ZONE_CHANGED_NEW_AREA,ZONE_CHANGED]")
    end)

    test("level 9 bar: a zone text in the state wins over the map's name, and an unlocated character keeps the idle place", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ location = { zone = "Elwynn Forest", minimapZone = "Goldshire" } })
            return J(GetZoneText(), GetRealZoneText(), GetSubZoneText(), GetMinimapZoneText(), C_Map.GetBestMapForUnit("player"), UnitPosition("player") ~= nil)
        end, ERA), "returned [Elwynn Forest|Elwynn Forest||Goldshire|1453|true]")
        local _, s = at(9, function(ctx) ctx.character({ location = { mapID = "Durotar" } }) end, ERA)
        T.eq(s.ok, false)
        T.ok(tostring(s.detail):find("location.mapID is a number", 1, true), tostring(s.detail))
    end)

    test("level 9 bar: the mouse buttons held, the frame under the pointer and the edit box with the keyboard come from the state", function()
        T.eq(ok(9, function(ctx)
            local low = CreateFrame("Button", nil, UIParent); low:SetSize(100, 100); low:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
            local high = CreateFrame("Button", nil, UIParent); high:SetSize(40, 40); high:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 10, 10)
            high:SetFrameLevel(low:GetFrameLevel() + 5)
            local plain = CreateFrame("Frame", nil, UIParent); plain:SetSize(400, 400); plain:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
            local idle = J(IsMouseButtonDown("LeftButton"), #GetMouseFoci())
            ctx.character({ input = { buttons = { "LeftButton" }, pointer = { 20, 20 } } })
            local over = GetMouseFoci()[1]
            local a = J(IsMouseButtonDown("LeftButton"), IsMouseButtonDown(1), IsMouseButtonDown("RightButton"), IsMouseButtonDown(), over == high, GetCursorPosition())
            ctx.character({ input = { pointer = { 80, 80 } } })
            local b = J(GetMouseFoci()[1] == low, IsMouseButtonDown())
            ctx.character({ input = { pointer = { 300, 300 } } })
            local c = J(#GetMouseFoci())
            high:Hide()
            ctx.character({ input = { pointer = { 20, 20 } } })
            local d = J(GetMouseFoci()[1] == low)
            local eb = CreateFrame("EditBox", nil, UIParent)
            eb:SetFocus()
            local e = J(GetCurrentKeyBoardFocus() == eb)
            eb:ClearFocus()
            return idle .. "#" .. a .. "#" .. b .. "#" .. c .. "#" .. d .. "#" .. e .. "#" .. tostring(GetCurrentKeyBoardFocus())
        end, ERA), "returned [false|0#true|true|false|true|true|20|20#true|false#0#true#true#nil]")
    end)

    test("level 9 bar: a frame in a higher strata takes the mouse focus over a frame of a higher level", function()
        T.eq(ok(9, function(ctx)
            local a = CreateFrame("Button", nil, UIParent); a:SetSize(100, 100); a:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
            local b = CreateFrame("Button", nil, UIParent); b:SetSize(100, 100); b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
            a:SetFrameStrata("DIALOG"); b:SetFrameStrata("MEDIUM"); b:SetFrameLevel(a:GetFrameLevel() + 10)
            ctx.character({ input = { pointer = { 5, 5 } } })
            return J(GetMouseFoci()[1] == a, GetMouseFoci()[1] == b)
        end, ERA), "returned [true|false]")
    end)

    test("level 9 bar: a modified click is down when the modifier key it names is down, SetModifiedClick changes the key", function()
        T.eq(ok(9, function(ctx)
            local up = J(IsModifiedClick("CHATLINK"), IsModifiedClick("DRESSUP"), IsModifiedClick("FOCUSCAST"), IsModifiedClick(), GetModifiedClick("CHATLINK"), select("#", GetModifiedClick("NOSUCH")), select("#", GetModifiedClick("SOCKETITEM")))
            ctx.modifier("shift", true)
            local shift = J(IsModifiedClick("CHATLINK"), IsModifiedClick("DRESSUP"), IsModifiedClick())
            SetModifiedClick("CHATLINK", "CTRL")
            local moved = J(IsModifiedClick("CHATLINK"), GetModifiedClick("CHATLINK"))
            SetModifiedClick("FOCUSCAST", "SHIFT")
            return up .. "#" .. shift .. "#" .. moved .. "#" .. J(IsModifiedClick("FOCUSCAST"), IsMetaKeyDown())
        end, ERA), "returned [false|false|false|false|SHIFT-BUTTON1|0|0#true|false|true#false|CTRL#true|false]") -- gap C5, measured: an action the client does not define answers nothing
    end)

    test("level 9 bar: a raid marker sits on one unit, SetRaidTarget moves it and fires RAID_TARGET_UPDATE", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ target = { name = "Boar" }, markers = { target = 8 } })
            local got = watch("RAID_TARGET_UPDATE")
            local a = J(GetRaidTargetIndex("target"), tostring(GetRaidTargetIndex("player")), tostring(GetRaidTargetIndex("focus")))
            SetRaidTarget("player", 8)
            local b = J(tostring(GetRaidTargetIndex("target")), GetRaidTargetIndex("player"))
            SetRaidTarget("player", 0)
            return a .. "#" .. b .. "#" .. J(tostring(GetRaidTargetIndex("player")), #got)
        end, ERA), "returned [8|nil|nil#nil|8#nil|2]")
        local _, s = at(9, function(ctx) ctx.character({ markers = { target = 9 } }) end, ERA)
        T.eq(s.ok, false)
        T.ok(tostring(s.detail):find("needs a symbol 1 to 8", 1, true), tostring(s.detail))
    end)

    test("level 9 bar: the player's xp, season, form, stats, range and item names come from the state", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ player = { level = 20, xp = 1234, season = "SeasonOfDiscovery", form = 1, forms = 3, maxLevel = 70 },
                stats = { attributes = { [1] = 77 }, defense = { 100, 5 } },
                target = { name = "Boar", inRange = true, incomingHeal = 12 },
                bags = { [0] = { slots = { [1] = { id = 2589, name = "Linen Cloth", quality = 1, texture = 132 } } } } })
            return J(UnitXP("player"), UnitXPMax("player"), C_Seasons.GetActiveSeason(), GetShapeshiftForm(), GetNumShapeshiftForms(), GetMaxPlayerLevel(),
                UnitStat("player", 1), tostring(UnitStat("player", 2) ~= nil), UnitDefense("player"), tostring((C_Spell.IsSpellInRange(1, "target"))),
                tostring((C_Item.IsItemInRange(2589, "target"))), UnitGetIncomingHeals("target"), C_Item.GetItemNameByID(2589), C_Item.GetItemIconByID(2589),
                C_Item.GetItemQualityByID(2589), tostring((C_Item.GetItemNameByID(999999))))
        end, ERA), "returned [1234|20000|2|1|3|70|77|true|100|true|true|12|Linen Cloth|132|1|nil]")
        local _, s = at(9, function(ctx) ctx.character({ player = { season = "NoSuchSeason" } }) end, ERA)
        T.eq(s.ok, false)
        T.ok(tostring(s.detail):find("not in Enum.SeasonID", 1, true), tostring(s.detail))
    end)

    test("level 9 bar: DisableAddOn and EnableAddOn keep a flag per addon; level 8 keeps the old answers", function()
        local function f()
            local name = C_AddOns.GetAddOnInfo(1)
            local a = J(C_AddOns.GetAddOnEnableState(name), select(4, C_AddOns.GetAddOnInfo(name)), tostring(select(5, C_AddOns.GetAddOnInfo(name))))
            C_AddOns.DisableAddOn(name)
            local b = J(C_AddOns.GetAddOnEnableState(name), select(4, C_AddOns.GetAddOnInfo(name)), tostring(select(5, C_AddOns.GetAddOnInfo(name))))
            C_AddOns.EnableAddOn(name)
            return a .. "#" .. b .. "#" .. J(C_AddOns.GetAddOnEnableState(name), C_AddOns.IsAddOnLoadOnDemand(name))
        end
        T.eq(ok(9, f, ERA), "returned [2|true|#0|false|DISABLED#2|false]", "gap H9: a loadable addon has the reason \"\" at level 9")
        T.eq(ok(8, f, ERA), "returned [2|true|nil#2|true|nil#2|false]")
    end)

    -- gap H9, measured (CTProbe: Era 1.15.9.71313, Forever 1.60.1.71309): a name that is no addon answers the name, loadable false, "MISSING"; an index out of range raises
    test("level 9: GetAddOnInfo answers a missing name and an index out of range as the game does", function()
        local function f()
            local missing = { C_AddOns.GetAddOnInfo("CTProbeNoSuchAddon") }
            local ok0, err0 = pcall(C_AddOns.GetAddOnInfo, 0)
            local name = C_AddOns.GetAddOnInfo(1)
            return J(missing[1], tostring(missing[2]), tostring(missing[3]), tostring(missing[4]), missing[5], missing[6], select("#", C_AddOns.GetAddOnInfo("CTProbeNoSuchAddon")),
                tostring(ok0), (tostring(err0):gsub("%d+ %- Usage.*", "N")), (C_AddOns.GetAddOnInfo(name:upper())), tostring(C_AddOns.DoesAddOnExist("CTProbeNoSuchAddon")),
                C_AddOns.GetAddOnEnableState("CTProbeNoSuchAddon"))
        end
        T.eq(ok(9, f, ERA), "returned [CTProbeNoSuchAddon|nil|nil|false|MISSING|INSECURE|6|false|bad argument #1 to '?' (Invalid index 0. AddOn index must be in the range of 1 to N|MOCKADDON|false|0]")
        T.eq(ok(8, function() return tostring(C_AddOns.GetAddOnInfo("CTProbeNoSuchAddon")) end, ERA), "returned [nil]", "level 8 keeps nil")
    end)

    test("level 9 bar: GetBindingText joins the census's modifier and key strings, and the binding set follows SaveBindings", function()
        T.eq(ok(9, function()
            local text = GetBindingText("ALT-CTRL-ENTER")
            local want = (ALT_KEY_TEXT or "ALT") .. "-" .. (CTRL_KEY_TEXT or "CTRL") .. "-" .. (KEY_ENTER or "ENTER")
            local a = J(text == want, GetBindingText("F13") , GetBindingText("X", "NO_SUCH_"), GetBindingText(nil) == "", GetCurrentBindingSet())
            SaveBindings(2)
            return a .. "#" .. J(GetCurrentBindingSet())
        end, ERA), "returned [true|F13|X|true|1#2]")
    end)

    -- gap M12, measured (CTProbe: Era 1.15.9.71313, Forever 1.60.1.71309): "" and a folder are not known files, a TOC file is not, an id above 0 is, 0 is not, no argument raises
    test("level 9: C_UIFileAsset.IsKnownFile answers a folder, a TOC file, an id and no argument as the game does", function()
        local f = function()
            local K = C_UIFileAsset.IsKnownFile
            local ok0, err0 = pcall(K, nil)
            return J(tostring(K("")), tostring(K("Interface\\Icons")), tostring(K("Interface\\Icons\\INV_Misc_QuestionMark")), tostring(K("interface/icons/inv_misc_questionmark")),
                tostring(K("Fonts\\FRIZQT__.TTF")), tostring(K("Interface\\AddOns\\MockAddon\\Hook.toc")), tostring(K("Interface\\AddOns\\MockAddon\\Hook.lua")), tostring(K(134400)), tostring(K(0)), tostring(ok0), err0)
        end
        T.eq(ok(9, f, ERA), "returned [false|false|true|true|true|false|true|true|false|false|bad argument #1 to '?' (Usage: local isValid = C_UIFileAsset.IsKnownFile(asset))]")
    end)

    -- gaps C8 and P7, measured (CTProbe: Era 1.15.9.71313, Forever 1.60.1.71309): a kit or file that plays answers true and a handle; 0, an id past the data and a missing addon file answer nothing
    test("level 9: PlaySound and PlaySoundFile answer true and a handle, or nothing, as the game does", function()
        local f = function()
            local function r(...) return select("#", ...) .. ":" .. tostring((...)) .. ":" .. type((select(2, ...))) end
            local ok0, err0 = pcall(PlaySound, "x", "SFX")
            return J(r(PlaySound(856, "SFX")), r(PlaySound(99999999, "SFX")), r(PlaySound(0, "SFX")), r(PlaySoundFile(567482, "SFX")), r(PlaySoundFile("Sound\\Interface\\iUiInterfaceButtonA.ogg", "SFX")),
                r(PlaySoundFile("Interface\\AddOns\\MockAddon\\nosuch.ogg", "SFX")), tostring(ok0), (tostring(err0):gsub("%-?%d+ to %-?%d+ %- Usage.*", "N")))
        end
        T.eq(ok(9, f, ERA), "returned [2:true:number|0:nil:nil|0:nil:nil|2:true:number|2:true:number|0:nil:nil|false|bad argument #1 to '?' (outside of expected range N]")
    end)

    -- gap C6, measured (CTProbe: Era 1.15.9.71313, Forever 1.60.1.71309): a second argument shortens the modifiers; Left and Right name the side keys
    test("level 9: GetBindingText shortens the modifiers with a second argument and names the side modifier keys", function()
        local f = function()
            return J(GetBindingText("ALT-CTRL-SHIFT-F1"), GetBindingText("ALT-CTRL-SHIFT-F1", "KEY_"), GetBindingText("ALT-F1", "KEY_", true), GetBindingText("ALT-"), GetBindingText("ALT-", "KEY_"),
                GetBindingText("SHIFT--", "KEY_"), GetBindingText("LSHIFT"), GetBindingText("RCTRL"), GetBindingText("NOSUCHKEY"), GetBindingText("SHIFT-NOSUCHKEY", true))
        end
        T.eq(ok(9, f, ERA), "returned [ALT-CTRL-SHIFT-F1|a-c-s-F1|a-F1|ALT-|a-|s--|Left SHIFT|Right CTRL|NOSUCHKEY|s-NOSUCHKEY]")
    end)

    test("level 9 bar: the coverage report counts the state-backed calls modeled and the harvest-backed ones measured", function()
        local restore = H.snapshot()
        T.finally(restore)
        local st = H.stubClient({ client = assert(H.clientSurface("era", ".")), widgets = true, gameData = true, level8 = true, level9 = true,
            clock = { start = 1, precise = true, frameStep = H.FRAME_STEP } })
        for _, name in ipairs({ "GetScreenHeight", "GetScreenWidth", "GetPhysicalScreenSize", "GetRealZoneText", "GetMouseFoci", "IsMouseButtonDown",
            "C_Map.GetBestMapForUnit", "UnitOnTaxi", "UnitPosition", "GetRaidTargetIndex", "IsModifiedClick", "UnitXP", "C_Seasons.GetActiveSeason",
            "GetBindingKey", "GetBindingAction", "GetBindingFromClick", "SetOverrideBindingClick", "SetBinding", "SaveBindings", "GetCurrentBindingSet", "C_KeyBindings.GetBindingByKey" }) do
            T.eq(st.installedFrom[name], "character-state", name)
        end
        for _, name in ipairs({ "C_AddOns.LoadAddOn", "C_AddOns.GetAddOnInfo", "C_ChatInfo.RegisterAddonMessagePrefix", "CombatLogGetCurrentEventInfo", "GetBindingText", "C_ClassColor.GetClassColor", "C_UIFileAsset.IsKnownFile" }) do
            T.eq(st.installedFrom[name], "fake_defaults.lua (behavior)", name)
        end
        for _, name in ipairs({ "C_Map.GetMapInfo", "C_Map.GetMapChildrenInfo", "C_Map.GetWorldPosFromMapPos" }) do
            T.eq(st.installedFrom[name], "harvest", name)
        end
    end)
end
-- === end of feat/bar-defaults ===

-- === feat/l9-widgetstate (second part): scale in the anchors, the cursor, object security, content height and the model ===
test("level 9 widget state: a scaled frame's rectangle is in its own units and moves the frames anchored to it", function()
    T.eq(ok(9, function()
        local f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(100, 50); f:SetScale(2); f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 10, 20)
        local g = CreateFrame("Frame", nil, UIParent)
        g:SetSize(10, 10); g:SetPoint("LEFT", f, "RIGHT", 0, 0)
        local kid = CreateFrame("Frame", nil, f)
        kid:SetSize(10, 10); kid:SetPoint("BOTTOMLEFT", 5, 5)
        return table.concat({ table.concat({ f:GetRect() }, "-"), f:GetRight(), g:GetLeft(), kid:GetLeft(), kid:GetBottom() }, ",")
    end, FOREVER), "returned [10-20-100-50,110,220,15,25]")
end)

test("level 9 widget state: the cursor is over the frame a test moved it to; IsMouseOver reads the rectangle and its offsets", function()
    T.eq(ok(9, function(ctx)
        local H = { moveCursor = ctx.moveCursor }
        local f = CreateFrame("Button", nil, UIParent) -- a plain Frame takes no mouse focus
        f:SetSize(100, 100); f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
        local out = { tostring(f:IsMouseOver()), tostring(f:IsMouseMotionFocus()), #GetMouseFoci() }
        H.moveCursor(f)
        local x, y = GetCursorPosition()
        out[#out + 1] = tostring(f:IsMouseOver()); out[#out + 1] = tostring(f:IsMouseMotionFocus()); out[#out + 1] = tostring(GetMouseFoci()[1] == f)
        out[#out + 1] = x .. "-" .. y
        H.moveCursor(nil, 50, 120)
        out[#out + 1] = tostring(f:IsMouseOver()); out[#out + 1] = tostring(f:IsMouseOver(30, 0, 0, 0)); out[#out + 1] = tostring(f:IsMouseMotionFocus())
        H.moveCursor(f); f:Hide()
        out[#out + 1] = tostring(f:IsMouseOver())
        H.moveCursor()
        return table.concat(out, ",")
    end, FOREVER), "returned [false,false,0,true,true,true,50-50,false,true,false,false]")
end)

test("level 9 widget state: a forbidden frame restricts anchoring and tainted code cannot access it; secret values stay off", function()
    withRealData() -- the recorded security reading of an addon frame must not hide what the model says of a forbidden one
    T.eq(ok(9, function()
        local f = CreateFrame("Frame", nil, UIParent)
        local before = { f:IsForbidden(), f:IsAnchoringRestricted(), f:CanBeAccessedInContext(), f:HasSecretValues() }
        f:AddForbiddenAspects(1)
        local was = issecure
        issecure = function() return false end
        local tainted = f:CanBeAccessedInContext()
        issecure = function() return true end
        local clean = f:CanBeAccessedInContext()
        issecure = was
        return table.concat({ tostring(before[1]), tostring(before[2]), tostring(before[3]), tostring(before[4]), tostring(f:IsForbidden()),
            tostring(f:IsAnchoringRestricted()), tostring(tainted), tostring(clean), tostring(f:HasSecretValues()) }, ",")
    end, FOREVER), "returned [false,false,true,false,true,true,false,true,false]")
end)

test("level 9 widget state: content height follows the text, and a model keeps what it shows", function()
    T.eq(ok(9, function()
        local h = CreateFrame("SimpleHTML", nil, UIParent)
        local none = h:GetContentHeight()
        h:SetText("one\ntwo")
        local m = CreateFrame("PlayerModel", nil, UIParent)
        local out = { tostring(m:GetDisplayInfo()), tostring(m:GetModelFileID()) }
        m:SetDisplayInfo(5)
        out[#out + 1] = tostring(m:GetDisplayInfo()); m:SetModel(123)
        out[#out + 1] = tostring(m:GetDisplayInfo()); out[#out + 1] = tostring(m:GetModelFileID())
        m:SetModel("Creature\\x.m2"); out[#out + 1] = tostring(m:GetModelFileID())
        m:SetModel(77); m:ClearModel(); out[#out + 1] = tostring(m:GetModelFileID())
        return none .. "," .. h:GetContentHeight() .. "," .. table.concat(out, ",")
    end, FOREVER), "returned [0,24,nil,nil,5,nil,123,nil,nil]")
end)
test("level 9 widget state: ctx.moveCursor and ctx.character input drive one cursor and one mouse focus rule", function()
    T.eq(ok(9, function(ctx)
        local lo = CreateFrame("Button", nil, UIParent); lo:SetSize(100, 100); lo:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
        local hi = CreateFrame("Button", nil, UIParent); hi:SetSize(40, 40); hi:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 10, 10)
        hi:SetFrameLevel(lo:GetFrameLevel() + 5)
        ctx.character({ input = { buttons = { "LeftButton" }, pointer = { 20, 20 } } })
        local a = { tostring(hi:IsMouseOver()), tostring(GetMouseFoci()[1] == hi), tostring(hi:IsMouseMotionFocus()) }
        ctx.moveCursor(lo) -- the center of lo (50, 50) is under hi too: the topmost frame takes the focus, not the frame moved to
        local x, y = GetCursorPosition()
        local b = { x .. "-" .. y, tostring(GetMouseFoci()[1] == hi), tostring(lo:IsMouseOver()), tostring(lo:IsMouseMotionFocus()) }
        ctx.moveCursor(nil, 80, 80)
        local c = { tostring(GetMouseFoci()[1] == lo), tostring(IsMouseButtonDown("LeftButton")) }
        ctx.character({ input = { pointer = { 20, 20 } } })
        local d = { tostring(GetMouseFoci()[1] == hi), tostring(hi:IsMouseOver()) }
        ctx.moveCursor()
        local e = { tostring(#GetMouseFoci()), GetCursorPosition() }
        return table.concat(a, ",") .. "#" .. table.concat(b, ",") .. "#" .. table.concat(c, ",") .. "#" .. table.concat(d, ",") .. "#" .. table.concat(e, ",")
    end, FOREVER), "returned [true,true,true#50-50,true,true,false#true,true#true,true#0,960,540]")
end)

test("level 8: ctx.moveCursor needs level 9", function()
    local _, s = at(8, function(ctx) return ctx.moveCursor() end, FOREVER)
    T.ok(not s.ok and tostring(s.detail):find("needs offline level 9", 1, true), tostring(s.detail))
end)
-- === end of feat/l9-widgetstate (second part) ===
-- === feat/bar-api: API answers that read the state (casting, cursor, stats, quest giver, loot, pvp, bindings, census data) ===
-- Each test sets the state with ctx.character and reads the answer the function gives; level 8 keeps its old answer where one test shows it.
test("level 9 bar-api: UnitCastingInfo and UnitChannelInfo answer from the casting state, and the cast events fire", function()
    T.eq(ok(9, function(ctx)
        local got = watch("UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_STOP")
        local idle = J(UnitCastingInfo("target"), UnitChannelInfo("target"))
        ctx.character({ target = { name = "Mage", class = "MAGE", hostile = true },
            casting = { target = { name = "Fireball", spellID = 133, duration = 3, elapsed = 1, notInterruptible = true, targetName = "Tester", targetClass = "WARRIOR" },
                player = { name = "Arcane Missiles", spellID = 5143, duration = 5, channel = true } } })
        local n, _, _, s, e, trade, castID, noInt, id = UnitCastingInfo("target")
        local cn, _, _, cs, ce, _, cNoInt, cid = UnitChannelInfo("player")
        local now = math.floor(GetTime() * 1000 + 0.5)
        local mid = J(n, e - s, now - s, trade, castID ~= nil, noInt, id, UnitChannelInfo("target"), cn, ce - cs, cNoInt, cid, UnitCastingInfo("player"),
            UnitSpellTargetName("target"), UnitSpellTargetClass("target"))
        ctx.character({ casting = false })
        return idle .. "#" .. mid .. "#" .. J(UnitCastingInfo("target"), UnitChannelInfo("player")) .. "#" .. table.concat(got, ",")
    end, FOREVER), "returned [nil|nil#Fireball|3000|1000|false|true|true|133|nil|Arcane Missiles|5000|false|5143|nil|Tester|WARRIOR#nil|nil#UNIT_SPELLCAST_CHANNEL_START|player|nil|5143,UNIT_SPELLCAST_START|target|Cast-3-0-0-0-133-0000000000|133,UNIT_SPELLCAST_STOP|target|Cast-3-0-0-0-133-0000000000|133]")
end)

test("level 9 bar-api: an empowered cast answers its stages and hold time", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ casting = { player = { name = "Fire Breath", spellID = 357208, duration = 3.5, channel = true, empower = { stages = { 1, 0.75, 0.75 }, hold = 1 } } } })
        local _, _, _, _, _, _, _, _, empowered, stages = UnitChannelInfo("player")
        return J(empowered, stages, GetUnitEmpowerStageDuration("player", 0), GetUnitEmpowerStageDuration("player", 2), GetUnitEmpowerStageDuration("player", 5),
            GetUnitEmpowerHoldAtMaxTime("player"), GetUnitEmpowerHoldAtMaxTime("target"))
    end, FOREVER), "returned [true|3|1000|750|0|1000|0]")
    charError({ casting = { player = {} } }, "casting: player is")
end)

test("level 9 bar-api: the cursor keeps what is picked up, an action swap goes through the cursor, a bag takes the item", function()
    T.eq(ok(9, function(ctx)
        local got = watch("CURSOR_CHANGED", "ACTIONBAR_SLOT_CHANGED", "BAG_UPDATE")
        ctx.character({ known = { 78 }, bags = { [0] = { slots = {} } }, actionbars = { [3] = { type = "item", id = 118 } } })
        local a = J(CursorHasItem(), GetCursorInfo())
        PickupSpell(78)
        local b = J(CursorHasItem(), GetCursorInfo())
        PlaceAction(3) -- the spell goes in the slot, the item the slot held comes onto the cursor
        local c = J(GetActionInfo(3), CursorHasItem(), GetCursorInfo())
        PutItemInBackpack()
        local d = J(CursorHasItem(), C_Container.GetContainerNumFreeSlots(0), (C_Container.GetContainerItemInfo(0, 1) or {}).itemID)
        PickupAction(3)
        ClearCursor()
        return table.concat({ a, b, c, d, J(GetCursorInfo(), HasAction(3)), table.concat(got, ",") }, "#")
    end, ERA), "returned [false|nil#false|spell|1|spell|78#spell|true|item|118||cffffffff|Hitem:118::::::::60::::::::::|h[Minor Healing Potion]|h|r#false|19|118#nil|false#BAG_UPDATE|0,ACTIONBAR_SLOT_CHANGED|3,CURSOR_CHANGED,ACTIONBAR_SLOT_CHANGED|3,CURSOR_CHANGED,BAG_UPDATE|0,CURSOR_CHANGED,ACTIONBAR_SLOT_CHANGED|3,CURSOR_CHANGED,CURSOR_CHANGED]")
end)

test("level 9 bar-api: unit flags, absorbs, range, interact distance, threat and the GUID registry answer from the unit state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ player = { guid = nil, role = "TANK" },
            target = { name = "Defias", level = 12, hostile = true, tapDenied = true, feignDeath = true, absorb = 40, healAbsorb = 5, distance = 20,
                threatDetail = { tanking = true, status = 3, scaledPct = 100, rawPct = 90, value = 1234 }, family = "Wolf", familyID = 1 },
            group = { type = "party", members = { { name = "Anna", class = "PRIEST", outOfRange = true, readyCheck = "ready", mainTank = true, health = 30, maxHealth = 100, mana = nil, vehicle = true },
                { name = "Bob", class = "MAGE", guid = "Player-0000-0000BEEF" } } } })
        local _, _, _, _, _, name = GetPlayerInfoByGUID("Player-0000-0000BEEF")
        return table.concat({ J(UnitIsTapDenied("target"), UnitIsFeignDeath("target"), UnitIsTapDenied("party1"), UnitGetTotalAbsorbs("target"), UnitGetTotalHealAbsorbs("target")),
            J(UnitInRange("party1"), UnitInRange("party2"), UnitInRange("player"), UnitInRange("target")),
            J(CheckInteractDistance("target", 1), CheckInteractDistance("target", 3), UnitDistanceSquared("target"), UnitDistanceSquared("focus")),
            J(UnitDetailedThreatSituation("target")), J(UnitDetailedThreatSituation("party1")), J(GetThreatStatusColor(3)),
            J(UnitCreatureFamily("target"), UnitPVPName("party1"), UnitHealthMissing("party1"), UnitInVehicle("party1"), UnitHasVehicleUI("party2")),
            J(GetPartyAssignment("MAINTANK", "party1"), GetPartyAssignment("MAINTANK", "party2"), GetPartyAssignment("MAINASSIST", "party1"), GetReadyCheckStatus("party1")),
            J(name, select(2, GetPlayerInfoByGUID("Player-0000-0000BEEF")), GetPlayerInfoByGUID("nope"), UnitNameFromGUID and UnitNameFromGUID("Player-0000-0000BEEF")) }, "#")
    end, FOREVER), "returned [true|true|false|40|5#false|true|true|false|false#true|false|400|0|false#true|3|100|90|1234#nil#1|0|0#Wolf|Anna|70|true|false#true|false|false|ready#Bob|MAGE|nil|Bob]")
end)

test("level 9 bar-api: UnitSetRole, TargetUnit and SetRaidTarget change the state and fire their events", function()
    T.eq(ok(9, function(ctx)
        local got = watch("PLAYER_ROLES_ASSIGNED", "PLAYER_TARGET_CHANGED", "RAID_TARGET_UPDATE")
        ctx.character({ group = { type = "party", members = { { name = "Anna", class = "PRIEST" } } } })
        UnitSetRole("party1", "HEALER")
        TargetUnit("party1")
        SetRaidTarget("target", 8)
        local a = J(UnitGroupRolesAssigned("party1"), UnitName("target"), GetRaidTargetIndex("target"), GetRaidTargetIndex("player"))
        SetRaidTarget("target", 0)
        return a .. "#" .. J(GetRaidTargetIndex("target")) .. "#" .. table.concat(got, ",")
    end, ERA), "returned [HEALER|Anna|8|nil#nil#PLAYER_ROLES_ASSIGNED,PLAYER_TARGET_CHANGED,RAID_TARGET_UPDATE,RAID_TARGET_UPDATE]")
end)

test("level 9 bar-api: combat statistics, speed and the player's conditions answer from the state", function()
    T.eq(ok(9, function(ctx)
        local idle = J(GetSpellCritChance(2), GetCombatRating(1), GetHaste(), GetExpertise(), UnitAttackPower("player"), UnitArmor("player"), IsFlying(), GetComboPoints("player", "target"))
        ctx.character({ stats = { spellCrit = { [2] = 7.5, default = 1 }, rating = { [1] = 80 }, haste = 12, expertiseList = { 3, 4, 5 },
            attackPower = { 100, 20, -5 }, armorList = { 500, 900, 900, 0, 0 }, spellDamage = { [4] = 30 }, resistance = { [2] = { 0, 40, 40, 0 } } },
            player = { flying = true, mounted = true, comboPoints = 4, swimming = false, moving = true, currentSpeed = 14, runSpeed = 7 } })
        return idle .. "#" .. J(GetSpellCritChance(2), GetSpellCritChance(3), GetCombatRating(1), GetCombatRating(2), GetHaste(), GetExpertise()) ..
            "#" .. J(UnitAttackPower("player"), UnitArmor("player")) .. "#" .. J(GetSpellBonusDamage(4), UnitResistance("player", 2)) ..
            "#" .. J(IsFlying(), IsMounted(), IsSwimming(), IsPlayerMoving(), GetComboPoints("player", "target"), GetUnitSpeed("player"), select(2, GetUnitSpeed("player")), select(4, GetUnitSpeed("player")), GetUnitSpeed("target"))
    end, FOREVER), "returned [0|0|0|0|0|0|false|0#7.5|1|80|0|12|3|4|5#100|500|900|900|0#30|0|40|40|0#true|true|false|true|4|14|7|4.722222|0|0|0|0]", "Forever: UnitArmor answers four values (gap M15)")
end)

test("level 9 bar-api: forms, runes and totems answer from the player's lists", function()
    T.eq(ok(9, function(ctx)
        local idle = J(GetNumShapeshiftForms(), GetShapeshiftForm(), GetShapeshiftFormID(), GetTotemInfo(1))
        ctx.character({ player = { forms = { { name = "Bear Form", spellID = 5487, formID = 5, icon = 132276 }, { name = "Cat Form", spellID = 768, formID = 1, active = true } },
            runes = { { start = 10, duration = 10, ready = false, type = 1 } }, totems = { [1] = { name = "Searing Totem", start = 5, duration = 60 } } },
            cooldowns = { spells = { [768] = { start = 100, duration = 1.5 } } } })
        return idle .. "#" .. J(GetNumShapeshiftForms(), GetShapeshiftForm(), GetShapeshiftFormID(), GetShapeshiftFormInfo(2)) .. "#" .. J(GetShapeshiftFormCooldown(2)) ..
            "#" .. J(GetRuneCooldown(1), GetRuneType(1), GetRuneCooldown(2)) .. "#" .. J(GetTotemInfo(1)) .. "#" .. J(GetTotemInfo(2))
    end, ERA), "returned [0|0|nil|false||0|0|nil#2|2|1|134400|Cat Form|true|true|768#100|1.5|1#10|1#true|Searing Totem|5|60|134400#false||0|0|nil]")
end)

test("level 9 bar-api: the quest giver, the quest log and a turn in answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("QUEST_DETAIL", "QUEST_ACCEPTED", "QUEST_PROGRESS", "QUEST_COMPLETE", "QUEST_TURNED_IN", "QUEST_FINISHED", "PLAYER_MONEY")
        local idle = J(GetNumAvailableQuests(), GetNumActiveQuests(), GetQuestID(), IsQuestCompletable(), GetNumQuestChoices())
        ctx.character({ questgiver = { available = { { id = 100, title = "Wolves", level = 5, rewardMoney = 300, rewardXP = 450, choices = { 2589, 2592 } } },
            active = { { id = 200, title = "Sacks", completable = true, rewardMoney = 50 } } },
            quests = { { id = 200, title = "Sacks", level = 4, objectives = { { text = "Sack 1/1", done = true } } } } })
        local a = J(GetNumAvailableQuests(), GetNumActiveQuests(), GetAvailableTitle(1), GetActiveTitle(1), GetAvailableQuestInfo(1))
        SelectAvailableQuest(1)
        local b = J(GetQuestID(), GetNumQuestChoices(), GetQuestItemInfo("choice", 1), GetQuestItemLink("choice", 2))
        AcceptQuest()
        local c = J(GetNumAvailableQuests(), GetNumQuestLogEntries(), GetQuestID())
        SelectActiveQuest(1)
        local d = J(GetQuestID(), IsQuestCompletable(), GetActiveQuestID and GetActiveQuestID(1))
        CompleteQuest()
        GetQuestReward()
        local e = J(GetNumActiveQuests(), GetNumQuestLogEntries(), GetMoney(), C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(200))
        SelectQuestLogEntry(1)
        return table.concat({ idle, a, b, c, d, e, table.concat(got, ",") }, "#")
    end, ERA), "returned [0|0|0|false|0#1|1|Wolves|Sacks|false|0|false|false|100#100|2|Linen Cloth||cffffffff|Hitem:2592::::::::60::::::::::|h[Wool Cloth]|h|r#0|2|0#200|true|nil#0|1|50|true#QUEST_DETAIL,QUEST_ACCEPTED|2|100,QUEST_FINISHED,QUEST_PROGRESS,QUEST_COMPLETE,PLAYER_MONEY,QUEST_TURNED_IN|200|0|50,QUEST_FINISHED]")
end)

test("level 9 bar-api: a quest with a reward choice is not turned in without the choice; the quest log entry reads its rewards and XP", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ questgiver = { available = {}, active = { { id = 7, title = "Choose", completable = true, choices = { 2589, 2592 }, rewardMoney = 10 } } },
            quests = { { id = 7, title = "Choose", objectives = {}, rewardXP = 900, rewards = { { id = 2589, count = 2 } }, watched = true } } })
        SelectActiveQuest(1)
        GetQuestReward(nil)
        local kept = GetNumQuestLogEntries()
        GetQuestReward(2)
        local logged = J(GetNumQuestLogEntries(), GetMoney())
        ctx.character({ quests = { { id = 7, title = "Choose", objectives = {}, rewardXP = 900, rewards = { { id = 2589, count = 2 } }, watched = true } } })
        SelectQuestLogEntry(1)
        local a = J(GetQuestLogRewardXP(), GetQuestLogItemLink("reward", 1) ~= nil, GetQuestLogItemLink("reward", 2), IsQuestWatched(1))
        RemoveQuestWatch(1)
        return J(kept, logged, a, IsQuestWatched(1))
    end, ERA), "returned [1|0|10|900|true|nil|true|false]")
end)

test("level 9 bar-api: loot slots, loot rolls and a repair answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("LOOT_SLOT_CLEARED", "LOOT_CLOSED", "CANCEL_LOOT_ROLL", "START_LOOT_ROLL", "PLAYER_MONEY")
        ctx.character({ loot = { 2589, { money = 150 }, { id = 2592, count = 2 } }, money = 100,
            lootRolls = { { item = 2592, timeLeft = 30000, canNeed = false, bop = true } },
            equipment = { [1] = { id = 12640, durability = 20, maxDurability = 60, repairCost = 5 } }, merchant = { canRepair = true } })
        local a = J(GetLootSlotType(1), GetLootSlotType(2), GetLootSlotType(3), GetLootSlotType(4))
        LootSlot(1); LootSlot(2)
        local b = J(LootSlotHasItem(1), GetLootSlotLink(1), GetMoney(), C_Container.GetContainerNumFreeSlots(0), GetNumLootItems(), GetLootSlotType(1))
        local c = J(GetLootRollItemInfo(1)) .. "|" .. J(GetLootRollTimeLeft(1), GetLootRollItemLink(1) ~= nil, GetLootRollTimeLeft(2))
        RollOnLoot(1, 2)
        local d = J(GetLootRollTimeLeft(1), CanMerchantRepair())
        CloseLoot()
        local before = GetMoney()
        RepairAllItems()
        return table.concat({ a, b, c, d, J(GetNumLootItems(), before, GetMoney(), GetInventoryItemDurability(1)), table.concat(got, ",") }, "#")
    end, ERA), "returned [1|2|1|0#false|nil|250|19|3|0#132911|Wool Cloth|1|1|true|false|true|false|30000|true|0#0|true#0|250|50|60|60#PLAYER_MONEY,START_LOOT_ROLL|1|30000,LOOT_SLOT_CLEARED|1,PLAYER_MONEY,LOOT_SLOT_CLEARED|2,CANCEL_LOOT_ROLL|1,LOOT_CLOSED,PLAYER_MONEY]")
end)

test("level 9 bar-api: crafts, battlegrounds, arena opponents, bindings, channels, Battle.net friends, mirror timers and the Encounter Journal selection", function()
    T.eq(ok(9, function(ctx)
        local idle = J(GetNumCrafts(), GetBattlefieldStatus(1), GetNumBattlefieldScores(), GetNumBindings(), GetModifiedClick("AUTOLOOTTOGGLE"), GetChannelName(1), BNGetNumFriends(),
            GetMirrorTimerInfo(1), GetNumMacros())
        ctx.character({ craft = { name = "Enchanting", recipes = { { name = "Enchant Bracer", reagents = { { 2589, 2 } }, item = 2592 } } },
            tradeskill = { name = "Tailoring", rank = 5, max = 75, recipes = { { name = "Linen Bag", reagents = { { 2589, 6 } }, item = 4238 } } },
            pvp = { queues = { { status = "queued", mapName = "Warsong Gulch", instanceID = 0, teamSize = 0, expires = 5000 } },
                scores = { { name = "Anna", killingBlows = 2, honorableKills = 5, deaths = 1, faction = 1, class = "Priest", classToken = "PRIEST" } }, arena = { { specID = 62, gender = 3 } } },
            bindings = { list = { { command = "ACTIONBUTTON1", category = "ACTIONBAR", key1 = "1" } }, modifiedClick = { AUTOLOOTTOGGLE = "SHIFT" } },
            channels = { { name = "General - Elwynn Forest", instanceID = 1 }, { name = "Trade" } }, bnet = { friends = { { online = true, favorite = true }, {} } },
            mirror = { { timer = "BREATH", value = 30000, max = 60000, scale = -1, label = "Breath" } },
            macros = { { name = "Heal", body = "/cast Flash Heal" }, { name = "Mine", body = "#showtooltip\n/cast [@mouseover] Smite", character = true } }, known = { 2061, 585 },
            spellbook = { tabs = { { name = "General", spells = { 2061, 585 } } } } })
        SetModifiedClick("SELFCAST", "ALT")
        EJ_SelectTier(3); EJ_SelectInstance(63)
        return table.concat({ idle, J(GetNumCrafts(), GetCraftInfo(1)), J(GetCraftNumReagents(1), GetCraftReagentInfo(1, 1)), J(GetCraftItemLink(1) ~= nil, GetCraftReagentItemLink(1, 1) ~= nil, GetCraftDisplaySkillLine()),
            J(GetTradeSkillItemLink(1) ~= nil, GetTradeSkillReagentItemLink(1, 1) ~= nil), J(GetBattlefieldStatus(1)), J(GetBattlefieldPortExpiration(1), GetNumBattlefieldScores(), GetBattlefieldScore(1)),
            J(GetNumArenaOpponentSpecs(), GetArenaOpponentSpec(1)), J(GetNumBindings(), GetBinding(1), GetModifiedClick("AUTOLOOTTOGGLE"), GetModifiedClick("SELFCAST")),
            J(GetChannelName(2), GetChannelName("General - Elwynn Forest"), GetChannelName(3), GetChannelList()), J(BNGetNumFriends()), J(GetMirrorTimerInfo(2)),
            J(GetNumMacros(), GetMacroInfo(1), GetMacroInfo(121), GetMacroSpell(1), GetMacroSpell(121)), J(EJ_GetCurrentTier()) }, "#")
    end, ERA), "returned [0|none|0|0|SHIFT|0|0|UNKNOWN|0|0#1|Enchant Bracer||optimal|0|false|0|0#1|Linen Cloth|132889|2|0#true|true|Enchanting#true|true#queued|Warsong Gulch|0|0|0|0|false#5000|1|Anna|2|5|1|0|1|0|nil|Priest|PRIEST|0|0#1|62|3#1|ACTIONBUTTON1|SHIFT|ALT#2|1|0|1|General - Elwynn Forest|false|2|Trade|false#2|1|1|1#BREATH|30000|60000|-1|0|Breath|0#1|Heal|Mine|2061|585#3]")
end)

test("level 9 bar-api: macros and spells go on the cursor, a spell link and sub text answer from the spellbook", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ macros = { { name = "Heal", body = "/cast Flash Heal" } }, known = { 2061 },
            spellbook = { tabs = { { name = "General", spells = { 2061, { id = 585, rank = "Rank 2", passive = false }, { id = 20580, passive = true } } } } } })
        PickupMacro(1)
        local a = J(GetCursorInfo())
        PickupSpellBookItem(2, "spell")
        local b = J(GetCursorInfo())
        PickupSpell("Spell 20580")
        ClearCursor()
        local link, id = GetSpellLink(585)
        return table.concat({ a, b, J(link, id), J(GetSpellSubtext(585), IsPassiveSpell(20580), IsPassiveSpell(585), IsUsableSpell(2061), IsUsableSpell(9999), IsSpellKnownOrOverridesKnown(2061)) }, "#")
    end, ERA), "returned [macro|1#spell|2|spell|585#|cff71d5ff|Hspell:585:0|h[Smite]|h|r|585#Rank 2|true|false|true|false|true]")
end)

test("level 9 bar-api: the pet's actions, experience and spells answer from the pet state", function()
    T.eq(ok(9, function(ctx)
        local idle = J(PetHasActionBar(), GetPetActionInfo(1), HasPetSpells(), GetPetExperience())
        ctx.character({ pet = { name = "Rex", actions = { { name = "Attack", texture = 132152, active = true, autoCastAllowed = false, spellID = 1 } }, spells = 4, xp = 50, xpMax = 200 },
            cooldowns = { petactions = { [1] = { start = 10, duration = 5 } } } })
        PickupPetAction(1)
        return idle .. "#" .. J(PetHasActionBar(), GetPetActionInfo(1), GetPetActionInfo(2), HasPetSpells(), GetPetExperience(), GetPetActionCooldown(1), GetCursorInfo())
    end, ERA), "returned [false|nil|nil|0|0#true|Attack|nil|4|50|10|petaction|1]")
end)

test("level 9 bar-api: the census gives the classes, the expansion, number abbreviation, coin strings and GetText", function()
    T.eq(ok(9, function()
        return J(GetNumClasses(), GetClassInfo(1), GetClassInfo(11), GetClassInfo(6), GetClassInfo(99)) .. "#" .. J(AbbreviateNumbers(999), AbbreviateNumbers(1000), AbbreviateNumbers(1234), AbbreviateNumbers(15500), AbbreviateNumbers(1250000),
            AbbreviateNumbers(25000000), AbbreviateNumbers(123456789)) .. "#" .. (J(GetCoinTextureString(0), GetCoinTextureString(12345, 12), GetCoinTextureString(30000)):gsub("\\", "/")) .. "#" ..
            J(GetText("FACTION_STANDING_LABEL1", 2), GetText("FACTION_STANDING_LABEL1", 3), GetText("NOT_A_TOKEN"), GetExpansionLevel(), GetMaxLevelForPlayerExpansion(),
            ClassicExpansionAtLeast and ClassicExpansionAtLeast(0), DoesTemplateExist and DoesTemplateExist("NoSuchTemplate"))
    end, ERA), "returned [9|Warrior|Druid|nil#999|1K|1.2K|15K|1.2M|25M|12M#0|TInterface/MoneyFrame/UI-CopperIcon:14:14:2:0|t|1|TInterface/MoneyFrame/UI-GoldIcon:12:12:2:0|t 23|TInterface/MoneyFrame/UI-SilverIcon:12:12:2:0|t 45|TInterface/MoneyFrame/UI-CopperIcon:12:12:2:0|t|3|TInterface/MoneyFrame/UI-GoldIcon:14:14:2:0|t#Hated|Hated|nil|0|60|true|false]")
    T.eq(ok(8, function() return J(UnitCastingInfo("player"), GetNumClasses(), AbbreviateNumbers(1234)) end, ERA), "returned [nil|nil]")
end)

test("level 9 bar-api: the spec groups, a title, the net stats, the time played and a screenshot answer from the state", function()
    T.eq(ok(9, function(ctx)
        local got = watch("TIME_PLAYED_MSG", "SCREENSHOT_SUCCEEDED", "PLAYER_ALIVE")
        local idle = J(GetNumTalentGroups(), GetActiveTalentGroup(), GetNetStats(), IsTrialAccount(), LoggingCombat(), GetBindLocation())
        ctx.character({ player = { net = { bandwidthIn = 1.5, latencyHome = 30, latencyWorld = 45 }, timePlayed = { total = 1000, level = 60 }, trial = true, bindLocation = "Goldshire",
            dead = true }, talents = { groups = 2, activeGroup = 2, tabs = { { name = "Arms", talents = { { name = "Deflection", rank = 3, maxRank = 5, id = 9 } } }, { name = "Fury", talents = {} } } } })
        RequestTimePlayed(); Screenshot(); LoggingCombat(true); RepopMe(); ctx.advance(0)
        return idle .. "#" .. J(GetNumTalentGroups(), GetActiveTalentGroup(), GetNetStats(), IsTrialAccount(), LoggingCombat(), GetBindLocation(), GetPrimaryTalentTree(), UnitIsGhost("player"), UnitIsDead("player")) ..
            "#" .. table.concat(got, ",")
    end, ERA), "returned [1|1|0|false|false|#2|2|1.5|true|true|Goldshire|1|true|false#SCREENSHOT_SUCCEEDED,PLAYER_ALIVE,TIME_PLAYED_MSG|1000|60]")
end)

test("level 9 bar-api: a clean state gives the old idle answers and a bad area raises", function()
    charError({ questgiver = { available = { {} } } }, "needs a title")
    charError({ macros = { {} } }, "needs a name")
    charError({ lootRolls = { {} } }, "needs an item")
    T.eq(ok(9, function(ctx)
        ctx.character({ casting = { player = { name = "X", spellID = 1 } }, questgiver = { available = { { title = "A" } } }, cursor = { type = "item", id = 2589 } })
        ctx.character({ reset = true })
        return J(UnitCastingInfo("player"), GetNumAvailableQuests(), CursorHasItem(), GetCursorInfo())
    end, ERA), "returned [nil|0|false|nil]")
end)
test("level 9 bar-api: abandoning a quest, weapon enchants, inspect range and the guild invite setting answer from the state", function()
    T.eq(ok(9, function(ctx)
        ctx.character({ quests = { { id = 1, title = "A", objectives = {} }, { id = 2, title = "B", objectives = {} } },
            player = { weaponEnchants = { main = { expires = 600000, charges = 0, id = 1 } } },
            target = { name = "Anna", class = "PRIEST", distance = 20 }, focus = { name = "Far", class = "MAGE", distance = 40 }, mouseover = { name = "Wolf", distance = 5 } })
        SelectQuestLogEntry(1); SetAbandonQuest(); AbandonQuest()
        local before = J(GetWeaponEnchantInfo())
        ctx.character({ player = { weaponEnchants = false } })
        SetAutoDeclineGuildInvites(true)
        return J((GetNumQuestLogEntries()), (GetQuestLogTitle(1))) .. "#" .. before .. "#" .. J(GetWeaponEnchantInfo()) .. "#" ..
            J(CanInspect("target"), CanInspect("focus"), CanInspect("mouseover"), CanInspect("nobody")) .. "#" .. J(GetAutoDeclineGuildInvites and GetAutoDeclineGuildInvites())
    end, ERA), "returned [1|B#true|600000|0|1|false|0|0|0|false|0|0|0#false|0|0|0|false|0|0|0|false|0|0|0#true|false|false|false#true]")
end)
-- === end of feat/bar-api ===

-- === feat/bar-defaults2: casts, nameplates, gossip, the encounter timeline, friends, the group finder, challenge mode, secrets and traits ===
-- Each area is empty at first and a test fills it with ctx.character; the answers follow the documented shapes.
do
    local function J(...) local o = {}; for i = 1, select("#", ...) do o[i] = tostring((select(i, ...))) end; return table.concat(o, "|") end
    local function watch(...)
        local got = {}
        local f = CreateFrame("Frame")
        for _, ev in ipairs({ ... }) do f:RegisterEvent(ev) end
        f:SetScript("OnEvent", function(_, ev, ...) got[#got + 1] = J(ev, ...) end)
        return got
    end
    local function nz(...) return tostring((...)) end
    local function r1(x) return ("%.1f"):format(x) end

    test("level 9 bar2: a unit's cast answers the cast and channel info and the duration objects, and nothing without a cast", function()
        T.eq(ok(9, function(ctx)
            local idle = J(nz(UnitCastingInfo("target")), nz(UnitChannelInfo("player")), UnitCastingDuration("player"):IsZero(), UnitChannelDuration("player"):GetTotalDuration())
            ctx.character({ target = { name = "Boar", cast = { name = "Fireball", spellID = 133, duration = 2.5, elapsed = 0.5, notInterruptible = true } },
                player = { cast = { name = "Fire Breath", spellID = 357208, channel = true, duration = 3, stages = { 1, 1, 1 }, hold = 1 } } })
            local name, text, _, startMs, endMs, trade, castID, noInt, spellID = UnitCastingInfo("target")
            local d = UnitCastingDuration("target")
            local cname, _, _, _, _, _, cNoInt, cSpell, empowered, nStages = UnitChannelInfo("player")
            local p, ph = UnitEmpoweredStagePercentages("player"), UnitEmpoweredStagePercentages("player", true)
            return idle .. "#" .. J(name, text, endMs - startMs, trade, noInt, spellID, nz(UnitChannelInfo("target")), nz(UnitCastingInfo("player"))) .. "#" ..
                J(d:GetTotalDuration(), r1(d:GetRemainingDuration()), cname, cNoInt, cSpell, empowered, nStages, UnitChannelDuration("player"):GetTotalDuration(),
                UnitEmpoweredChannelDuration("player"):GetTotalDuration(), UnitEmpoweredChannelDuration("player", true):GetTotalDuration(), #p, r1(p[1] * 3), p[3],
                r1(ph[1] * 4), ph[3], J(unpack(UnitEmpoweredStageDurations("player"))))
        end, FOREVER), "returned [nil|nil|true|0#Fireball|Fireball|2500|false|true|133|nil|nil#2.5|2.0|Fire Breath|false|357208|true|3|3|3|4|3|1.0|1|1.0|0.75|1|1|1]")
    end)

    test("level 9 bar2: a bad cast raises with its shape", function()
        local _, s = at(9, function(ctx) ctx.character({ target = { name = "Boar", cast = { name = "Fireball" } } }) end, ERA)
        T.eq(s.ok, false)
        T.ok(nz(s.detail):find("a cast is { name", 1, true), nz(s.detail))
    end)

    test("level 9 bar2: a nameplate per listed unit, the added and removed events, and the plate of a unit by token", function()
        T.eq(ok(9, function(ctx)
            local got = watch("NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED")
            local idle = J(#C_NamePlate.GetNamePlates(), nz(C_NamePlate.GetNamePlateForUnit("nameplate1")))
            ctx.character({ nameplates = { { name = "Boar", guid = "Creature-0-0-0-0-1-0000000001" }, { name = "Wolf" } },
                target = { name = "Boar", guid = "Creature-0-0-0-0-1-0000000001" } })
            local plates = C_NamePlate.GetNamePlates()
            local viaTarget = C_NamePlate.GetNamePlateForUnit("target")
            local a = J(#plates, plates[2].namePlateUnitToken, plates[2].UnitFrame.unit, UnitName("nameplate2"), viaTarget == plates[1], nz(C_NamePlate.GetNamePlateForUnit("focus")))
            C_NamePlate.SetNamePlateSize(120, 50)
            local size = J(C_NamePlate.GetNamePlateSize())
            ctx.character({ nameplates = {} })
            return idle .. "#" .. a .. "#" .. size .. "#" .. J(#C_NamePlate.GetNamePlates(), UnitExists("nameplate1")) .. "#" .. table.concat(got, ",")
        end, ERA), "returned [0|nil#2|nameplate2|nameplate2|Wolf|true|nil#120|50#0|false#NAME_PLATE_UNIT_ADDED|nameplate1,NAME_PLATE_UNIT_ADDED|nameplate2,NAME_PLATE_UNIT_REMOVED|nameplate1,NAME_PLATE_UNIT_REMOVED|nameplate2]")
    end)

    -- gap I18: the slot of a mirror timer is fixed (BREATH is 2) and the answer has seven values; an empty slot answers UNKNOWN and zeros.
    test("level 9 bar2: GetMirrorTimerInfo answers by slot with seven values", function()
        T.eq(ok(9, function(ctx)
            ctx.character({ mirrors = { { timer = "BREATH", value = 60000, maxvalue = 60000, scale = -1, label = "Breath" } } })
            return J(J(GetMirrorTimerInfo(1)), J(GetMirrorTimerInfo(2)), J(GetMirrorTimerInfo(3)))
        end, ERA), "returned [UNKNOWN|0|0|0|0||0|BREATH|60000|60000|-1|0|Breath|0|UNKNOWN|0|0|0|0||0]")
    end)

    -- gap I13: the gossip option and available quest fields measured on each client.
    test("level 9 bar2: a gossip option has icon 132053 and rewards only on Forever; an available quest has no isComplete", function()
        local function f(ctx)
            ctx.character({ gossip = { options = { { name = "Train" } }, availableQuests = { { title = "Wolves", questID = 77 } }, activeQuests = { { title = "Boars", questID = 78 } } } })
            local o, a, c = C_GossipInfo.GetOptions()[1], C_GossipInfo.GetAvailableQuests()[1], C_GossipInfo.GetActiveQuests()[1]
            return J(o.icon, o.status, o.flags, o.selectOptionWhenOnlyOption, type(o.rewards), tostring(a.isComplete), tostring(c.isComplete))
        end
        T.eq(ok(9, f, ERA), "returned [132053|0|0|false|nil|nil|false]")
        T.eq(ok(9, f, FOREVER), "returned [132053|0|0|false|table|nil|false]")
    end)

    -- gap I15: the default name plate size measured on each client.
    test("level 9 bar2: the default name plate size is the measured one on each client", function()
        T.eq(ok(9, function() return J(C_NamePlate.GetNamePlateSize()) end, ERA), "returned [152|55]")
        T.eq(ok(9, function() return J(C_NamePlate.GetNamePlateSize()) end, FOREVER), "returned [237.5|85]")
    end)

    test("level 9 bar2: gossip options, quests and friendship answer the documented structs and are empty at first", function()
        T.eq(ok(9, function(ctx)
            local idle = J(#C_GossipInfo.GetOptions(), #C_GossipInfo.GetAvailableQuests(), #C_GossipInfo.GetActiveQuests(), GetNumAvailableQuests(), C_GossipInfo.GetFriendshipReputation(1).standing)
            ctx.character({ gossip = { options = { { gossipOptionID = 40, name = "Browse your goods", icon = 130 }, { name = "Train me" } },
                availableQuests = { { title = "Wolves", questID = 77 } }, activeQuests = { { title = "Boars", questID = 78, isComplete = true } },
                friendship = { friendshipFactionID = 9, standing = 4200, name = "Friend", text = "Pal" } } })
            local o = C_GossipInfo.GetOptions()
            C_GossipInfo.SelectOption(40, "x", true)
            return idle .. "#" .. J(#o, o[1].name, o[1].orderIndex, o[2].gossipOptionID, o[2].status, #o[1].rewards, C_GossipInfo.GetAvailableQuests()[1].title,
                C_GossipInfo.GetAvailableQuests()[1].isTrivial, C_GossipInfo.GetActiveQuests()[1].isComplete, GetNumAvailableQuests(), GetNumActiveQuests(),
                C_GossipInfo.GetNumActiveQuests(), C_GossipInfo.GetFriendshipReputation(9).standing, C_GossipInfo.GetFriendshipReputation(9).maxRep) .. "#" ..
                J(ctx.character().gossip.selected.id, ctx.character().gossip.selected.confirmed)
        end, FOREVER), "returned [0|0|0|0|0#2|Browse your goods|0|2|0|0|Wolves|false|true|0|0|1|4200|0#40|true]")
    end)

    test("level 9 bar2: the encounter timeline lists the events, their state and the time left, and fires the added event", function()
        T.eq(ok(9, function(ctx)
            local got = watch("ENCOUNTER_TIMELINE_EVENT_ADDED", "ENCOUNTER_TIMELINE_EVENT_REMOVED")
            local idle = J(#C_EncounterTimeline.GetEventList(), nz(C_EncounterTimeline.GetEventInfo(1)), C_EncounterTimeline.GetViewType())
            ctx.character({ encounters = { viewType = 1, events = { { id = 5, spellID = 99, spellName = "Cleave", duration = 30, elapsed = 10 },
                { id = 6, spellName = "Pause", duration = 20, elapsed = 5, state = 1 } } } })
            local info = C_EncounterTimeline.GetEventInfo(5)
            local out = J(#C_EncounterTimeline.GetEventList(), info.spellName, info.severity, nz(info.elapsed), C_EncounterTimeline.GetEventState(5), C_EncounterTimeline.GetEventState(6),
                r1(C_EncounterTimeline.GetEventTimeRemaining(5)), C_EncounterTimeline.GetEventTimeRemaining(6), C_EncounterTimeline.GetViewType(), nz(C_EncounterTimeline.GetEventState(9)))
            ctx.character({ encounters = { events = {} } })
            return idle .. "#" .. out .. "#" .. #got
        end, FOREVER), "returned [0|nil|0#2|Cleave|0|nil|0|1|20.0|15|1|nil#4]")
    end)

    test("level 9 bar2: friends and Battle.net accounts answer from the social state, empty at first", function()
        T.eq(ok(9, function(ctx)
            local idle = J(C_FriendList.GetNumFriends(), BNGetNumFriends(), nz(C_BattleNet.GetAccountInfoByID(1)), nz(C_FriendList.GetFriendInfo("Nobody")))
            ctx.character({ social = { friends = { { name = "Anna", level = 20, connected = true, className = "Mage" }, { name = "Bob", level = 5 } },
                bnet = { { bnetAccountID = 11, accountName = "Pal", battleTag = "Pal#0001", games = { { gameAccountID = 21, characterName = "Palchar", isOnline = true, playerGuid = "Player-1-2" } } },
                    { bnetAccountID = 12, games = {} } } } })
            local a = C_BattleNet.GetAccountInfoByID(11)
            return idle .. "#" .. J(C_FriendList.GetNumFriends(), C_FriendList.GetNumOnlineFriends(), C_FriendList.GetFriendInfo("Anna").className, C_FriendList.GetFriendInfo(2).name,
                C_FriendList.GetFriendInfo("Bob").connected, J(BNGetNumFriends()), a.battleTag, a.gameAccountInfo.characterName, a.gameAccountInfo.clientProgram,
                C_BattleNet.GetFriendAccountInfo(2).bnetAccountID, C_BattleNet.GetFriendNumGameAccounts(1), C_BattleNet.GetFriendGameAccountInfo(1, 1).gameAccountID,
                C_BattleNet.GetGameAccountInfoByID(21).isOnline, C_BattleNet.GetGameAccountInfoByGUID("Player-1-2").characterName, nz(C_BattleNet.GetGameAccountInfoByID(99)))
        end, FOREVER), "returned [0|0|nil|nil#2|1|Mage|Bob|false|2|1|0|0|Pal#0001|Palchar|WoW|12|1|21|true|Palchar|nil]")
    end)

    test("level 9 bar2: the group finder and challenge mode answer from their areas", function()
        T.eq(ok(9, function(ctx)
            local idle = J(nz(C_LFGList.GetActivityInfoTable(5)), nz(C_LFGList.GetSearchResultInfo(1)), nz(C_ChallengeMode.GetActiveChallengeMapID()),
                C_ChallengeMode.IsChallengeModeActive(), #C_ChallengeMode.GetMapTable(), nz(C_PlayerInfo.GetPlayerMythicPlusRatingSummary("player")))
            ctx.character({ lfg = { activities = { [5] = { fullName = "Dungeon", shortName = "Dg", categoryID = 2 } },
                results = { { searchResultID = 3, name = "Group", numMembers = 4, activityIDs = { 5 } } } },
                challenge = { active = 375, maps = { { id = 375, name = "Mists", timeLimit = 1800, texture = 5 }, { id = 376, name = "Necrotic" } }, rating = { currentSeasonScore = 1500 } } })
            local nm, id, limit, tex, bg, map = C_ChallengeMode.GetMapUIInfo(375)
            return idle .. "#" .. J(C_LFGList.GetActivityInfoTable(5).fullName, C_LFGList.GetActivityInfoTable(5).isPvpActivity, C_LFGList.GetSearchResultInfo(3).numMembers,
                C_LFGList.GetSearchResultInfo(3).isDelisted, nz(C_LFGList.GetSearchResultInfo(4)), C_ChallengeMode.GetActiveChallengeMapID(), C_ChallengeMode.IsChallengeModeActive(),
                table.concat(C_ChallengeMode.GetMapTable(), ","), nm, id, limit, tex, bg, map, C_PlayerInfo.GetPlayerMythicPlusRatingSummary("player").currentSeasonScore,
                #C_PlayerInfo.GetPlayerMythicPlusRatingSummary("player").runs)
        end, FOREVER), "returned [nil|nil|nil|false|0|nil#Dungeon|false|4|false|nil|375|true|375,376|Mists|375|1800|5|0|0|1500|0]")
    end)

    test("level 9 bar2: secrets are never restricted on the classic client, and follow the secrets area on the other", function()
        local function f(ctx)
            local idle = J(C_Secrets.ShouldAurasBeSecret(), C_Secrets.HasSecretRestrictions(), C_Secrets.GetSpellAuraSecrecy(1))
            ctx.character({ secrets = { auras = true, spellAuras = { [7] = 1 } } })
            local a = J(C_Secrets.ShouldAurasBeSecret(), C_Secrets.ShouldUnitAuraIndexBeSecret(), C_Secrets.ShouldUnitIdentityBeSecret(), C_Secrets.HasSecretRestrictions(),
                C_Secrets.GetSpellAuraSecrecy(7), C_Secrets.GetSpellAuraSecrecy(8), issecretvalue(1))
            ctx.character({ secrets = { all = true } })
            return idle .. "#" .. a .. "#" .. J(C_Secrets.ShouldUnitIdentityBeSecret(), C_Secrets.CanCompareUnitTokens())
        end
        T.eq(ok(9, f, FOREVER), "returned [false|false|0#true|true|false|true|1|0|false#true|false]")
        T.eq(ok(9, f, ERA), "returned [false|false|0#false|false|false|false|0|0|false#false|true]")
    end)

    test("level 9 bar2: Forever secret proxies on UnitHealth and UnitPower raise on compare and satisfy issecretvalue (#476)", function()
        local function f(ctx)
            ctx.character({ secrets = { health = true, power = true } })
            local hp, pw = UnitHealth("player"), UnitPower("player")
            local okCmp = pcall(function() return hp > 0 end)
            return J(issecretvalue(hp), canaccessvalue(hp), issecretvalue(pw), okCmp)
        end
        T.eq(ok(9, f, FOREVER), "returned [true|false|true|false]")
        T.eq(ok(9, f, ERA), "returned [false|true|false|true]")
    end)

    test("level 9 bar2: ctx.slash resolves SlashCmdList metatable __index proxy (#476)", function()
        T.eq(ok(9, function(ctx)
            local ran = ""
            _G.SLASH_PROXYCMD1 = "/proxycmd"
            local backing = { PROXYCMD = function(msg) ran = "got:" .. msg end }
            local mt = getmetatable(SlashCmdList) or {}
            local oldIdx = mt.__index
            setmetatable(SlashCmdList, { __index = function(t, k) return backing[k] or (type(oldIdx) == "function" and oldIdx(t, k) or (type(oldIdx) == "table" and oldIdx[k])) end })
            ctx.slash("/proxycmd hello")
            return ran
        end, FOREVER), "returned [got:hello]")
    end)

    test("level 9 bar2: trait trees, configs and talents answer what a test fills, and nothing before", function()
        T.eq(ok(9, function(ctx)
            local idle = J(nz(C_ClassTalents.GetActiveConfigID()), nz(C_Traits.GetConfigInfo(1)), #C_Traits.GetTreeNodes(2), #C_ClassTalents.GetConfigIDsBySpecID(71), #C_SpecializationInfo.GetAllSelectedPvpTalentIDs())
            ctx.character({ traits = { activeConfigID = 1, configs = { [1] = { ID = 1, name = "Build", treeIDs = { 2 } } }, nodes = { [10] = { ID = 10, ranksPurchased = 1 } },
                entries = { [20] = { definitionID = 30 } }, definitions = { [30] = { spellID = 99 } }, trees = { [2] = { nodes = { 10 }, info = { ID = 2 } } },
                bySpec = { [71] = { 1 } }, lastSelected = { [71] = 1 }, pvpTalents = { 5, 6 }, talents = { [8] = { talentID = 8, name = "Sprint" } } } })
            return idle .. "#" .. J(C_ClassTalents.GetActiveConfigID(), C_Traits.GetConfigInfo(1).name, C_Traits.GetNodeInfo(1, 10).ranksPurchased, C_Traits.GetEntryInfo(1, 20).definitionID,
                C_Traits.GetDefinitionInfo(30).spellID, C_Traits.GetTreeNodes(2)[1], C_Traits.GetTreeInfo(1, 2).ID, C_ClassTalents.GetConfigIDsBySpecID(71)[1],
                C_ClassTalents.GetLastSelectedSavedConfigID(71), #C_SpecializationInfo.GetAllSelectedPvpTalentIDs(), C_SpecializationInfo.GetTalentInfo({ talentID = 8 }).name,
                nz(C_Traits.GetNodeInfo(1, 11)))
        end, FOREVER), "returned [nil|nil|0|0|0#1|Build|1|30|99|10|2|1|1|2|Sprint|nil]")
    end)

    test("level 9 bar2: mirror timers, equipment sets, spell costs, loot method, summons, race and tooltip data come from the state", function()
        T.eq(ok(9, function(ctx)
            local idle = J(nz(GetMirrorTimerProgress("BREATH")), RegionalUniqueNamesEnabled(), #C_EquipmentSet.GetEquipmentSetIDs(), #C_Spell.GetSpellPowerCost(1), C_PartyInfo.GetLootMethod() == Enum.LootMethod.Group, -- gap U14: solo answers Group on Forever 1.60.1 (measured)
                C_IncomingSummon.IncomingSummonStatus("player"), UnitRealmRelationship("player"), nz(UnitPvpClassification("player")), nz(UnitPhaseReason("player")))
            ctx.character({ mirrors = { { timer = "BREATH", value = 30000, maxvalue = 60000, scale = -1, label = "Breath" } }, equipmentSets = { [4] = { name = "Tank" }, [2] = { name = "Heal" } },
                player = { regionalNames = true, spellCosts = { [1] = { { name = "RAGE", cost = 10, type = 1 } } }, summonStatus = 1, realmRelation = 2, pvpClassification = "FlagCarrierHorde", phaseReason = 1, nextCast = 77 },
                group = { type = "party", members = { { name = "Anna" } } }, chatBubbles = { 1 }, cooldowns = { spells = { [9] = { charges = { current = 1, max = 2, start = 100, duration = 8 }, lossOfControl = { start = 5, duration = 3 } } } } })
            local c = C_Spell.GetSpellPowerCost(1)[1]
            local t = C_TooltipInfo.GetUnit("player")
            local d = C_Spell.GetSpellChargeDuration(9)
            return idle .. "#" .. J(GetMirrorTimerProgress("BREATH"), J(GetMirrorTimerInfo(2)), RegionalUniqueNamesEnabled(), table.concat(C_EquipmentSet.GetEquipmentSetIDs(), ","), c.name, c.cost, c.minCost,
                C_PartyInfo.GetLootMethod() == Enum.LootMethod.Group, C_IncomingSummon.IncomingSummonStatus("player"), UnitRealmRelationship("player"), UnitPvpClassification("player") == Enum.PvPUnitClassification.FlagCarrierHorde,
                UnitPhaseReason("player"), C_AssistedCombat.GetNextCastSpell(), #C_ChatBubbles.GetAllChatBubbles(), d:GetTotalDuration(), C_Spell.GetSpellLossOfControlCooldownInfo(9).duration,
                C_Spell.GetSpellLossOfControlCooldownInfo(10).duration, t.type, t.lines[1].leftText == UnitName("player"), nz(C_TooltipInfo.GetUnit("focus")))
        end, FOREVER), "returned [nil|false|0|0|true|0|1|nil|nil#30000|BREATH|30000|60000|-1|0|Breath|0|true|2,4|RAGE|10|10|true|1|2|true|1|77|1|8|3|0|2|true|nil]")
    end)
end
-- === end of feat/bar-defaults2 ===
W.finish()
