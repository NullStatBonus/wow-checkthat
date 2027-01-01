-- Offline level 9: Blizzard's own UI Lua for the names the census only stubs (#157).
-- The user names a local folder in .ct.env (CT_UI_SOURCE_ERA, CT_UI_SOURCE_FOREVER): a wow-ui-source checkout for that client or
-- the client's exported interface files, so it holds Interface/AddOns/Blizzard_*. Nothing here is copied into the repository, and
-- without a folder nothing runs: the hand ports of tests/fake_blizzard.lua stay the answer.
--
--   1. index    the utility addons' TOC files give the Lua files in load order (a client's own game types only); a scan of the
--               top-level text says which file defines each global function, mixin table and utility table.
--   2. sandbox  each file runs once in an environment whose reads fall through to the fake client (so Blizzard's own calls hit
--               the fake answers) and whose load-time writes stay in the sandbox. While a file loads, the engine's own functions
--               (CreateSecureDelegate), an inert answer for a census stub and a number for a missing Enum member are there. A frame a
--               file makes is the fake client's own. A file that errors (it needs a global the fake client lacks) is undone and tried
--               again after the others, then skipped.
--   3. install  only names the census has, and only where the fake client still has the census stub: a function replaces the stub,
--               and the real members of a census table replace its stub members. The path is marked "blizzard-ui" (the coverage
--               probe counts it as modeled). Nothing else of the sandbox reaches the fake client.
--
-- H.level8 loads this before tests/fake_blizzard.lua and the other hand ports. It clears st.generated for the names it installs, so
-- a hand port skips them: Blizzard's definition wins where the source has one, the hand port stays where it does not.
-- Startup installs helpers. Stock panels are opt-in and loaded only on demand.
local M = {}
M.here = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") or "tests"
-- Path fragments of the files whose names are never installed: Blizzard's scroll, input-icon, help-tip and tooltip widgets. Their mixins run an OnLoad
-- when a frame of a census template is made, the template data lacks the children their code reaches (a scroll bar's steppers and track), and
-- a real OnLoad fails where a stub did not. Measured: installing them failed 8 of 101 re-test addon loads. They wait for the XML of the source.
M.EXCLUDE = { "Blizzard_StaticPopup/" }
function M.excluded(id) for _, p in ipairs(M.EXCLUDE) do if id:find(p, 1, true) then return true end end return false end
local debug = debug -- the client hides it once addon code runs, and an addon that loads on demand still needs it here
local jitOff = jit and jit.off
local ioerr, dbgtb = io.stderr, debug.traceback
local function getBinCache()
    local bc = package.loaded["checkthat.binCache"]
    return type(bc) == "table" and bc.enabled() and bc or nil
end
local function precompileEntries(tbl)
    if type(tbl) ~= "table" or not string.dump then return end
    for _, entry in pairs(tbl) do
        if type(entry) == "table" and not entry.bytecode and type(entry.text) == "string" then
            local chunk = loadstring(entry.text, "@" .. entry.path, "t")
            if chunk then entry.bytecode, entry.text = string.dump(chunk), nil end
        end
    end
end
local inert = setmetatable({}, { __index = function(t, k) if type(k) ~= "number" then return t end end, __call = function(t) return t end, __newindex = function() end,
    -- What a stub that answers nothing would give where a value is used: no text, zero, false.
    __tostring = function() return "" end, __concat = function(a, b) return (a == nil or type(a) == "table" and "" or a) .. (b == nil or type(b) == "table" and "" or b) end,
    __add = function() return 0 end, __sub = function() return 0 end, __mul = function() return 0 end, __div = function() return 0 end,
    __mod = function() return 0 end, __pow = function() return 0 end, __unm = function() return 0 end,
    __lt = function() return false end, __le = function() return false end })
local loadingNow = false -- a function that answered inert while a file loaded answers nothing afterwards, as the stub does
local function inertCall() if loadingNow then return inert end end

-- Startup helpers, mixins, colours and utility tables. Auction data loads separately on demand.
M.ADDONS = { "Blizzard_SharedXMLBase", "Blizzard_SharedXML", "Blizzard_SharedXMLGame", "Blizzard_FrameXMLBase", "Blizzard_FrameXMLUtil",
    "Blizzard_Colors", "Blizzard_DebugUtil", "Blizzard_ShakeUtil", "Blizzard_UIParentUtil", "Blizzard_LFGUtil", "Blizzard_TimerunningUtil",
    "Blizzard_StaticPopup", "Blizzard_GamepadSharedUtility", "Blizzard_WeeklyRewardsUtil", "Blizzard_MapCanvasSecureUtil",
    "Blizzard_AsyncRequest", "Blizzard_AnimatedShine" }
-- TOC game types each client loads (AllowLoadGameType / ExcludeLoadGameType): classic for Classic Era, mainline and camelot for Forever.
M.GAME_TYPES = { era = { classic = true, vanilla = true }, forever = { mainline = true, camelot = true } }

local function readFile(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("*a"); f:close()
    return text
end

local function addonsFolder(root)
    for _, sub in ipairs({ "/Interface/AddOns", "/AddOns", "" }) do
        if readFile(root .. sub .. "/Blizzard_SharedXMLBase/Blizzard_SharedXMLBase.toc") then return root .. sub end
    end
end

local function tagList(tag)
    local set = {}
    for word in tag:gmatch("[%w_]+") do set[word:lower()] = true end
    return set
end

-- The Lua files of one TOC in order, for a client's game types. A [Family] or [Game] folder (the game resolves it) is not on disk: skipped.
function M.tocFiles(text, gameTypes, ext, resolve, bootstrapOnly)
    ext = ext or "lua"
    local files = {}
    -- A game exclusion wins even when its UI family is allowed (Forever's Blizzard_PVPUI).
    local excludedTypes = text:match("##%s*ExcludeLoadGameType:%s*([^\r\n]+)")
    if excludedTypes then
        for t in pairs(tagList(excludedTypes)) do if gameTypes[t] then return files end end
    end
    local allowedTypes = text:match("##%s*AllowLoadGameType:%s*([^\r\n]+)")
    if allowedTypes then
        local matches = false
        for t in pairs(tagList(allowedTypes)) do if gameTypes[t] then matches = true end end
        if not matches then return files end
    end
    for line in text:gmatch("[^\r\n]+") do
        if not line:match("^%s*#") and line:match("%S") and (not bootstrapOnly or line:find("%s%[Bootstrap%]")) then
            local path = line:gsub("%s+%[.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
            local allowed, excluded = nil, false
            for name, arg in line:gmatch("%[(%a+)%s+([^%]]*)%]") do
                if name == "AllowLoadGameType" then
                    allowed = false
                    for t in pairs(tagList(arg)) do if gameTypes[t] then allowed = true end end
                elseif name == "ExcludeLoadGameType" then
                    for t in pairs(tagList(arg)) do if gameTypes[t] then excluded = true end end
                end
            end
            if path and resolve and path:find("%[") then path = resolve(path) end -- [Family] and [Game] folders
            if path and (ext == "any" and (path:lower():match("%.lua$") or path:lower():match("%.xml$")) or path:lower():match("%." .. ext .. "$")) and allowed ~= false and not excluded and not path:find("%[") then
                files[#files + 1] = (path:gsub("\\", "/"))
            end
        end
    end
    return files
end

-- Which file defines each top-level name: function Name(, function Name.member( and function Name:method( (a table), Name = ...,
-- Name.member = .... Text scan, nothing runs. index.byName[name] lists "Addon/file.lua" in load order.
function M.scan(text, file, byName)
    local function add(name)
        local list = byName[name]
        if not list then list = {}; byName[name] = list end
        if list[#list] ~= file then list[#list + 1] = file end
    end
    for line in text:gmatch("[^\r\n]+") do
        local fname = line:match("^function%s+([%a_][%w_]*)")
        if not fname and file:match("^Blizzard_CombatLog/") then
            -- The menu factories share private state inside do blocks.
            fname = line:match("^%s+function%s+(Blizzard_CombatLog_%w+)%s*%(")
        elseif not fname and file:match("^Blizzard_QueueStatusFrame/") then
            fname = line:match("^%s+function%s+(QueueStatusFrame_%w+)%s*%(")
        elseif not fname and file == "Blizzard_SharedXMLBase/Pools.lua" then
            -- Pool collection constructors close over the private proxy mixin.
            fname = line:match("^%s+function%s+(CreateSecure%w+PoolCollection)%s*%(")
        elseif not fname and file == "Blizzard_WorldMap/Vanilla/Blizzard_WorldMap.lua" then
            -- Each dropdown keeps its selection callbacks in a private block.
            fname = line:match("^%s+function%s+(WorldMap%w+Dropdown_OnShow)%s*%(")
        elseif not fname and file == "Blizzard_FrameXML/SharedPetBattleTemplates.lua" then
            -- The exported parsers share private ability data and the expression environment.
            fname = line:match("^%s+function%s+(SharedPetAbilityTooltip_Parse%w+)%s*%(")
        elseif not fname and file == "Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua" then
            -- The initializer shares the stock enumerators' private frame caches.
            fname = line:match("^%s+(InitializeEnumerateContainerFrames)%s*=%s*function%s*%(")
        end
        if fname then add(fname)
        else
            -- The initializer can start on the next line. Reject == even at end of line.
            local g = line:match("^([%a_][%w_]*)%s*=%f[^=]") or line:match("^([%a_][%w_]*)%.[%a_][%w_]*%s*=%f[^=]")
            if g and g ~= "local" then add(g) end
        end
    end
end

-- The intrinsic frame types the XML of the utility addons declare (<Button name="EventButton" mixin="EventButtonMixin" intrinsic="true">): a
-- template of that name with its mixin and the methods its scripts call, which the harness applies to a frame of that type before the
-- frame's own template (Blizzard_SharedXML/Shared/Frame/EventButton.xml, EventFrame.xml, ...). Returns { [name] = template }.
local intrinsicCache = package.loaded["checkthat.uiSourceIntrinsics"] or {}
package.loaded["checkthat.uiSourceIntrinsics"] = intrinsicCache
function M.intrinsics(folder, client)
    -- One XML scan for each folder and client. A caller reads the templates and never changes them.
    local key = folder .. "\0" .. client
    if intrinsicCache[key] then return intrinsicCache[key] end
    local bc = getBinCache()
    local uiStamp = bc and bc.stamps["uiSourceRoot:" .. client] == folder and bc.stamps["uiSource:" .. client]
    local cacheKey = uiStamp and ("uisrc_intr_" .. client .. "_" .. uiStamp:sub(1, 12))
    if cacheKey then
        local cached = bc.get(cacheKey, uiStamp)
        if type(cached) == "table" then intrinsicCache[key] = cached; return cached end
    end
    local X = M.loadfile(M.here .. "/fake_xml.lua")()
    local gameTypes = M.GAME_TYPES[client] or M.GAME_TYPES.forever
    local out, seen = {}, {}
    local function readXml(path)
        if seen[path] then return end
        seen[path] = true
        local text = readFile(path)
        if not text then return end
        local tree = X.parse(text)
        if not tree then return end
        local dir = path:match("^(.*)/[^/]*$") or "."
        for _, item in ipairs(X.items(tree, false, false, true)) do
            if item.kind == "include" and item.file then readXml(dir .. "/" .. item.file:gsub("\\", "/"))
            elseif item.kind == "widget" and item.def.intrinsic and item.def.name and out[item.def.name] == nil then
                local d = item.def
                local scripts = {}
                for _, s in ipairs(d.scripts or {}) do
                    if s.method or s.func then scripts[#scripts + 1] = { handler = s.handler, method = s.method, func = s.func, inherit = s.inherit, intrinsicOrder = s.intrinsicOrder } end
                end
                out[d.name] = { name = d.name, type = d.type, mixin = d.mixin, keyValues = #d.keyValues > 0 and d.keyValues or nil,
                    scripts = scripts, intrinsic = true, inherits = d.inherits,
                    -- fix/final-regress: the frames the intrinsic makes with itself (ScrollingMessageFrame's FontStringContainer, which its
                    -- AcquireFontString reads; Blizzard_SharedXML/ScrollingMessageFrame.xml)
                    children = #d.children > 0 and d.children or nil }
            end
        end
    end
    for _, addon in ipairs(M.ADDONS) do
        local toc = readFile(folder .. "/" .. addon .. "/" .. addon .. ".toc")
        if toc then for _, rel in ipairs(M.tocFiles(toc, gameTypes, "xml")) do readXml(folder .. "/" .. addon .. "/" .. rel) end end
    end
    intrinsicCache[key] = out
    if cacheKey then bc.put(cacheKey, uiStamp, out) end
    return out
end

-- A client's source folder holds one TOC per addon, or (the Era interface files) one per flavor: Blizzard_SharedXML_Vanilla.toc is the
-- one Classic Era reads (wow-ui-source, classic_era branch), and a family addon (Blizzard_ItemButton) has _Classic.toc. The plain TOC wins where both exist.
-- Those addons load in a late pass (M.load with late set): after the hand ports and before the typed defaults, filling only the names that are
-- still census stubs, so a hand port keeps its answer where the real file needs the XML of a panel the fake client does not build.
M.TOC_SUFFIX = { era = { "_Vanilla", "_Classic" }, forever = { "_Mainline", "_Camelot" } }
-- Panel and widget addons the late pass reads for the census names that only they define (MenuTemplates, SetItemButtonTexture, MoneyFrame_SetType,
-- FCF_OpenNewWindow, AnimateTexCoords, UiMapPoint, HelpPlate). Only their Lua runs, no XML builds a frame, so a function of theirs that needs a
-- frame the fake client lacks answers nothing, as the census stub did (see the pcall in M.load).
M.LATE_ADDONS = { "Blizzard_Menu", "Blizzard_ItemButton", "Blizzard_MoneyFrame", "Blizzard_ChatFrameBase", "Blizzard_UIParent", "Blizzard_CombatLog",
    "Blizzard_CombatLogBase", "Blizzard_CombatLogProcessor",
    "Blizzard_UIParentPanelManager", "Blizzard_HelpPlate", "Blizzard_HelpFrame", "Blizzard_ObjectAPI", "Blizzard_ActionBar",
    "Blizzard_PrivateAurasUI", "Blizzard_AuraContainer",
    "Blizzard_PersonalResourceDisplay", "Blizzard_EditMode", "Blizzard_UIPanels_Game", "Blizzard_FrameXML", "Blizzard_UnitFrame",
    "Blizzard_RaidWarning", "Blizzard_DeprecatedChatInfo", "Blizzard_CharacterFrame", "Blizzard_UnitPopupShared", "Blizzard_UnitPopup",
    "Blizzard_MapCanvas", "Blizzard_POIButton", "Blizzard_SharedMapDataProviders", "Blizzard_ChatFrame",
    "Blizzard_ManagedFrameSystem", "Blizzard_Minimap", "Blizzard_UIWidgets", "Blizzard_PagedContent", "Blizzard_ObjectiveTracker",
    "Blizzard_SpellSearch", "Blizzard_SharedTalentUI", "Blizzard_VisualAlerts",
    "Blizzard_UIPanelTemplates", "Blizzard_ColorPickerFrame", "Blizzard_Narration",
    "Blizzard_Notification", "Blizzard_SharedWidgetFrames", "Blizzard_MirrorTimer", "Blizzard_StableUI",
    "Blizzard_DelvesCompanionConfiguration", "Blizzard_CovenantToasts", "Blizzard_GamepadSoftCursor",
    "Blizzard_CatalogShopSharedUtil", "Blizzard_CatalogShopSharedTemplates", "Blizzard_MajorFactions",
    "Blizzard_PetBattleUI", "Blizzard_TransmogShared", "Blizzard_QuestTimer", "Blizzard_UIFrameManager", "Blizzard_TutorialManager", "Blizzard_Tutorials",
    "Blizzard_SplashFrame", "Blizzard_PerformanceBar", "Blizzard_FramerateFrame", "Blizzard_UIModes",
    "Blizzard_MawBuffs", "Blizzard_TieredEntranceTraits", "Blizzard_ArchaeologyUI",
    "Blizzard_TradeSkillUI", "Blizzard_PVPMatch", "Blizzard_PlayerChoice", "Blizzard_ActionBarController",
    "Blizzard_SettingsDefinitions_Frame", "Blizzard_CombatAudioAlerts", "Blizzard_Deprecated_ArenaUI", "Blizzard_GarrisonBase",
    "Blizzard_Settings_Shared", "Blizzard_CooldownViewer", "Blizzard_AddOnList", "Blizzard_AddOnPerformance", "Blizzard_SocialToast", "Blizzard_BNet", "Blizzard_Channels",
    "Blizzard_GuildControlUI", "Blizzard_GuildRename", "Blizzard_Communities", "Blizzard_AddFriend", "Blizzard_SocialUIShared", "Blizzard_FriendsFrame",
    "Blizzard_QuickJoin", "Blizzard_RecentAllies", "Blizzard_RecruitAFriend", "Blizzard_SocialUI",
    "Blizzard_RaidFrame", "Blizzard_CompactRaidFrames", "Blizzard_TimeManager",
    "Blizzard_TokenUI", "Blizzard_BuffFrame", "Blizzard_StatusTrackingBar", "Blizzard_SwingTimer", "Blizzard_MailFrame",
    "Blizzard_GameTooltip", "Blizzard_AutoComplete", "Blizzard_GroupFinder", "Blizzard_GroupFinder_VanillaStyle",
    "Blizzard_QueueStatusFrame", "Blizzard_WorldMap", "Blizzard_NamePlates", "Blizzard_GamepadSmartNavigation",
    "Blizzard_MicroMenu", "Blizzard_Flyout", "Blizzard_Gamepad", "Blizzard_GamepadActionBars", "Blizzard_GamepadTargeting",
    "Blizzard_MainMenuBarBagButtons", "Blizzard_OverrideActionBar", "Blizzard_GameMenu",
    "Blizzard_AccessibilityTemplates", "Blizzard_SettingsDefinitions_Shared",
    "Blizzard_UIErrorsFrame", "Blizzard_DamageMeter", "Blizzard_StaticPopup_Game", "Blizzard_Game",
    "Blizzard_ClassMenu", "Blizzard_SimpleCheckout", "Blizzard_ClientSceneVisManager", "Blizzard_LegacyChallengeTracker",
    "Blizzard_CatalogShop", "Blizzard_CatalogShopTopUpFlow", "Blizzard_CatalogShopRefundFlow",
    "Blizzard_GameMenuEsc", "Blizzard_ButtonPulse", "Blizzard_StoreUI", "Blizzard_WowTokenUI", "Blizzard_RestrictedAddOnEnvironment" }
M.LATE_SKIP = {
    -- These files register input mode or group targeting on startup.
    ["Blizzard_Gamepad/Core.lua"] = true,
    ["Blizzard_Gamepad/UI/CinematicMovie.lua"] = true,
    ["Blizzard_GamepadTargeting/GroupTargeting.lua"] = true,
    ["Blizzard_GamepadTargeting/TargetLogic.lua"] = true,
    -- Keep the text size registry shared with fake_textsize.lua.
    ["Blizzard_AccessibilityTemplates/TextSizeManager.lua"] = true,
    ["Blizzard_AccessibilityTemplates/TextSizeManagerGame.lua"] = true,
    ["Blizzard_AccessibilityTemplates/TextSizeManagerGlue.lua"] = true,
    -- Share the bag registrations owned by fake_bagmanager.lua with source layouts.
    ["Blizzard_MainMenuBarBagButtons/Shared/MainMenuBarBagManager.lua"] = true,
    -- The cooldown viewer's engine-only aura proxy requires secret unwrapping.
    ["Blizzard_CooldownViewer/CooldownViewerSecure.lua"] = true,
}
-- These TOCs provide legacy globals after the native namespaces exist.
M.LATE_ADDONS[#M.LATE_ADDONS+1] = "Blizzard_Deprecated"
local clickAliases = "Mainline/Deprecated_12_0_7.lua"
local spellTargetFallback = "Mainline/Deprecated_12_0_1.lua"
local compatibility = { Blizzard_Deprecated = "Shared/Deprecated_12_1_0.lua" }
M.LATE_ADDONS[#M.LATE_ADDONS+1] = "Blizzard_DeprecatedSpecialization"
compatibility.Blizzard_DeprecatedSpecialization = "Deprecated_Specialization_Vanilla.lua"
for _, suffix in ipairs({"ItemScript","PvpScript","CombatLog","SpellScript","UnitScript","ActionBar","SoundScript"}) do
    local addon = "Blizzard_Deprecated"..suffix
    M.LATE_ADDONS[#M.LATE_ADDONS+1] = addon
    compatibility[addon] = "Deprecated_"..suffix..".lua"
end
M.LATE_SET = {}
for _, name in ipairs(M.LATE_ADDONS) do M.LATE_SET[name] = true end
-- Reviewed load-on-demand addons expose entry points before their panels load.
local bootstrap = {
    "Blizzard_AuctionHouseUI", "Blizzard_TrainerUI", "Blizzard_GenericTraitUI",
    "Blizzard_InspectUI", "Blizzard_BarbershopUI", "Blizzard_ClickBindingUI",
    "Blizzard_GMChatUI", "Blizzard_BehavioralMessaging", "Blizzard_WowSurveyUI",
    "Blizzard_MacroUI", "Blizzard_RaidUI", "Blizzard_CombatText", "Blizzard_EventTrace",
    "Blizzard_BattlefieldMap", "Blizzard_HybridMinimap", "Blizzard_MovePad", "Blizzard_Commentator", "Blizzard_BoostTutorial",
    "Blizzard_WeeklyRewards", "Blizzard_Collections", "Blizzard_SubscriptionInterstitialUI", "Blizzard_Kiosk",
    "Blizzard_AchievementUI", "Blizzard_Professions", "Blizzard_ProfessionsCustomerOrders", "Blizzard_NewPlayerExperience",
    "Blizzard_CooldownBroadcaster", "Blizzard_Transmog", "Blizzard_ChromieTimeUI",
    "Blizzard_ItemInteractionUI", "Blizzard_ItemUpgradeUI", "Blizzard_BlackMarketUI", "Blizzard_IslandsQueueUI", "Blizzard_PartyPoseUI",
    "Blizzard_AdventureMap", "Blizzard_AlliedRacesUI", "Blizzard_LegacySystem",
    "Blizzard_ArtifactUI", "Blizzard_AnimaDiversionUI", "Blizzard_CovenantPreviewUI", "Blizzard_OrderHallUI",
    "Blizzard_RuneforgeUI", "Blizzard_AzeriteUI", "Blizzard_AzeriteEssenceUI",
    "Blizzard_AzeriteRespecUI", "Blizzard_Contribution", "Blizzard_ObliterumUI", "Blizzard_ScrappingMachineUI",
    "Blizzard_CovenantRenown", "Blizzard_CovenantSanctum", "Blizzard_Soulbinds",
    "Blizzard_CovenantCallings", "Blizzard_LandingSoulbinds", "Blizzard_ArdenwealdGardening",
}
for _, name in ipairs(bootstrap) do M.LATE_SET[name] = "bootstrap" end
M.LATE_SET.Blizzard_StatusTrayManager = true
function M.readToc(folder, addon, client, late)
    -- A TOC name whose case differs from its folder's. The game ignores case; a Linux file system does not.
    local name = addon == "Blizzard_BarbershopUI" and "Blizzard_BarberShopUI" or addon
    local base = folder .. "/" .. addon .. "/" .. name
    if not late then return readFile(base .. ".toc") end
    local plain = readFile(base .. ".toc")
    if plain then return M.LATE_SET[addon] and plain or nil end
    for _, suffix in ipairs(M.TOC_SUFFIX[client] or {}) do
        local toc = readFile(base .. suffix .. ".toc")
        if toc then return toc end
    end
    return nil
end

-- The Lua files a TOC loads, in order. A TOC lists XML files too, and the XML loads Lua with <Script file> (Blizzard_SharedXML's
-- VectorLib.xml loads Vector3D.lua): those files join the order where the XML stands, as the game reads them.
-- The folders a TOC line names with [Family] (the client's UI family) and [Game] (its game flavor): the game picks the folder, here the first that
-- holds the file (wow-ui-source: Classic/ and Vanilla/ for Classic Era, Mainline/ for Forever).
M.FOLDERS = { era = { Family = { "Classic" }, Game = { "Vanilla" } }, forever = { Family = { "Mainline" }, Game = { "Camelot", "Mainline", "Standard" } } }
function M.luaFiles(folder, addon, toc, gameTypes, client, late)
    local out, seen, xmls = {}, {}, {}
    local X
    local function add(id)
        if not seen[id] then seen[id] = true; out[#out + 1] = id end
    end
    local function walk(rel) -- rel: a path under the addon folder, with / separators
        -- Both pinned Battle.net TOCs spell the file differently than the tracked path.
        if addon == "Blizzard_BNet" and rel == "BNetShared.lua" then rel = "BnetShared.lua" end
        -- ModelFrameMixin captures UnitSex at file scope. Wait for the
        -- character provider, as Classic's flavored TOC already does.
        if not late and addon == "Blizzard_SharedXML" and rel == "Mainline/ModelFrameMixin.lua" then return end
        local lower = rel:lower()
        if lower:match("%.lua$") then add(rel)
        elseif lower:match("%.xml$") and not seen["xml:" .. rel] then
            seen["xml:" .. rel] = true
            xmls[#xmls + 1] = rel
            local text = readFile(folder .. "/" .. addon .. "/" .. rel)
            X = X or (M.loadfile or loadfile)(M.here .. "/fake_xml.lua")()
            local tree = text and X.parse(text)
            local sub = rel:match("^(.*/)[^/]*$") or ""
            for _, item in ipairs(tree and X.items(tree, true, false, true) or {}) do
                if item.file and (item.kind == "script" or item.kind == "include") then walk(sub .. item.file:gsub("\\", "/")) end
            end
        end
    end
    local folders = M.FOLDERS[client] or M.FOLDERS.forever
    local function resolve(path)
        local kind = path:match("%[(%a+)%]")
        local list = kind and folders[kind]
        if not list or select(2, path:gsub("%[", "")) > 1 then return nil end
        for _, name in ipairs(list) do
            local try = (path:gsub("%[%a+%]", name):gsub("\\", "/"))
            if readFile(folder .. "/" .. addon .. "/" .. try) then return try end
        end
    end
    -- A utility extension must see the shared table its sibling created. Panel scripts still
    -- run late, after the frame and event guards are in place.
    local function utility(path)
        if addon == "Blizzard_FrameXMLUtil" and path:gsub("\\", "/") == "[Family]/AuraUtil.lua" then return resolve(path) end
    end
    for _, rel in ipairs(M.tocFiles(toc, gameTypes, "any", late and resolve or utility, M.LATE_SET[addon] == "bootstrap")) do walk(rel) end
    return out, xmls
end

-- The virtual templates of Blizzard's XML that the census only names (CustomAuraContainerTemplate, an AuraContainer): { name, type, inherits, mixin, keyValues,
-- virtual }, read from the XML the utility and panel addons' TOCs load. Only names in wanted (a set) are read; one scan for each folder, client and set.
local templateCache = package.loaded["checkthat.uiSourceTemplates"]
if type(templateCache) ~= "table" then
    templateCache = {}
    package.loaded["checkthat.uiSourceTemplates"] = templateCache
end
function M.sourceTemplates(folder, client, wanted)
    local names = {}
    for n in pairs(wanted or {}) do names[#names + 1] = tostring(n) end
    table.sort(names)
    local key = folder .. "|" .. client .. "|" .. table.concat(names, ",")
    if templateCache[key] then return templateCache[key] end
    local bc = getBinCache()
    local uiStamp = bc and bc.stamps["uiSourceRoot:" .. client] == folder and bc.stamps["uiSource:" .. client]
    local fullStamp = uiStamp and (uiStamp .. "|" .. bc.hashBytes(key))
    local cacheKey = fullStamp and ("uisrc_tmpl_" .. client .. "_" .. bc.hashBytes(fullStamp):sub(1, 12))
    if cacheKey then
        local cached = bc.get(cacheKey, fullStamp)
        if type(cached) == "table" then templateCache[key] = cached; return cached end
    end
    local found = {}
    templateCache[key] = found
    local gameTypes = M.GAME_TYPES[client] or M.GAME_TYPES.forever
    local X = (M.loadfile or loadfile)(M.here .. "/fake_xml.lua")()
    local addons = {}
    for _, a in ipairs(M.ADDONS) do addons[#addons + 1] = a end
    for _, a in ipairs(M.LATE_ADDONS) do
        if a ~= "Blizzard_StaticPopup_Game" and a ~= "Blizzard_SettingsDefinitions_Frame" and a ~= "Blizzard_Game"
            and a ~= "Blizzard_PrivateAurasUI" then addons[#addons + 1] = a end
    end
    local function scan(children)
        for _, el in ipairs(children or {}) do
            local a = el.attrs or {}
            if a.virtual == "true" and wanted[a.name] and not found[a.name] then
                local kvs = {}
                for _, group in ipairs(el.children or {}) do
                    if group.tag == "KeyValues" then
                        for _, kv in ipairs(group.children or {}) do
                            if kv.tag == "KeyValue" then kvs[#kvs + 1] = { kv.attrs.key, kv.attrs.value, kv.attrs.type, kv.attrs.keyType } end
                        end
                    end
                end
                found[a.name] = { name = a.name, type = el.tag, inherits = a.inherits, mixin = {}, secureMixin = {}, keyValues = kvs, scripts = {}, children = {}, virtual = true,
                    mixinNames = a.mixin }
            end
            scan(el.children)
        end
    end
    for _, addon in ipairs(addons) do
        local toc = M.readToc(folder, addon, client, true) or M.readToc(folder, addon, client, false)
        if toc then
            local _, xmls = M.luaFiles(folder, addon, toc, gameTypes, client, true)
            for _, rel in ipairs(xmls) do
                local text = readFile(folder .. "/" .. addon .. "/" .. rel)
                local tree = text and text:find("virtual", 1, true) and X.parse(text, true)
                if tree then scan(tree) end
            end
        end
    end
    if cacheKey then bc.put(cacheKey, fullStamp, found) end
    return found
end

-- These definitions need the same middleclass root as addon-created subclasses.
local tutorialFiles = {
    ["Blizzard_Tutorials_Dracthyr.lua"] = true, ["Blizzard_Tutorials_Dragonriding.lua"] = true,
    ["Blizzard_Tutorials_RPE.lua"] = true, ["Blizzard_Tutorials_Frame_Tutorials.lua"] = true,
    ["Blizzard_Tutorials_Classes.lua"] = true, ["Blizzard_Tutorials_Professions.lua"] = true,
    ["Blizzard_Tutorials_PerksProgram.lua"] = true,
}

-- ChatFrameUtil.ImportAllListsToHash moves public handlers into the table's
-- __index proxy. Only import reviewed keys from their successful source file.
local publicCommands = {
    ["Blizzard_ChatFrameBase/Shared/SlashCommands.lua"] = [[
        COMMENTATOR_ASSIGNPLAYER COMMENTATOR_NAMETEAM COMMENTATOR_OVERRIDE RESET_COMMENTATOR_SETTINGS
        DISABLE_ADDONS ENABLE_ADDONS RELOAD RAID_INFO VOICECHAT MAKGORA TRANSMOG_OUTFIT DUMP SCRIPT TABLEINSPECT
        DISMISSBATTLEPET RANDOMFAVORITEPET RANDOMPET SUMMON_BATTLE_PET WARGAME]],
    ["Blizzard_ChatFrameBase/Classic/SlashCommandsOverrides.lua"] = "FRAMESTACK LOOT_MASTER PERFREPORT SPECTATOR_WARGAME",
    ["Blizzard_ChatFrameBase/Mainline/SlashCommandsOverrides.lua"] = [[
        CALENDAR COMMUNITY FRAMESTACK GUILDFINDER RAF SET_TITLE TRANSMOG_CUSTOM_SET
        SPECTATOR_WARGAME SOLOSHUFFLE_WARGAME SPECTATOR_SOLOSHUFFLE_WARGAME
        SOLORBG_WARGAME SPECTATOR_SOLORBG_WARGAME]],
    ["Blizzard_ChatFrame/Shared/ClassTalentHelper.lua"] = [[
        TALENT_LOADOUT_BY_INDEX TALENT_LOADOUT_BY_NAME TALENT_SPEC_BY_INDEX TALENT_SPEC_BY_NAME]],
    ["Blizzard_SharedMapDataProviders/WaypointLocationDataProvider.lua"] = "MAPPIN",
    ["Blizzard_CooldownViewer/SlashCommandRegistration.lua"] = "COOLDOWNMANAGER",
}

-- The captured post-login slots are positional. Read the dependency first,
-- then follow the selected TOC and its XML scripts, never directory order.
local function settingsIndex(folder, client)
    local defs = {files={}, text={}}
    local order = client == "era" and {
        "Graphics Audio Languages Network",
        "Controls Interface Combat ActionBars Social Keybindings Accessibility Colorblind AudioAssist Subtitles Nameplates",
    } or {
        "Graphics Preset Audio Languages Network Gamepad Mainline/Text AudioAssist Subtitles",
        "Controls Interface Combat ActionBars Social PingSystem Keybindings Accessibility Colorblind AdvancedOptions Nameplates",
    }
    for i, addon in ipairs({"Blizzard_SettingsDefinitions_Shared","Blizzard_SettingsDefinitions_Frame"}) do
        local toc = M.readToc(folder,addon,client,false) or M.readToc(folder,addon,client,true)
        if not toc then return end
        local expected = order[i]:gmatch("%S+")
        for _, rel in ipairs(M.luaFiles(folder,addon,toc,M.GAME_TYPES[client],client,true)) do
            -- Both family XML files name the Lua file at the addon root.
            rel = rel:gsub("^%w+/Colorblind%.lua$", "Colorblind.lua")
            local id = addon .. "/" .. rel
            local path = folder .. "/" .. id
            local text = readFile(path)
            if rel ~= "Mac.lua" and text and text:find("SettingsRegistrar:AddRegistrant(",1,true) then
                if rel:match("^(.+)%.lua$") ~= expected() then return end
                defs.files[#defs.files+1] = id
                defs.text[id] = {path=path,text=text}
            end
        end
        if expected() then return end
    end
    return defs
end

-- Match explicit instructions inside a named method. The cached index keeps
-- locations after compilation drops the text. Inherited functions retain them.
local emptyGlobals = {
    ["Blizzard_ActionBar/Shared/MultiCastActionBarFrame.lua"] = {
        MultiCastFlyoutFrame_OnEnter = true, MultiCastFlyoutFrame_OnLeave = true, MultiCastFlyoutFrame_OnUpdate = true,
    },
    ["Blizzard_FrameXML/PVPHonorSystem.lua"] = {HonorExhaustionToolTipText = true},
    ["Blizzard_FrameXML/Mainline/TalentFrameBase.lua"] = {TalentFrame_Load = true},
    ["Blizzard_FrameXML/Vanilla/WorldStateFrame.lua"] = {WorldStateScoreFrame_OnHide = true},
    ["Blizzard_TradeSkillUI/Vanilla/Blizzard_TradeSkillUI.lua"] = {TradeSkillFrame_OnMouseWheel = true},
    ["Blizzard_UIPanels_Game/Vanilla/ContainerFrame.lua"] = {ContainerFrame_UpdateSearchBox = true},
    ["Blizzard_SharedXMLBase/EnvironmentUtil.lua"] = {nop = true},
    ["Blizzard_UIParent/Shared/UIParent.lua"] = {nop = true},
    ["Blizzard_ActionBar/Shared/MultiActionBars.lua"] = {Multibar_EmptyFunc = true},
    ["Blizzard_ChatFrameBase/Classic/FloatingChatFrame.lua"] = {FloatingChatFrame_UpdateScroll = true},
    ["Blizzard_FrameXML/BossBannerToast.lua"] = {BossBanner_AnimKillHold = true},
    ["Blizzard_SharedXML/SharedTooltipTemplates.lua"] = {GameTooltip_AddNewbieTip = true},
    ["Blizzard_UIPanels_Game/Classic/FriendsFrame.lua"] = {AddFriendEntryFrame_Expand = true},
    ["Blizzard_UIPanels_Game/Classic/LootFrame.lua"] = {LootFrame_AdjustTextLocation = true, LootFrame_InitAutoLootTable = true},
    ["Blizzard_UIPanels_Game/Vanilla/MerchantFrame.lua"] = {MerchantFrameItem_UpdateQuality = true, MerchantFrame_UpdateCurrencies = true},
    ["Blizzard_UIPanels_Game/Vanilla/QuestInfo.lua"] = {QuestInfo_ShowGroupSize = true},
    ["Blizzard_UnitFrame/Camelot/Localization.lua"] = {LocalizePlayerFrame_zhCN = true, LocalizePlayerFrame_zhTW = true},
}
local sliderHoverHooks = {
    ["SliderControlFrameMixin.OnEnter"] = true,
    ["SliderControlFrameMixin.OnLeave"] = true,
}
local emptyTableMethods = {
    ["Blizzard_POIButton/POIButton.lua"] = { ["POIButtonMixin.UpdateFogOfWar"] = true },
    ["Blizzard_Tutorials/Blizzard_Tutorials_Classes.lua"] = {
        ["Class_ChangeSpec.CleanUpCallbacks"] = true,
        ["Class_ChangeSpec.OnInitialize"] = true,
        ["Class_TalentPoints.OnInitialize"] = true,
    },
    ["Blizzard_Tutorials/Blizzard_Tutorials_PerksProgram.lua"] = {
        ["Class_PerksProgramActivitiesTrackingWatcher.OnEncounterJournalTabOpened"] = true,
        ["Class_PerksProgramActivitiesTrackingWatcher.OnInitialize"] = true,
    },
    ["Blizzard_Tutorials/Blizzard_Tutorials_Professions.lua"] = {
        ["Class_EquipProfessionGear.OnInitialize"] = true,
        ["Class_FirstProfessionTutorial.OnInitialize"] = true,
        ["Class_FirstProfessionWatcher.OnBegin"] = true,
        ["Class_ProfessionInventoryWatcher.OnBegin"] = true,
        ["Class_ProfessionGearCheckingService.OnComplete"] = true,
        ["Class_ProfessionGearCheckingService.OnInitialize"] = true,
    },
    ["Blizzard_Tutorials/Blizzard_Tutorials_RPE.lua"] = {
        ["Class_Dragonriding_RPE_Watcher.StartWatching"] = true,
        ["Class_Interrupt_RPE_Watcher.StartWatching"] = true,
    },
    ["Blizzard_CatalogShopSharedTemplates/Blizzard_CatalogShop_SharedProductCards.lua"] = {
        ["CatalogShopDefaultProductCardMixin.Init"] = true,
        ["CatalogShopDefaultProductCardMixin.OnClick"] = true,
        ["EmbeddedPurchaseButtonMixin.OnLoad"] = true,
        ["InvisibleMouseOverFrameMixin.OnEnter"] = true,
        ["InvisibleMouseOverFrameMixin.OnLeave"] = true,
    },
    ["Blizzard_Communities/ClubFinderApplicantList.lua"] = { ["ClubFinderApplicantListMixin.OnHide"] = true },
    ["Blizzard_FramerateFrame/Mainline/FramerateFrame.lua"] = { ["FramerateFrameMixin.UpdatePosition"] = true },
    ["Blizzard_GamepadActionBars/ActionBarButton.lua"] = { ["GamepadActionBarButtonFlyoutMixin.UpdateBorderShadow"] = true },
    ["Blizzard_GamepadActionBars/TargetActionBars/StaticOverrideActionBar.lua"] = {
        ["StaticOverrideActionBarMixin.ResetDpadBottom"] = true,
        ["StaticOverrideActionBarMixin.ResetDpadLeft"] = true,
        ["StaticOverrideActionBarMixin.ResetDpadRight"] = true,
        ["StaticOverrideActionBarMixin.ResetDpadTop"] = true,
        ["StaticOverrideActionBarMixin.ResetFaceBottom"] = true,
        ["StaticOverrideActionBarMixin.ResetFaceLeft"] = true,
        ["StaticOverrideActionBarMixin.ResetFaceRight"] = true,
        ["StaticOverrideActionBarMixin.ResetFaceTop"] = true,
    },
    ["Blizzard_NamePlates/Mainline/Blizzard_ClassNameplateBar.lua"] = {
        ["ClassNameplateBar.OnOptionsUpdated"] = true,
        ["ClassNameplateBar.UpdateMaxPower"] = true,
        ["ClassNameplateBar.UpdatePower"] = true,
    },
    ["Blizzard_PVPMatch/Camelot/PVPMatchResults.lua"] = {
        ["PVPMatchResultsMixin.AddItemReward"] = true,
        ["PVPMatchResultsMixin.DisplayRewards"] = true,
        ["PVPMatchResultsMixin.InitConquestFrame"] = true,
        ["PVPMatchResultsMixin.InitHonorFrame"] = true,
        ["PVPMatchResultsMixin.InitRatingFrame"] = true,
    },
    ["Blizzard_PlayerChoice/Blizzard_PlayerChoiceCovenantChoiceOptionTemplate.lua"] = {
        ["PlayerChoiceCovenantChoiceOptionTemplateMixin.Reset"] = true,
    },
    ["Blizzard_PlayerChoice/Blizzard_PlayerChoiceNormalOptionTemplate.lua"] = {
        ["PlayerChoiceNormalOptionGridTemplateMixin.Reset"] = true,
    },
    ["Blizzard_PlayerChoice/Blizzard_PlayerChoiceOptionBase.lua"] = {
        ["PlayerChoiceBaseOptionTemplateMixin.GetOptionFontInfo"] = true,
        ["PlayerChoiceBaseOptionTemplateMixin.OnShow"] = true,
        ["PlayerChoiceBaseOptionTemplateMixin.SetupHeader"] = true,
        ["PlayerChoiceBaseOptionTemplateMixin.SetupRewards"] = true,
        ["PlayerChoiceBaseOptionTemplateMixin.SetupSubHeader"] = true,
        ["PlayerChoiceBaseOptionTemplateMixin.SetupTextFonts"] = true,
    },
    ["Blizzard_RecruitAFriend/RecruitAFriendSocialView.lua"] = { ["RecruitListButtonSocialMixin.MakeDivider"] = true },
    ["Blizzard_SettingsDefinitions_Frame/Camelot/ControlsOverrides.lua"] = { ["ControlsOverrides.SetupAutoDismountSetting"] = true },
    ["Blizzard_SettingsDefinitions_Frame/Camelot/NameplatesOverrides.lua"] = { ["NameplatesOverrides.AdjustNameplateSettings"] = true },
    ["Blizzard_SettingsDefinitions_Frame/Classic/CombatOverrides.lua"] = { ["CombatOverrides.CreateOccludedSilhouettePlayerSetting"] = true },
    ["Blizzard_SettingsDefinitions_Frame/Classic/SocialOverrides.lua"] = {
        ["SocialOverrides.AdjustSocialSettings"] = true,
        ["SocialOverrides.CreateBlockNeighborhoodInvitesSetting"] = true,
        ["SocialOverrides.CreateCensorMessagesSetting"] = true,
    },
    ["Blizzard_SettingsDefinitions_Frame/Mainline/SocialOverrides.lua"] = {
        ["SocialOverrides.AdjustSocialSettings"] = true,
    },
    ["Blizzard_SettingsDefinitions_Frame/Mainline/CombatOverrides.lua"] = { ["CombatOverrides.AdjustCombatSettings"] = true },
    ["Blizzard_SettingsDefinitions_Frame/Mainline/NameplatesOverrides.lua"] = { ["NameplatesOverrides.AdjustNameplateSettings"] = true },
    ["Blizzard_SettingsDefinitions_Frame/Camelot/SocialOverrides.lua"] = {
        ["SocialOverrides.CreateBlockNeighborhoodInvitesSetting"] = true,
    },
    ["Blizzard_Settings_Shared/Blizzard_SettingControls.lua"] = { ["SettingsColorSwatchControlMixin.SetButtonState"] = true },
    ["Blizzard_Settings_Shared/Mainline/GraphicsOverrides.lua"] = { ["GraphicsOverrides.AdjustAdvancedQualityControls"] = true },
    ["Blizzard_SharedMapDataProviders/AreaPOIEventDataProvider.lua"] = {
        ["AreaPOIEventDataProviderMixin.GetBountyInfo"] = true,
        ["AreaPOIEventPinMixin.SetTexture"] = true,
    },
    ["Blizzard_SharedMapDataProviders/NeighborhoodMapDataProvider.lua"] = { ["NeighborhoodMapBasePinMixin.Refresh"] = true },
    ["Blizzard_SharedMapDataProviders/VignetteDataProvider.lua"] = {
        ["FyrakkFlightVignettePinMixin.ApplyTextures"] = true,
        ["FyrakkFlightVignettePinMixin.UpdateFogOfWar"] = true,
    },
    ["Blizzard_SharedXML/Mainline/ModelControlButtonMixin.lua"] = { ["ModelPanningFrameMixin.OnLoad"] = true },
    ["Blizzard_SharedXML/Classic/SharedUIPanelTemplates.lua"] = sliderHoverHooks,
    ["Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua"] = sliderHoverHooks,
    ["Blizzard_SharedXML/Shared/FrameTemplate/RingedFrameTemplate.lua"] = {
        ["RingedFrameWithTooltipMixin.AddExtraStuffToTooltip"] = true,
    },
    ["Blizzard_StatusTrackingBar/Mainline/HonorBar.lua"] = { ["HonorBarMixin.OnShow"] = true, ["HonorBarMixin.UpdateTick"] = true },
    ["Blizzard_UIPanels_Game/Camelot/PVPRankFrame.lua"] = {
        ["RewardBadgeMixin.OnEnter"] = true,
        ["RewardBadgeMixin.OnLeave"] = true,
        ["RewardBadgeMixin.Update"] = true,
    },
    ["Blizzard_UIPanels_Game/Camelot/QuestFrameTemplates.lua"] = {
        ["QuestAccountCompletedNoticeMixin.OnEnter"] = true,
        ["QuestAccountCompletedNoticeMixin.OnLeave"] = true,
        ["QuestAccountCompletedNoticeMixin.Refresh"] = true,
    },
    ["Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua"] = { ["ContainerFrameCombinedBagsMixin.UpdateFilterIcon"] = true },
    ["Blizzard_UIPanels_Game/Mainline/LootFrame.lua"] = { ["LootFrameBaseElementMixin.Init"] = true },
    ["Blizzard_UIPanels_Game/Mainline/RoleSelectionTemplate.lua"] = {
        ["RoleSelectionMixin.OnAccept"] = true,
        ["RoleSelectionMixin.OnCancel"] = true,
    },
    ["Blizzard_UnitPopupShared/UnitPopupSharedButtonMixins.lua"] = {
        ["UnitPopupAchievementButtonMixin.GetInteractDistance"] = true,
        ["UnitPopupAchievementButtonMixin.GetText"] = true,
        ["UnitPopupAchievementButtonMixin.OnClick"] = true,
        ["UnitPopupRafGrantLevelButtonMixin.GetText"] = true,
        ["UnitPopupRafGrantLevelButtonMixin.IsEnabled"] = true,
        ["UnitPopupRafGrantLevelButtonMixin.OnClick"] = true,
    },
}
-- Reviewed empty overrides. Require both the declaring method and its reason.
-- The installed function must still match the file, declaration line and empty body.
local emptyOverrides = {
    ["TalentArmorSetMixin.SetAndApplySize"] = "overrides talentdisplaymixin.",
    ["TalentRedButtonMixin.ApplyVisualState"] = "overrides talentdisplaymixin.",
    ["TalentRedButtonMixin.SetAndApplySize"] = "overrides talentdisplaymixin.",
    ["TalentButtonSelectExpandedButtonMixin.OnEnter"] = "overrides talentbuttonselectmixin.",
    ["UIWidgetTemplateFillUpFramesMixin.ApplyEffects"] = "intentionally empty, we apply the effect on the frames themselves when they are full",
    ["UIWidgetTemplateScenarioHeaderDelvesMixin.ApplyEffects"] = "intentionally empty, scenarioheaderdelves widgets apply effects to child spell frames (see updatespellframeeffects)",
    ["UIWidgetTemplateTextColumnRowMixin.UpdateMouseEnabled"] = "do nothing, we want to mouse to stay enabled",
    ["UIWidgetCenterScreenContainerMixin.Layout"] = "keep the size of the widget container the same because it's centered",
    ["WorldMapZoneTimerMixin.Refresh"] = "nothing to do here",
    ["WorldMapCoordsPanelMixin.Refresh"] = "intentionally blank",
    ["MinimapClusterMixin.CreateInstanceDifficultyFrame"] = "intentionally omits instancedifficulty.",
    ["AuraButtonMixin.SetupDebuffBorderTexture"] = "nothing by default",
    ["ContainerFrameCombinedBagsMixin.UpdateBackground"] = "nop, the background never changes",
    ["AudioOverrides.CreateEncounterWarningsSoundSettings"] = "no option in classic",
    ["AudioOverrides.CreateGameplaySoundEffectsSettings"] = "no option in classic",
    ["AudioOverrides.CreatePingSoundSettings"] = "no option in classic",
    ["ConsolidatedBuffsTooltipAurasMixin.UpdateAuraContainerAnchor"] = "we can use default anchors since this is always within the tooltip,",
    ["ControlsOverrides.SetupCombinedBagsSetting"] = {
        ["combined bags are not enabled in classic."] = true,
        ["we don't have this in controls anymore; it's in preset"] = true,
    },
    ["MainMenuMicroButtonMixin.UpdateNotificationIcon"] = "classic doesnt have this notification icon",
    ["MoneyInputFrameMixin.SetIsUserScaled"] = "classic does not support user scaled money frames, see wow12-16834",
    ["SmallMoneyFrameMixin.SetIsUserScaled"] = "classic does not support user scaled money frames, see wow12-16834",
    ["ColorPickerFrameMixin.OnLeftStick"] = "capture left stick input so that we are not moving player in tandem with softcursor",
    ["LFGVanillaTabButtonMixin.OnEnterTemp"] = "override tooltip creation",
    ["QueueStatusFrameMixin.SetOwner"] = "this function only exists so this frame can be treated more or less as a tooltip",
    ["SocialOverrides.SetupToastWindowSetting"] = "we have this setting in preset for forever",
    ["StaticOverrideActionBarMixin.PageChangeHandler"] = "these bars always override the top bar on all pages, so we don't need to do anything on page change",
    ["UnitPopupDeleteDiscordMessageButtonMixin.OnClick"] = "discord currently does not support deletion of messages through the socialsdk",
}
local function indexHooks(hooks, path, text, reviewed)
    if not (reviewed or text:find("[Ii]mplement in") or text:find("[Oo]verrid") or text:find("Derive%. Called")
            or text:find("Implement this", 1, true) or path:find("Blizzard_UIWidgets/",1,true)
            or path:match("/Blizzard_WorldMapTemplates%.lua$") or path:match("/MinimapInstanceDifficulty%.lua$")
            or path:match("/BuffFrame%.lua$") or path:match("/ContainerFrame%.lua$")
            or path:match("/ColorPickerFrame%.lua$")
            or text:find("Classic does not support user scaled money frames", 1, true)
            or text:find("Classic doesnt have this notification icon", 1, true)) then return end
    local source = "@" .. path
    local function mark(method, line)
        hooks[method] = hooks[method] or {}
        hooks[method][source] = hooks[method][source] or {}
        hooks[method][source][line] = true
    end
    local line, method, methodOwner, group, single = 0
    for body in text:gmatch("([^\n]*)\n?") do
        line = line + 1
        local note = body:match("^%s*%-%-%s*(.-)%s*$")
        note = note and note:lower() or ""
        local signature = body:gsub("%s+%-%-.*$", "")
        local owner, name = signature:match("^function%s+([%w_]+)[:%.]([%w_]+)%b()%s*$")
        if reviewed then
            local declaringOwner, declaringName = owner, name
            if not declaringOwner then
                declaringOwner, declaringName = signature:match("^function%s+([%w_%.]+)[:%.]([%w_]+)%b()%s+end%s*$")
            end
            if declaringOwner and reviewed[declaringOwner .. "." .. declaringName] then mark(declaringName, line) end
        end
        -- EventToastManager declares one contiguous group of empty methods.
        if group then
            if method and body:match("^end%s*$") then
                mark(method,line-1)
            elseif not method and owner and (group == true or group == owner) then
                group = owner
            elseif method or body:find("%S") then
                group = nil
            end
        end
        if note == "override these functions in inherited mixins." then group = true end
        if single and name then mark(name,line) end
        single = note == "override in custom system." or note == "to be overriden"
            or note == "override in inherited mixins" or note == "to be overriden in inherited class"
        if method then
            local expected = emptyOverrides[methodOwner.."."..method]
            if expected == note or (type(expected) == "table" and expected[note])
                or note == "implement in your derived mixin." or note == "implement in derived mixins"
                or note == "implement in a derived system frame mixin to process setting changes."
                or note == "implement in a base mixin specific to what kind of unit ui is displaying the bar"
                or note:match("^override in your mixin%f[%A]") or note:match("^optionally override in your mixin%f[%A]")
                or note:match("^override in your derived mixin%.") or note == "overridden in inherited mixins"
                or note == "override if needed" or note == "override this" or note == "override me!"
                or note == "nop, override as needed" or note == "override as necessary"
                or note == "override in the consumer to schedule or cancel dirty processing."
                or note == "override in derived mixin, nothing to do here"
                or note == "override to respond when the message layout has changed."
                or note == "derive. called after the context data is assigned and the frame is shown."
                or note == "overridden for various game flavors." or note == "overridden by certain flavors."
                or note == "overridden by inheriting frame, if needed"
                or (methodOwner == "CompactAuraTooltipMixin" and method == "UpdateTooltip" and note == "implement this")
                or note == "override for your mouse click" or note == "intentionally blank, can be overriden" then
                mark(method,line-1)
            end
        end
        method, methodOwner = name, owner
    end
end

function M.index(folder, client, late)
    local gameTypes = M.GAME_TYPES[client] or M.GAME_TYPES.forever
    local index = { files = {}, byName = {}, text = {}, tutorials = {}, hooks = {} }
    if late then
        local suffix = client == "era" and "_Classic" or ""
        local toc = folder .. "/Blizzard_MacroUI/Blizzard_MacroUI" .. suffix .. ".toc"
        if readFile(toc) then index.macroUIToc = toc end
    end
    if not late then
        index.trainerUI = readFile(folder .. "/Blizzard_TrainerUI/Blizzard_TrainerUI.toc") ~= nil
        -- Class identity depends on the factory's private registry. Load the
        -- active library before either client's fallback creates a root.
        local addon = client == "era" and "Blizzard_SharedXML" or "middleclass"
        local toc = M.readToc(folder, addon, client, client == "era")
        for _, rel in ipairs(M.tocFiles(toc or "", gameTypes, "lua")) do
            if rel == "middleclass.lua" then
                local id = addon .. "/" .. rel
                local path = folder .. "/" .. id
                local text = readFile(path)
                if text then
                    index.files[1], index.middleclass = id, id
                    index.text[id] = { text = text, path = path }
                    indexHooks(index.hooks, path, text, { ["Object.initialize"] = true, ["Object.static.subclassed"] = true })
                end
                break
            end
        end
        local flavor = client == "era" and "Vanilla" or "Camelot"
        local xml = readFile(folder .. "/Blizzard_FrameXML/Bindings_" .. flavor .. ".xml")
        if xml then
            local clicks = {}
            for tag in xml:gsub("<!%-%-.-%-%->", ""):gmatch("<ModifiedClick%s+([^>]+)>") do
                local action = tag:match([=[action%s*=%s*["']([%w_]+)["']]=])
                local key = tag:match([=[default%s*=%s*["']([%w_%-]+)["']]=])
                if action and key then
                    if not clicks[action] then clicks[#clicks+1] = action end
                    clicks[action] = key
                end
            end
            if #clicks > 0 then index.modifiedClicks = clicks end
        end
    end
    local addons = M.ADDONS
    if late then addons = {}; for _, a in ipairs(M.ADDONS) do addons[#addons + 1] = a end; for _, a in ipairs(M.LATE_ADDONS) do addons[#addons + 1] = a end end
    if late and client == "forever" then
        for _, addon in ipairs(bootstrap) do addons[#addons+1] = addon end
        addons[#addons+1] = "Blizzard_StatusTrayManager"
    end
    local colorPicker = "ColorPickerFrameMixin.SetupColorPickerAndShow"
    local panels = client == "era" and {
        Blizzard_FrameXML = { ["Classic/ColorPickerFrame.xml"] = colorPicker },
        Blizzard_UIPanels_Game = { ["Classic/MailFrame.xml"] = "MailFrame_OnLoad",
            ["Vanilla/MerchantFrame.xml"] = "MerchantFrame_OnLoad" },
    } or {
        Blizzard_ColorPickerFrame = { ["Mainline/ColorPickerFrame.xml"] = colorPicker },
        Blizzard_UIPanels_Game = { ["Mainline/MerchantFrame.xml"] = "MerchantFrame_OnLoad" },
        Blizzard_MailFrame = { ["MailFrame.xml"] = "MailMixin.OnLoad" },
    }
    for _, addon in ipairs(addons) do
        local toc = M.readToc(folder, addon, client, late)
        local skip = {}
        if late and not toc then
            -- An addon the first pass read from its plain TOC: the late pass adds the files of [Family] and [Game] folders it could not resolve.
            toc = M.readToc(folder, addon, client, false)
            if toc then for _, rel in ipairs(M.luaFiles(folder, addon, toc, gameTypes, client, false)) do skip[rel] = true end end
        end
        if toc then
            local files, xmls = M.luaFiles(folder, addon, toc, gameTypes, client, late)
            if late and client == "forever" and (addon == "Blizzard_UIFrameManager"
                    or addon == "Blizzard_Tutorials" or addon == "Blizzard_MicroMenu") then
                for _, rel in ipairs(xmls) do
                    if rel == "Blizzard_UIFrameManager.xml" or rel == "Blizzard_Tutorials_Managed.xml"
                            or rel == "Mainline/MainMenuBarMicroButtons.xml" then
                        local X = (M.loadfile or loadfile)(M.here .. "/fake_xml.lua")()
                        local tree = X.parse(readFile(folder .. "/" .. addon .. "/" .. rel) or "")
                        for _, item in ipairs(tree and X.items(tree, false, true, true) or {}) do
                            local def = item.def
                            -- The guild button already has its own community setup.
                            if def and def.mixin[1] and (def.name == "UIFrameManager" or def.name == "RPETutorialInterrupt_Frame"
                                    or def.name == "MainMenuBarMicroButton" or (def.inherits == "MainMenuBarMicroButton"
                                    and def.name ~= "GuildMicroButton" and def.name ~= "HelpMicroButton")) then
                                index.managed = index.managed or {}
                                index.managed[#index.managed+1] = def
                            end
                        end
                    end
                end
            end
            -- Keep stock roots on their selected TOC path. Existing census frames
            -- retain their identity. Only MerchantFrame needs creation from XML.
            if late and panels[addon] then
                for _, rel in ipairs(xmls) do
                    local method = panels[addon][rel]
                    if method then
                        local path = folder .. "/" .. addon .. "/" .. rel
                        local color = method == colorPicker
                        local X = (M.loadfile or loadfile)(M.here .. "/fake_xml.lua")(color and "runtime" or "visual")
                        local tree = X.parse(readFile(path) or "", true)
                        for _, item in ipairs(tree and X.items(tree, true, false, true) or {}) do
                            local def = item.def
                            if def and (not color or def.name == "ColorPickerFrame") then
                                def.managedFile, def.managedMethod = path, method
                                def.managedCreate = def.name == "MerchantFrame"
                                index.managed = index.managed or {}
                                index.managed[#index.managed+1] = def
                            end
                        end
                    end
                end
            end
            for _, rel in ipairs(files) do
              local filename = rel:match("[^/]+$")
              -- Definitions only. Skip settings registration, event routing and startup.
              local include = true
              if compatibility[addon] then
                  include = rel == compatibility[addon]
                      or (addon == "Blizzard_Deprecated" and (rel == clickAliases or rel == spellTargetFallback))
              elseif addon == "Blizzard_SimpleCheckout" then
                  include = rel == "Blizzard_SimpleCheckout_Inbound.lua"
              elseif addon == "Blizzard_CatalogShop" then
                  include = rel == "Blizzard_CatalogShop_Unsecure.lua" or rel == "Blizzard_CatalogShop_Gamepad.lua"
              elseif addon == "Blizzard_CatalogShopTopUpFlow" or addon == "Blizzard_CatalogShopRefundFlow" then
                  include = rel == addon.."_Inbound.lua" or rel == addon..".lua"
                      or rel == "Blizzard_CatalogShopTopUpFlow_Elements.lua" or rel == "Blizzard_CatalogShopRefundFlow_Outbound.lua"
              elseif addon == "Blizzard_StoreUI" then
                  include = rel == (client == "era" and "Classic/Blizzard_StoreUIInsecure.lua" or "Blizzard_Shared_StoreUIInsecure.lua")
                      or rel == (client == "era" and "Classic/Blizzard_StoreUIInbound.lua" or "Blizzard_Shared_StoreUIInbound.lua")
                      or rel == (client == "era" and "Vanilla/Blizzard_StoreUISecure.lua" or "Blizzard_Shared_StoreUISecure.lua")
                      or (client == "forever" and rel == "Blizzard_Shared_StoreUIToggle.lua")
              elseif addon == "Blizzard_BNet" then
                  include = filename:lower() == "bnetshared.lua"
              elseif addon == "Blizzard_RestrictedAddOnEnvironment" then
                  include = rel == "SecureHoverDriver.lua" or rel == "RestrictedInfrastructure.lua"
                      or rel == "RestrictedExecution.lua"
              elseif addon == "Blizzard_CombatLogBase" then
                  include = client == "forever"
              elseif addon == "Blizzard_CombatLogProcessor" then
                  include = client == "forever" and (rel == addon .. ".lua" or rel == addon .. "Inbound.lua")
              elseif addon == "Blizzard_CombatLog" then
                  include = rel == (client == "era" and "Classic/" or "Mainline/") .. "Blizzard_CombatLog.lua"
              elseif addon == "Blizzard_DelvesCompanionConfiguration" then
                  include = client == "forever"
              elseif addon == "Blizzard_CovenantToasts" then
                  include = client == "forever" and filename == "Blizzard_CovenantChoiceToast.lua"
              elseif addon == "Blizzard_StableUI" then
                  include = client == "forever" and rel == "Camelot/Blizzard_StableUI.lua"
              elseif addon == "Blizzard_PrivateAurasUI" then
                  include = client == "forever" and rel == "Shared/PrivateAurasTooltip.lua"
              elseif addon == "Blizzard_MirrorTimer" or addon == "Blizzard_GamepadSoftCursor" or addon == "Blizzard_ButtonPulse"
                  or addon == "Blizzard_SplashFrame" or addon == "Blizzard_FramerateFrame" or addon == "Blizzard_UIModes"
                  or addon == "Blizzard_ClientSceneVisManager" or addon == "Blizzard_LegacyChallengeTracker"
                  or addon == "Blizzard_GameMenuEsc" then
                  include = client == "forever"
              elseif addon == "Blizzard_PetBattleUI" then
                  include = client == "forever" and (rel == "Shared/Blizzard_PetBattleUI.lua" or rel == "Mainline/Blizzard_PetBattleUI.lua")
              elseif addon == "Blizzard_TransmogShared" or addon == "Blizzard_MajorFactions" then
                  include = client == "forever"
              elseif addon == "Blizzard_Tutorials" then
                  include = client == "forever" and (tutorialFiles[filename] or filename == "Blizzard_Tutorials_Managed.lua")
              elseif addon == "Blizzard_TutorialManager" then
                  include = client == "forever" and (filename == "Blizzard_TutorialHelper.lua" or filename == "Blizzard_TutorialMainFrame.lua"
                      or filename == "Blizzard_TutorialPointerFrame.lua" or filename == "Blizzard_TutorialEffects.lua")
              elseif addon == "Blizzard_MawBuffs" or addon == "Blizzard_TieredEntranceTraits" then
                  include = client == "forever"
              elseif addon == "Blizzard_ArchaeologyUI" then
                  include = client == "forever" and (filename == "Blizzard_ArchaeologyUI.lua"
                      or filename == "Blizzard_ArchaeologyUI_Bootstrap.lua")
              elseif addon == "Blizzard_PlayerChoice" then
                  include = client == "forever" and (filename == "Blizzard_PlayerChoiceOptionBase.lua"
                      or filename:match("^Blizzard_PlayerChoice%w+Template%.lua$") or filename == "Blizzard_PlayerChoiceTimer.lua"
                      or filename == "Blizzard_PlayerChoice_Bootstrap.lua"
                      or filename == "Blizzard_PlayerChoiceToggleButton.lua" or filename == "Blizzard_PlayerChoice.lua")
              elseif addon == "Blizzard_Gamepad" or addon == "Blizzard_GamepadActionBars" or addon == "Blizzard_GamepadTargeting" then
                  include = client == "forever"
              elseif addon == "Blizzard_Deprecated_ArenaUI" then
                  include = client == "forever"
              elseif addon == "Blizzard_GarrisonBase" then
                  include = client == "forever" and (filename == "GarrisonBaseUtils.lua"
                      or filename == "AdventuresFollowerTooltip.lua" or filename == "GarrisonFollowerTooltip.lua" or filename == "FloatingGarrisonFollowerTooltip.lua")
              elseif addon == "Blizzard_SettingsDefinitions_Shared" then
                  include = rel == "Mac.lua" or (client == "forever"
                      and (rel == "AccessibilitySettingsPreview.lua" or rel == "Mainline/QuestTextPreview.lua"))
              elseif addon == "Blizzard_SettingsDefinitions_Frame" then
                  include = rel == "ActionBars.lua" or rel == "Keybindings.lua"
                      or rel == "CombatAudioAlertConstants.lua" or rel == "CombatAudioAlertUtil.lua"
                      or filename == "CombatOverrides.lua" or filename == "ControlsOverrides.lua"
                      or filename == "SocialOverrides.lua" or filename == "ColorblindOverrides.lua"
                      or filename == "NameplatesOverrides.lua"
              elseif addon == "Blizzard_HelpFrame" then
                  include = filename == "HelpFrame.lua"
              elseif addon == "Blizzard_StaticPopup_Game" then
                  include = filename == "GameDialogDefs.lua" or filename == "GameDialogDefsUtil.lua"
                      or rel == "Classic/StaticPopupSpecial.lua"
              elseif addon == "Blizzard_Game" then
                  include = client == "forever" and (rel == "Shared/GameEvent.lua" or filename == "EventImplementation.lua"
                      or filename == "EventImplementationUtils.lua")
              end
              if not skip[rel] and include and not (addon == "Blizzard_SharedXML" and rel == "middleclass.lua") then
                local path = folder .. "/" .. addon .. "/" .. rel
                local text = readFile(path)
                if text and addon == "Blizzard_StoreUI" and filename:match("StoreUIInsecure%.lua$") then
                    -- The census already owns StorePreviewFrame. Attach its scripts after startup.
                    text = text:match("^(.-)local storePreviewFrame = CreateFrame")
                elseif text and addon == "Blizzard_CatalogShopTopUpFlow" and rel == addon..".lua" then
                    local methods = text:match("(function CatalogShopTopUpFrameMixin:OnAttributeChanged.-)function CatalogShopTopUpFrameMixin:Leave")
                    text = methods and "CatalogShopTopUpFrameMixin = {}\n"..methods
                elseif text and rel == "Blizzard_CatalogShopTopUpFlow_Elements.lua" then
                    local method = text:match("(function TopUpProductContainerFrameMixin:SetSuggestedProductID%b().-\nend)")
                    text = method and "TopUpProductContainerFrameMixin = {}\n"..method
                elseif text and addon == "Blizzard_CatalogShopRefundFlow" and rel == addon..".lua" then
                    local method = text:match("(function CatalogShopRefundFrameMixin:OnAttributeChanged%b().-\nend)")
                    text = method and "CatalogShopRefundFrameMixin = {}\n"..method
                end
                if text and addon == "Blizzard_StoreUI" and filename:match("StoreUISecure%.lua$") then
                    -- Keep only the XML action handler. Never run store setup or checkout.
                    text = text:match("(function StoreFrame_OnAttributeChanged%b().-\nend)")
                end
                if text and addon == "Blizzard_CombatLogProcessor" and rel == addon .. ".lua" then
                    -- Keep the preview formatter in isolation. The live processor registers
                    -- secure event handlers and reads protected combat-log entries.
                    local head, removed, preview = text:match("^(.-)\n(function CombatLogProcessor:OnLoad.-)(local EventTemplateFormats = .-)\nCombatLogProcessor:OnLoad%b();")
                    text = preview and (head .. "\n" .. removed:gsub("[^\n]", "") .. preview .. "\n")
                elseif text and addon == "Blizzard_CombatLog" then
                    -- Keep the menu closures together, without resetting filters,
                    -- creating frames or replacing chat handlers. Preserve line numbers.
                    local start = text:find("-- Creates the action menu popup", 1, true)
                    local stop = start and text:find("\nfunction Blizzard_CombatLog_UnitMenuClick(", start, true)
                    local prefix = stop and text:sub(1,start-1):gsub("[^\n]", "")
                    local context = stop and text:find("\nfunction CreateCombatLogContextMenu(", stop, true)
                    local contextEnd = context and text:find("\nend", context + 1, true)
                    if contextEnd then
                        text = text:sub(start,stop) .. text:sub(stop + 1,context - 1):gsub("[^\n]", "")
                            .. text:sub(context,contextEnd + 3) .. "\n"
                    else
                        text = stop and text:sub(start,stop)
                    end
                    if text then text = prefix .. text end
                end
                local id = addon .. "/" .. rel
                if text and addon == "Blizzard_SettingsDefinitions_Frame" and (rel == "ActionBars.lua" or rel == "Keybindings.lua") then
                    -- Keep the action bar cache and binding confirmation.
                    -- Skip XML section setup, category registration and login callbacks.
                    local boundary = rel == "ActionBars.lua" and "Register" or "ForEachBinding"
                    local stop = text:find("\nlocal function "..boundary.."(", 1, true)
                    text = stop and text:sub(1,stop)
                end
                if late and M.LATE_SKIP[id] then text = nil end
                if text and not index.text[id] then
                    local files = addon == "Blizzard_Tutorials" and tutorialFiles[filename] and index.tutorials or index.files
                    files[#files + 1] = id
                    index.text[id] = { text = text, path = path }
                    indexHooks(index.hooks, path, text, emptyTableMethods[id])
                    local dialogs = addon == "Blizzard_StaticPopup_Game" and filename ~= "StaticPopupSpecial.lua"
                        and rel ~= "Camelot/GameDialogDefs.lua" -- This override exports only GetBindWarning.
                    if not compatibility[addon] and not dialogs and files == index.files then M.scan(text, id, index.byName) end
                end
              end
            end
        end
    end
    if late then index.settings = settingsIndex(folder,client) end
    return index
end

-- Static checkboxes in ChatConfigFrame. Dynamic channel lists are rebuilt from live memberships.
local chatOptions = {
    CHAT_CONFIG_CHAT_LEFT = true, CHAT_CONFIG_CHAT_CREATURE_LEFT = true, CHAT_CONFIG_OTHER_COMBAT = true,
    CHAT_CONFIG_OTHER_PVP = true, CHAT_CONFIG_OTHER_SYSTEM = true, COMBAT_CONFIG_MESSAGESOURCES_BY = true,
    COMBAT_CONFIG_MESSAGESOURCES_TO = true, COMBAT_CONFIG_MESSAGETYPES_LEFT = true,
    COMBAT_CONFIG_MESSAGETYPES_MISC = true, COMBAT_CONFIG_MESSAGETYPES_RIGHT = true,
}

-- Resolve only earlier TOC exports. A module name never becomes a filesystem request.
function M.moduleValue(exports, directory, name)
    local key = type(name) == "string" and name:match("^%.([%w_][%w_.]*)$")
    if key and not key:find("..", 1, true) and key:sub(-1) ~= "." then
        return exports[directory .. key:gsub("%.", "/") .. ".lua"]
    end
end

-- Runs every indexed file in the sandbox. Returns the sandbox table E (what the files defined) and { loaded = {...}, skipped = { id = error } }.
function M.sandbox(index, st, late, registrants)
    local loading, journal = true, nil
    local function rawset3(k, v) rawset(_G, k, v) end
    loadingNow = true
    local E = {}
    if index.middleclass then E.g_middleClassLoaded = false end
    if registrants then
        -- Collect definitions without replaying post-login registrations.
        E.SettingsRegistrar = {registrants=registrants, AddRegistrant=_G.SettingsRegistrar.AddRegistrant}
        E.RegisterGameMenuEscHandler = function() end
        E.CVarCallbackRegistry = {SetCVarCachable=function() end}
    end
    -- Client-specific files extend shared settings and mixins in place. If a shared definition
    -- failed, never let an extension mutate the census table behind the sandbox.
    local function fallback(k)
        if loading and late and type(k) == "string" and (chatOptions[k] or k == "SlashCmdList" or k == "Settings" or k == "GameEvent" or k == "UnitFrameUtil"
            or k == "ColorblindOverrides" or k == "SocialOverrides"
            or k:match("^UnitPopup") or k:match("^MapCanvas") or k:match("ObjectiveTracker.*Mixin$")
            or k:match("DataProviderMixin$") and not (st.level10 and k == "IconDataProviderMixin")) then return nil end
        return _G[k]
    end
    local proxy = setmetatable({}, { __index = function(_, k) local v = rawget(E, k); if v == nil then v = fallback(k) end return v end,
        __newindex = function(_, k, v) E[k] = v end })
    -- Load-time answers for what the game's engine gives a file as it loads (chosen, not measured; docs/contracts.md): a function the (gap H12)
    -- census only stubs answers an inert value (a table that is empty to ipairs, callable, and a valid table key), so a file that
    -- builds a table from it goes on; a missing Enum member is a number. At run time the fake client answers as it does.
    local isStub = {}
    for _, fn in pairs(st.generated or {}) do isStub[fn] = true end
    local views = {}
    -- Calls whose answer while loading is nothing, not an inert value: the file tests the answer (a gamepad state) before it reads a field.
    local NOTHING = { ["C_GamePad.GetDeviceMappedState"] = true }
    local function view(tbl, ns)
        local v = views[tbl]
        if not v then
            v = setmetatable({}, { __index = function(_, k)
                local x = tbl[k]
                if type(x) == "function" and isStub[x] then return NOTHING[ns .. "." .. tostring(k)] and x or inertCall end
                return x
            end, __newindex = tbl })
            views[tbl] = v
        end
        return v
    end
    local currentAddon, currentDirectory, panelDelegate
    local function quietFrame(...)
        local f = _G.CreateFrame(...)
        if not loading then return f end
        if currentAddon == "Blizzard_UIParentPanelManager" then panelDelegate = f end
        if type(f) == "table" and not st.level10 then for _, m in ipairs({ "RegisterEvent", "RegisterUnitEvent", "RegisterAllEvents" }) do rawset(f, m, function() end) end end
        return f
    end
    local quietRegistry = setmetatable({}, { __index = function(_, name)
        local real = _G.EventRegistry
        local v = real[name]
        if type(v) ~= "function" then return v end
        local register = type(name) == "string" and name:find("^Register")
        return function(_, ...)
            if loading and register then return end
            return v(real, ...)
        end
    end })
    local enumIds, enumView = 0, nil
    local function enumOf(real)
        local own = {}
        if st.level10 then for k, x in pairs(real or {}) do own[k] = x end end -- a file can walk the members
        return setmetatable(own, { __index = function(t, k)
            local x = real and real[k]
            if x == nil then enumIds = enumIds + 1; x = enumIds; rawset(t, k, x) end
            return x
        end })
    end
    local enumViews = {}
    -- Resolve dotted names relative to the importing file, only from successful TOC exports.
    local exports = {}
    local function importer(directory)
        return function(name)
            local value = M.moduleValue(exports, directory, name)
            if value == nil then error("unavailable local UI module", 2) end
            return value
        end
    end
    -- UnitFrameUtil copies native methods at load time. Use the widget's method table
    -- so an instance-level override cannot intercept these display updates.
    local function regionMetatable()
        local methods = {}
        for _, name in ipairs({ "IsObjectType", "SetTexture", "SetAtlas", "SetShown", "GetHeight", "SetSize",
            "SetTexCoord", "SetVertexColor", "SetText" }) do
            methods[name] = function(region, ...)
                local mt = getmetatable(region)
                local fn = type(mt) == "table" and type(mt.__index) == "table" and mt.__index[name]
                if fn then return fn(region, ...) end
            end
        end
        return { __index = methods }
    end
    -- The chat code gives the client its macro reader through this function once, then removes it before an addon loads.
    if late and st.level10 and type(_G.C_Macro) == "table" and rawget(_G.C_Macro, "SetMacroExecuteLineCallback") == nil then
        rawset(_G.C_Macro, "SetMacroExecuteLineCallback", function() end)
    end
    local engine = {
        -- Wraps a function so secure code can call it (a plain pass-through: no taint is modelled here).
        CreateSecureDelegate = function(fn) return function(...) return fn(...) end end,
        securecopy = _G.CopyTable, -- ordinary fixture data only, no secure execution
        issecretvalue = function(v) local f = rawget(_G, "issecretvalue"); return type(f) == "function" and f(v) or false end,
        GetCurrentEnvironment = function() return proxy end,
        GetGlobalEnvironment = function() return proxy end,
    }
    setmetatable(E, {
        __index = function(_, k)
            if k == "_G" then return proxy end
            -- AuraContainerShared re-exports copied tables. Never write those back into addon globals.
            if k == "GetGlobalEnvironment" or k == "GetCurrentEnvironment" then return engine[k] end
            if loading and currentAddon == "Blizzard_UnitFrame" and (k == "GetTextureMetatable" or k == "GetFontStringMetatable") then
                return regionMetatable
            end
            -- Blizzard_AuraButtonTooltip.xml creates a private frame in the secure
            -- environment. The public inbound delegates change its styles.
            if not loading and k == "AuraButtonTooltip" and rawget(E, "AuraContainerUtil") and st.getAuraTooltip then
                return st.getAuraTooltip()
            end
            -- Skip the tracker and settings startup listeners. The captured
            -- registrar has already loaded. Fresh registrars use real events.
            if loading and k == "EventUtil" and (currentAddon == "Blizzard_ObjectiveTracker"
                or currentAddon == "Blizzard_Settings_Shared") then
                return { ContinueAfterAllEvents = function() end }
            end
            if loading and k == "RegisterGameMenuEscHandler"
                and (currentAddon == "Blizzard_PlayerChoice" or currentAddon == "Blizzard_SplashFrame") then
                return function() end
            end
            -- The interaction fixture registers these after the source pass.
            if loading and k == "RegisterPlayerInteraction"
                and (currentAddon == "Blizzard_MailFrame" or currentAddon == "Blizzard_WeeklyRewards") then
                return function() end
            end
            -- Keep the class flyout definitions without starting login setup.
            if loading and currentAddon == "Blizzard_GamepadActionBars" and k == "EventUtil" then
                return { ContinueOnPlayerLogin = function() end }
            end
            if k == "import" and loading and late then return importer(currentDirectory) end
            -- Late pass: a frame a panel file makes at load takes no events, as its XML-built frame would take none here (a handler of a
            -- panel that was never built would run on VARIABLES_LOADED and fail).
            -- At level 10 those panels are built before the first event, and the file's own registration counts.
            if loading and late and k == "CreateFrame" and type(_G.CreateFrame) == "function" then return quietFrame end
            -- Late pass: a callback a file registers on EventRegistry for a frame event (ColorManager's VARIABLES_LOADED) would run when the fake client fires it.
            if loading and late and not st.level10 and k == "EventRegistry" and type(_G.EventRegistry) == "table" then return quietRegistry end
            -- SharedXMLBase defines this private helper before the settings
            -- scripts run. Environment cleanup keeps it out of the census.
            if loading and late and k == "CreateSecureMixinCopy" and st.uiSource and st.uiSource.env then
                return rawget(st.uiSource.env, k)
            end
            local e = engine[k]
            if e ~= nil and (rawget(_G, k) == nil or isStub[rawget(_G, k)]) then return e end
            local v = fallback(k)
            -- A name that Blizzard's files share and the client hides from addons (ScrollingMessageFrameSecureMixin).
            if v == nil and late and st.level10 and st.uiSource and st.uiSource.env then v = rawget(st.uiSource.env, k) end
            if loading then
                if type(v) == "table" and type(k) == "string" and k:match("^C_") then return view(v, k) end
                if type(v) == "function" and isStub[v] then return inertCall end
                if k == "Enum" then
                    enumView = enumView or setmetatable({}, { __index = function(t, name)
                        local base = type(name) == "string" and name:match("^(.+)Meta$")
                        if base then -- Enum.XMeta: NumValues, MinValue, MaxValue of Enum.X (what the file has read from it so far, or the real members)
                            local source = t[base]
                            local n = 0
                            local realBase = type(v) == "table" and v[base]
                            for _ in pairs(type(realBase) == "table" and realBase or source) do n = n + 1 end
                            -- The game's MinValue and MaxValue are the smallest and largest member value (Damageclass 0 and 127 for 46 members,
                            -- GameRule 1 and 190 for 139 on Era; measured, gap H12); an enum with no real numeric members counts from 0.
                            local lo, hi
                            if type(realBase) == "table" then
                                for _, x in pairs(realBase) do
                                    if type(x) == "number" then lo = (lo and lo < x) and lo or x; hi = (hi and hi > x) and hi or x end
                                end
                            end
                            local meta = { NumValues = n, MinValue = lo or 0, MaxValue = hi or math.max(n - 1, 0) }
                            return meta
                        end
                        local real = type(v) == "table" and v[name] or nil
                        local m = enumViews[name]
                        if not m then m = real and type(real) == "table" and not st.level10 and setmetatable({}, { __index = function(_, x) local y = real[x]; if y == nil then enumIds = enumIds + 1; y = enumIds end return y end }) or enumOf(real); enumViews[name] = m end
                        return m
                    end })
                    return enumView
                end
            end
            return v
        end,
        __newindex = function(t, k, v)
            if loading then
                if journal then journal[#journal + 1] = k end
                -- The game makes each named color once (Color.lua): a file that captures one holds the object addon code reads.
                local own = type(v) == "table" and type(k) == "string" and k:find("_COLOR$") and rawget(_G, k)
                if type(own) == "table" and own.r == v.r and own.g == v.g and own.b == v.b and own.a == v.a then v = own end
                rawset(t, k, v)
            else
                (st.level10 and st.clientWrite or rawset3)(k, v) -- runtime writes to a name the sandbox does not hold go to the fake client
            end
        end })
    local report = { loaded = {}, skipped = {}, fallbacks = {} }
    -- Ordinary fixture aura IDs can use a private map. This does not grant
    -- the viewer access to secret values or emulate secure execution.
    local addonTables = { Blizzard_CooldownViewer = { CreateSecureAuraInstanceMap = function() return {} end } }
    -- Chat options and dialog files patch fields on earlier definitions. Stage each file
    -- separately so a failed extension cannot leak changes to the registry.
    local function copyRows(source)
        local copy = {}
        for key, row in pairs(source or {}) do
            if type(row) == "table" then
                local def = {}
                for k, v in pairs(row) do def[k] = v end
                copy[key] = def
            else copy[key] = row end
        end
        return copy
    end
    local tokenScope, combatLogScope
    local pending = {}
    for _, id in ipairs(index.files) do pending[#pending + 1] = id end
    for _ = 1, 3 do
        local retry = {}
        for _, id in ipairs(pending) do
            local entry = index.text[id]
            -- Forever's FrameUtil captures tDeleteItem in a local. Resolve the
            -- harness implementation before it can capture TableUtil's stale alias.
            if id == "Blizzard_SharedXMLBase/FrameUtil.lua" and _G.tDeleteItem then rawset(E, "tDeleteItem", nil) end
            -- Cache only compiler output from this process. Reload the chunk
            -- for fresh closures and globals, preserving file and line details.
            local chunk, err = loadstring(entry.bytecode or entry.text, "@" .. entry.path, entry.bytecode and "b" or "t")
            if chunk and not entry.bytecode and string.dump then
                entry.bytecode, entry.text = string.dump(chunk), nil
            end
            if chunk and jitOff then jitOff(chunk, true) end
            local ok, scope = nil, E
            if id:match("^Blizzard_CombatLogBase/") or id == "Blizzard_CombatLogProcessor/Blizzard_CombatLogProcessor.lua" then
                if not combatLogScope then
                    combatLogScope = setmetatable({ GetCurrentEnvironment = function() return combatLogScope end },
                        { __index = E })
                end
                scope = combatLogScope
            elseif id == "Blizzard_CombatLogProcessor/Blizzard_CombatLogProcessorInbound.lua" then
                -- The inbound file captures the formatter scope before publishing its bridge.
                scope = setmetatable({
                    GetCurrentEnvironment = function() return combatLogScope end,
                    SwapToGlobalEnvironment = function()
                        local processor = combatLogScope and rawget(combatLogScope, "CombatLogProcessor")
                        if not (processor and type(processor.GenerateMessage) == "function"
                            and rawget(combatLogScope, "CombatLogUtil") and rawget(combatLogScope, "COMBATLOG_DEFAULT_COLORS")
                            and rawget(combatLogScope, "COMBATLOG_FILTER_ME") and rawget(combatLogScope, "COMBAT_LOG_POWER_TYPE_STRINGS")) then
                            error("combat log preview dependencies unavailable")
                        end
                    end,
                }, { __index = E, __newindex = E })
            end
            if id == "Blizzard_AuraContainer/Blizzard_AuraContainerGroups.lua" and st.secureAuraMap then
                -- Fixture instance IDs are public. Leave secret keys boxed for the map guard.
                scope = setmetatable({ settablesecurity = st.secureAuraMap, secretunwrap = function(id) return id end },
                    { __index = E, __newindex = E })
            end
            if id == "Blizzard_ChatFrameBase/Mainline/SlashCommandsOverrides.lua" then
                -- Panel commands use the active social UI and its frame state.
                scope = setmetatable({}, { __newindex = E, __index = function(_, key)
                    if key == "ToggleGuildFinder" or key == "ToggleRAFPanel" then return _G[key] end
                    return E[key]
                end })
            end
            if id == "Blizzard_RestrictedAddOnEnvironment/RestrictedInfrastructure.lua" then
                -- Keep the module's prototypes and string extension private until initialization succeeds.
                scope = setmetatable({ string = { gsub = string.gsub }, newproxy = st.infrastructureProxy,
                    issecretvalue = engine.issecretvalue }, { __index = E })
            elseif id == "Blizzard_RestrictedAddOnEnvironment/RestrictedExecution.lua" then
                -- Public addon calls only. The stock module replaces the string metatable
                -- during startup, so give it a private one and no compiler or host globals.
                local infra, stringMeta = report.infrastructure or {}, {}
                scope = {
                    type = type, error = error, tostring = tostring, pairs = pairs, string = string,
                    setmetatable = setmetatable, newproxy = st.infrastructureProxy,
                    getmetatable = function(v)
                        if type(v) == "string" then return stringMeta end
                        return getmetatable(v)
                    end,
                    issecure = function() return false end,
                    rtable = rawget(infra, "rtable"), IsWritableRestrictedTable = rawget(infra, "IsWritableRestrictedTable"),
                    CopyTable = _G.CopyTable, GetFrameMetatable = _G.GetFrameMetatable,
                }
            end
            -- The token dialog and outbound helpers share a private environment.
            -- Only the inbound and error scripts publish client globals.
            if id == "Blizzard_WowTokenUI/Blizzard_WowTokenUI.lua" or id == "Blizzard_WowTokenUI/Blizzard_WowTokenUIOutbound.lua" then
                if not tokenScope then
                    local function market() return st.capi.get().tokenMarket end
                    local function cancel() market().pending = nil end
                    tokenScope = setmetatable({
                        GetCurrentEnvironment = function() return tokenScope end,
                        -- EnvironmentCleanup removes these private formats before the census.
                        TOKEN_REDEEM_GAME_TIME_EXPIRATION_FORMAT = "%s - %s",
                        TOKEN_REDEEM_GAME_TIME_RENEWAL_FORMAT = "%s - %s",
                        TOKEN_REDEEM_BALANCE_FORMAT = "%s - %s",
                        TOKEN_PRICE_LOCK_EXPIRE = "%d",
                        securecall = function(name, ...)
                            if type(_G[name]) == "function" then return _G.securecall(name, ...) end
                        end,
                        C_StoreSecure = { GetCurrencyInfo = function() return { sharedData = market().currency or {} } end },
                        C_WowTokenSecure = {
                            GetBalanceRedeemAmount = function() return market().balanceAmount or 0 end,
                            GetGameTimeRedemptionInfo = function() return market().subscription == true, market().minutesRemaining or 0 end,
                            GetBalanceRedemptionInfo = function()
                                local t = market()
                                return t.currentBalance or 0, t.balanceAmount or 0, t.balanceEnabled == true
                            end,
                            GetPriceLockDuration = function() return market().priceLockDuration or 0 end,
                            CancelRedeem = function() market().redeemCancelled = true end,
                            ConfirmSellToken = function(accept) if not accept then cancel() end end,
                            ConfirmBuyToken = function(accept) if not accept then cancel() end end,
                        },
                    }, { __index = E })
                end
                scope = tokenScope
            end
            if id == "Blizzard_WeeklyRewards/Blizzard_WeeklyRewards_Bootstrap.lua"
                or id == "Blizzard_Professions/Blizzard_Professions_Bootstrap.lua"
                or id == "Blizzard_ProfessionsCustomerOrders/Blizzard_ProfessionsCustomerOrders_Bootstrap.lua"
                or id == "Blizzard_AlliedRacesUI/Blizzard_AlliedRacesUI_Bootstrap.lua"
                or id == "Blizzard_PartyPoseUI/Blizzard_PartyPoseUI_Bootstrap.lua"
                or id == "Blizzard_ArtifactUI/Blizzard_ArtifactUI_Bootstrap.lua"
                or id == "Blizzard_AzeriteUI/Blizzard_AzeriteUI_Bootstrap.lua"
                or id == "Blizzard_RuneforgeUI/Blizzard_RuneforgeUI_Bootstrap.lua"
                or id == "Blizzard_ArchaeologyUI/Blizzard_ArchaeologyUI.lua" then
                -- The loaded panels and their visibility hooks belong to the active client.
                scope = setmetatable({
                    ShowUIPanel = function(...) return _G.ShowUIPanel(...) end,
                    HideUIPanel = function(...) return _G.HideUIPanel(...) end,
                }, { __index = E, __newindex = E })
            end
            if id == "Blizzard_LegacyChallengeTracker/Blizzard_LegacyChallengeTracker.lua" then
                -- Its only listener maintains the stock category index from earned achievements.
                scope = setmetatable({ EventRegistry = _G.EventRegistry }, { __index = E, __newindex = E })
            end
            if id:match("^Blizzard_CatalogShopRefundFlow/.*_Outbound%.lua$") then
                scope = setmetatable({ GetCurrentEnvironment = function() return E end }, { __index = E })
            elseif id == "Blizzard_CatalogShopTopUpFlow/Blizzard_CatalogShopTopUpFlow.lua" then
                -- These private formats are absent from the global string census.
                scope = setmetatable({ CATALOG_SHOP_TOPUPFLOW_PURCHASE = "%d",
                    CATALOG_SHOP_TOPUPFLOW_CURRENT_BALANCE = "%d" }, { __index = E, __newindex = E })
            elseif id == "Blizzard_StoreUI/Blizzard_Shared_StoreUIToggle.lua" then
                -- The imported glue already shares the sandbox's global scope.
                scope = setmetatable({ SwapToGlobalEnvironment = function() end }, { __index = E, __newindex = E })
            end
            local pollPerformance
            if chunk and id == "Blizzard_AddOnPerformance/AddOnPerformance.lua" then
                -- Defer the stock ticker until a fixture supplies a message.
                -- A permanent idle ticker would keep unrelated timer queues busy.
                local timers = {}
                function timers.NewTicker(interval, callback)
                    local ticker
                    pollPerformance = function(active)
                        if active and not ticker and st.advance then
                            ticker = _G.C_Timer.NewTicker(interval, callback)
                        elseif not active and ticker then
                            ticker:Cancel()
                            ticker = nil
                        end
                    end
                end
                -- Use the active chat and panel providers after initialization.
                scope = setmetatable({}, { __newindex = E, __index = function(_, key)
                    if not loading then return _G[key] end
                    if key == "C_Timer" then return timers end
                    return E[key]
                end })
            end
            -- The currency panel registers itself at load. A partial checkout
            -- must not overwrite the fixture's existing panel registration.
            if chunk and id:match("^Blizzard_TokenUI/.*Blizzard_TokenUI%.lua$") then
                scope = setmetatable({ UIPanelWindows = {} }, { __index = E, __newindex = E })
            end
            -- Choice widgets call the live layout handler, including addon overrides.
            if chunk and id == "Blizzard_PlayerChoice/Blizzard_PlayerChoiceOptionBase.lua" then
                scope = setmetatable({}, { __newindex = E, __index = function(_, key)
                    if key == "DefaultWidgetLayout" then return _G.DefaultWidgetLayout end
                    return E[key]
                end })
            end
            if chunk and id == "Blizzard_Deprecated_ArenaUI/Deprecated_ArenaUI.lua" then
                local registry = st.uiSource and rawget(st.uiSource.env or {}, "CVarCallbackRegistry")
                if not registry then
                    chunk, err = nil, "missing arena CVar registry"
                else
                    scope = setmetatable({ CVarCallbackRegistry = registry }, { __index = E, __newindex = E })
                end
            end
            local audioManager = id == "Blizzard_CombatAudioAlerts/Blizzard_CombatAudioAlertManager.lua"
            -- The CVar registry is a private SharedXMLBase frame. Keep its live cache
            -- and callbacks local to these helpers. Era also loads the constants there.
            if chunk and (id == "Blizzard_SettingsDefinitions_Frame/CombatAudioAlertUtil.lua"
                or audioManager) then
                local early = st.uiSource and st.uiSource.env or {}
                local registry = rawget(early, "CVarCallbackRegistry")
                local constants = rawget(E, "CombatAudioAlertConstants") or rawget(early, "CombatAudioAlertConstants")
                if not registry or not constants or (audioManager and not rawget(E, "CombatAudioAlertUtil")) then
                    chunk, err = nil, "missing combat audio settings dependencies"
                else
                    scope = setmetatable({ CVarCallbackRegistry = registry, CombatAudioAlertConstants = constants },
                        { __index = function(_, key)
                            -- Addons can replace a pulse sound after the utility loads.
                            if not loading and (key == "CombatAudioAlertPulseSoundData" or key == "CombatAudioAlertManager") then
                                return _G[key]
                            end
                            return E[key]
                        end, __newindex = E })
                end
            end
            if chunk then
                journal = {}
                local addonName = id:match("^[^/]+")
                local aliases
                if compatibility[addonName] then
                    -- Let the file's own CVar check and do blocks select the
                    -- exports. Namespace writes stay private during startup.
                    aliases = {}
                    scope = setmetatable({}, { __index = function(_, name)
                        local ns = E[name]
                        if loading and name:match("^C_") and type(ns) == "table" then
                            return setmetatable({}, { __index = function(_, key)
                                local fn = ns[key]
                                if type(fn) == "function" then aliases[fn] = name.."."..key end
                                return fn
                            end })
                        end
                        return ns
                    end })
                end
                if id == "Blizzard_Deprecated/"..clickAliases then
                    -- Isolate the file's unrelated menu and spell overrides.
                    scope.MenuUtil, scope.C_Spell, scope.C_ClickBindings = {}, {}, {}
                elseif id == "Blizzard_Deprecated/"..spellTargetFallback then
                    scope.C_SpellBook = {}
                end
                if id == "Blizzard_SharedXMLBase/Pools.lua" or id == "Blizzard_SharedXMLBase/SecureTypes.lua" then -- the pools' active objects
                    scope = setmetatable({ next = st.bornNext, pairs = function(t) return st.bornNext, t end }, { __index = scope, __newindex = scope })
                end
                setfenv(chunk, scope)
                addonTables[addonName] = addonTables[addonName] or {}
                -- Family and flavor files patch methods before other files inherit them.
                local patch = id:match("^Blizzard_SettingsDefinitions_Frame/Camelot/(ColorblindOverrides)%.lua$")
                    or id:match("^Blizzard_SettingsDefinitions_Frame/Camelot/(SocialOverrides)%.lua$")
                    or id == "Blizzard_ObjectiveTracker/Camelot/Blizzard_QuestObjectiveTrackerOverride.lua"
                    and "QuestObjectiveTrackerMixin" or (addonName == "Blizzard_Game" and "GameEvent")
                local base = patch and rawget(E, patch)
                if base then
                    local override = {}
                    for k, v in pairs(base) do override[k] = v end
                    rawset(E, patch, override)
                end
                local dialogs = addonName == "Blizzard_StaticPopup_Game" or addonName == "Blizzard_HelpFrame"
                    or addonName == "Blizzard_AddOnPerformance"
                    or id == "Blizzard_SettingsDefinitions_Frame/Keybindings.lua"
                    or addonName == "Blizzard_PetBattleUI" or addonName == "Blizzard_TransmogShared"
                    or id == "Blizzard_PlayerChoice/Blizzard_PlayerChoiceOptionBase.lua"
                local previous = rawget(E, "StaticPopupDialogs")
                if dialogs then rawset(E, "StaticPopupDialogs", copyRows(previous)) end
                local saved
                if addonName == "Blizzard_ChatFrame" then
                    saved = {}
                    for name in pairs(chatOptions) do
                        local rows = rawget(E, name)
                        if type(rows) == "table" then
                            saved[name] = rows
                            rawset(E, name, copyRows(rows))
                        end
                    end
                end
                currentAddon, currentDirectory = addonName, id:match("^.*/")
                -- Each widget file adds its kind to the manager while it loads. Note them for the frame that the level 10 login builds.
                local notes = st.level10 and addonName == "Blizzard_UIWidgets" and rawget(E, "UIWidgetManager") == nil
                if notes then
                    st.widgetKinds = st.widgetKinds or {}
                    rawset(E, "UIWidgetManager", { RegisterWidgetVisTypeTemplate = function(_, kind, template, getter)
                        if kind ~= nil then st.widgetKinds[kind] = { templateInfo = template, visInfoDataFunction = getter } end
                    end })
                end
                ok, err = pcall(chunk, addonName, addonTables[addonName]) -- the game passes the addon name and one private table all its files share
                if notes then rawset(E, "UIWidgetManager", nil) end
                if ok and pollPerformance then st.pollPerformance = pollPerformance end
                if ok and id == "Blizzard_RestrictedAddOnEnvironment/RestrictedInfrastructure.lua" then
                    report.infrastructure = scope
                elseif ok and id == "Blizzard_RestrictedAddOnEnvironment/RestrictedExecution.lua" then
                    report.execution = scope
                end
                if ok and aliases then
                    if id == "Blizzard_Deprecated/"..clickAliases then report.clickAliases = scope.C_ClickBindings end
                    for name, fn in pairs(scope) do
                        -- The stock getter reads the same prioritized enchant as the cancellation wrapper.
                        local getter = addonName == "Blizzard_Deprecated" and name == "GetWeaponEnchantInfo"
                            and st.installedFrom[name] == "character-state" and rawget(_G, name)
                        if type(fn) == "function" and fn ~= inertCall and not isStub[fn] and (st.generated[name] or getter) then
                            report.fallbacks[name] = { fn, aliases[fn], getter }
                        end
                    end
                end
                currentAddon, currentDirectory = nil, nil
                -- ShowUIPanel is a hand model. Share its slots with the source's private GetUIPanel delegate.
                if ok and panelDelegate and rawget(panelDelegate, "GetUIPanel") then st.panelSlots = panelDelegate end
                panelDelegate = nil
                if ok then exports[id] = err end
                if not ok then for i = #journal, 1, -1 do rawset(E, journal[i], nil) end end
                if base and not ok then rawset(E, patch, base) end
                if dialogs and not ok then rawset(E, "StaticPopupDialogs", previous) end
                if saved and not ok then for name, rows in pairs(saved) do rawset(E, name, rows) end end
                journal = nil
            end
            if ok then report.loaded[#report.loaded + 1] = id; report.skipped[id] = nil
            else retry[#retry + 1] = id; report.skipped[id] = tostring(err) end
        end
        if #retry == 0 or #retry == #pending then break end
        pending = retry
    end
    loading = false
    loadingNow = false
    if registrants then
        -- Use the live override table so addon hooks see section creation.
        rawset(E,"ActionBarsOverrides",nil)
        rawset(E,"SettingsRegistrar",nil)
        rawset(E,"RegisterGameMenuEscHandler",nil)
        rawset(E,"CVarCallbackRegistry",rawget(st.uiSource.env,"CVarCallbackRegistry"))
    end
    return E, report, tokenScope
end

-- Source files are fixed for a test process. Each load still runs the files in its own sandbox.
local indexes = package.loaded["checkthat.uiSourceIndexes"] or {}
package.loaded["checkthat.uiSourceIndexes"] = indexes

-- Installs what the census names. Returns the paths installed.
function M.load(st, folder, client, env, late)
    M.loadfile = env and env.loadfile or loadfile
    local root = addonsFolder(folder)
    if not root then st.uiSource = { folder = folder, error = "no Interface/AddOns/Blizzard_SharedXMLBase in this folder", installed = {} }; return {} end
    local key = root .. "\0" .. client .. (late and ":late" or ":early")
    local index = indexes[key]
    if not index then
        local bc = not (env and env.inspectUISource) and getBinCache()
        local uiStamp = bc and bc.stamps["uiSourceRoot:" .. client] == root and bc.stamps["uiSource:" .. client]
        local cacheKey = uiStamp and ("uisrc_" .. client .. (late and "_late_" or "_early_") .. uiStamp:sub(1, 12))
        if cacheKey then
            local cached = bc.get(cacheKey, uiStamp)
            if type(cached) == "table" and type(cached.files) == "table" and type(cached.text) == "table" then
                index = cached
            end
        end
        if not index then
            index = M.index(root, client, late)
            if cacheKey then
                precompileEntries(index.text)
                if index.settings then precompileEntries(index.settings.text) end
                bc.put(cacheKey, uiStamp, index)
            end
        end
        indexes[key] = index
    end
    if not late then st.modifiedClicks = index.modifiedClicks end
    if late then st.stockMacroUIToc = index.macroUIToc end
    if late and env and st.surface and st.surface.game and st.surface.game.templateNames then
        local known = st.surface.templates8 or {}
        local wanted = {}
        for name in pairs(st.surface.game.templateNames) do if known[name] == nil then wanted[name] = true end end
        env.templates9 = env.templates9 or {}
        for name, tmpl in pairs(M.sourceTemplates(root, client, wanted)) do if env.templates9[name] == nil then env.templates9[name] = tmpl end end
        -- Era's tab resize reads the XML dimensions and the intrinsic ButtonText width.
        if client == "era" then
            local tabFiles = {
                PanelTabButtonTemplate = "Blizzard_SharedXML/Classic/SharedUIPanelTemplates.xml",
                CharacterFrameTabButtonTemplate = "Blizzard_FrameXML/Classic/CharacterFrameTemplates.xml",
            }
            for name, path in pairs(tabFiles) do
                if known[name] then
                    local templateKey = root .. "|era|tab-layout|" .. name
                    if templateCache[templateKey] == nil then
                        templateCache[templateKey] = false
                        local xml = readFile(root .. "/" .. path)
                        if xml then
                            local X = assert(M.loadfile(M.here .. "/fake_xml.lua"))("visual")
                            for _, item in ipairs(X.items(X.parse(xml, true), true, true, true)) do
                                local def = item.def
                                if def and def.name == name then
                                    def.tabLayout = true
                                    for _, child in ipairs(def.children) do
                                        if child.buttonText then child.visualLabel = true end
                                    end
                                    if name == "CharacterFrameTabButtonTemplate" then
                                        local warnings = {}
                                        env.compileXmlScripts(def, root .. "/" .. path, warnings)
                                        assert(#warnings == 0, table.concat(warnings, "; "))
                                    end
                                    templateCache[templateKey] = def
                                    break
                                end
                            end
                        end
                    end
                    env.templates9[name] = templateCache[templateKey] or env.templates9[name]
                end
            end
        end
    end
    if late and #index.files == 0 then return {} end
    -- Intrinsic frame types become templates level 9 reads.
    if env and not late then
        env.templates9 = env.templates9 or {}
        for name, tmpl in pairs(M.intrinsics(root, client)) do if env.templates9[name] == nil then env.templates9[name] = tmpl end end
    end
    local E, report, tokenScope = M.sandbox(index, st, late)
    local flows = {
        Blizzard_CatalogShopTopUpFlow = rawget(E, "TopUpProductContainerFrameMixin")
            and rawget(E, "CatalogShopTopUpFlowInboundInterface") and rawget(E, "CatalogShopTopUpFrameMixin"),
        Blizzard_CatalogShopRefundFlow = rawget(E, "CatalogShopRefundFlowOutbound")
            and rawget(E, "CatalogShopRefundFlowInboundInterface") and rawget(E, "CatalogShopRefundFrameMixin"),
    }
    local tokenReady = tokenScope and rawget(tokenScope, "WowTokenRedemptionFrame_OnAttributeChanged")
        and rawget(tokenScope, "WowTokenOutbound") and rawget(E, "WowTokenRedemptionFrame_ShowDialog")
    -- Combat-log menus participate in the active menu manager.
    local combatLogMenu = late and rawget(E, "CreateCombatLogContextMenu")
    if combatLogMenu then
        setfenv(combatLogMenu, setmetatable({ MenuUtil = _G.MenuUtil }, { __index = E }))
    end
    -- The public playback event handler drains the hand model's queue. Keep
    -- source commands and message observers on that same queue.
    if late and st.installedFrom.TextToSpeech_Speak == "fake_blizzard.lua" then
        rawset(E, "TextToSpeech_Speak", _G.TextToSpeech_Speak)
        rawset(E, "TextToSpeech_StopAll", _G.TextToSpeech_StopAll)
    end
    if late and rawget(E, "RegisterAutoHide") and rawget(E, "UnregisterAutoHide") and rawget(E, "AddToAutoHide") then
        st.hoverDriver = E
    end
    local groups = late and rawget(E, "AuraContainerUtil")
    if groups and groups.CreateAuraGroup and groups.CreateAuraGroupManager then st.stockAuraGroups = groups end
    if late then st.unitPositionSecure = rawget(E,"UnitPositionFrameUpdateSecureMixin") end
    if env and env.inspectUISource then env.inspectUISource(index, E, report) end
    -- Era's late Classic/SharedUIPanelTemplates.lua replaces FrameUtil's parent lookup.
    -- Leave it to the hand port so the early definition cannot mask that override.
    if client == "era" and not late then rawset(E, "GetAppropriateTopLevelParent", nil) end
    local installed, trace = {}, os.getenv("UIS_TRACE")
    local function installedPath(path)
        st.generated[path] = nil
        st.installedFrom[path] = "blizzard-ui"
        installed[#installed + 1] = path
    end
    if not late then
        -- Keep load-on-demand UI out of the startup census. The runner compiles
        -- the matching TOC and its XML only when a caller requests this addon.
        local era = client == "era"
        local name = era and "Blizzard_AuctionUI" or "Blizzard_AuctionHouseUI"
        local host = era and "AuctionFrame" or "AuctionHouseFrame"
        local function panelFor(addon, frame, toc, validate)
            local panel = {root = root, host = frame, toc = root .. "/" .. addon .. "/" .. toc}
            local before = {}
            function panel.scan(text, path)
                local names = {}
                M.scan(text, path, names)
                for key in pairs(names) do
                    if not before[key] then
                        local value = rawget(_G, key)
                        local previous = { value = value, methods = {} }
                        if type(value) == "table" then
                            for k, fn in pairs(value) do
                                if type(fn) == "function" then previous.methods[k] = fn end
                            end
                        end
                        before[key] = previous
                    end
                end
            end
            function panel.finish()
                if validate then validate() end
                for key, old in pairs(before) do
                    local value = rawget(_G, key)
                    if value ~= old.value and (type(value) == "table" or type(value) == "function") then installedPath(key) end
                    if type(value) == "table" then
                        for k, fn in pairs(value) do
                            if type(k) == "string" and type(fn) == "function" and fn ~= old.methods[k] then
                                installedPath(key .. "." .. k)
                            end
                        end
                    end
                end
                before = nil
            end
            return panel
        end
        st.stockPanels = {
            [name] = panelFor(name, host, name .. (era and "_Classic.toc" or ".toc"), function()
                local categories = rawget(_G, "AuctionCategories")
                assert(type(categories) == "table" and #categories > 0, "empty AuctionCategories")
                assert(type(rawget(_G, "AuctionFrame_CreateCategory")) == "function", "missing category factory")
            end),
            Blizzard_TrainerUI = index.trainerUI and panelFor("Blizzard_TrainerUI", "ClassTrainerFrame", "Blizzard_TrainerUI.toc") or nil,
        }
        st.ensureAuctionHost = function()
            if C_AddOns.LoadAddOn(name) then return rawget(_G, host) end
        end
        st.ensureTrainerHost = index.trainerUI and function()
            if C_AddOns.LoadAddOn("Blizzard_TrainerUI") then return rawget(_G, "ClassTrainerFrame") end
        end
    end
    if report.infrastructure and st.installInfrastructure then
        st.installInfrastructure(report.infrastructure, installedPath)
        local execution = report.execution
        local exports = {"CallRestrictedClosure", "AddReferencedFrame", "PropagateForbiddenToReferencedFrames"}
        local complete = execution and execution.rtable == _G.rtable
        for _, name in ipairs(exports) do
            if not complete or type(execution[name]) ~= "function" or not st.generated[name]
                or _G[name] ~= st.generated[name] then complete = false; break end
        end
        if complete then
            -- Keep the original rejection errors. The late UI wrapper would swallow them.
            for _, name in ipairs(exports) do
                _G[name] = execution[name]
                installedPath(name)
            end
        end
    end
    local function take(path, value)
        installedPath(path)
        -- Preserve direct calls to these stock methods. The template never binds them as load scripts.
        -- W10: a missing texture kit raises after the first pieces are created.
        if path == "NineSliceUtil.ApplyLayout" then return value end
        if path == "ModelSceneResetButtonMixin.OnLoad" or path == "ModelScenelRotateButtonMixin.OnLoad" then
            return value
        end
        if (late or trace) and type(value) == "function" then
            local inner = value
            local addon, at
            local function pass(ok, ...)
                if ok then return ... end
                local own, where = addon, at
                addon, at = nil, nil
                -- The addon's own error goes on to the caller, as in the game (#1154). So does one without a place: endless recursion left no
                -- stack to find it, and nobody can say that it is Blizzard's.
                if not late or own or st.errorSite and not where then error((...), 0) end
                -- Error text and call arguments can contain private UI data: report only the place.
                if st.onUIFailure then st.onUIFailure(path, where, (...)) end -- the text is for our own tests, never for a report
            end
            local function locate(err)
                if st.errorSite then addon, at = st.errorSite(err) end
                return err
            end
            if trace then
                local function traceback(err)
                    ioerr:write("TRACE ", path, "\n", dbgtb("", 2), "\n")
                    return locate(err)
                end
                value = function(...) return pass(xpcall(inner, traceback, ...)) end
            else
                value = function(...) return pass(xpcall(inner, locate, ...)) end
            end
        end
        return value
    end
    for key, fn in pairs(report.clickAliases or {}) do
        local path = "C_ClickBindings."..key
        if (key == "MakeModifiers" or key == "GetStringFromModifiers") and type(fn) == "function"
            and st.generated[path] and _G.C_ClickBindings[key] == st.generated[path] then
            _G.C_ClickBindings[key] = take(path, fn)
        end
    end
    -- A recorded legacy answer can be more specific than its modern
    -- counterpart. Resolve direct aliases only after all providers settle.
    local commands = late and rawget(E, "SlashCmdList")
    if next(report.fallbacks) or commands or index.settings then
        st.installFallbacks = function(all)
            local slots = _G.SettingsRegistrar and _G.SettingsRegistrar.registrants
            if index.settings and slots and #slots == #index.settings.files and _G.IsMacClient() == false
                and rawget(st.uiSource.env,"CVarCallbackRegistry") then
                local callbacks = {}
                local definitions, result = M.sandbox(index.settings,st,true,callbacks)
                -- Equal counts can hide two registrations in one file and none in another.
                local valid = #callbacks == #slots and not next(result.skipped)
                for i,id in ipairs(index.settings.files) do
                    if result.loaded[i] ~= id or type(callbacks[i]) ~= "function"
                        or debug.getinfo(callbacks[i],"S").source ~= "@" .. index.settings.text[id].path then
                        valid = false
                        break
                    end
                end
                if valid then
                    -- Only expose helpers from the verified definition files, without registering twice.
                    local function expose(target, key, path, fn, file, inherited)
                        local script = index.settings.text["Blizzard_SettingsDefinitions_"..file..".lua"]
                        if script and type(fn) == "function" and st.generated[path] and rawget(target,key) == st.generated[path]
                            and (debug.getinfo(fn,"S").source == "@"..script.path or inherited == fn) then
                            target[key] = take(path,fn)
                            all[#all+1] = path
                        end
                    end
                    for name,file in pairs({CreateAdvancedQualitySectionInitializer="Shared/Graphics",
                            AddTextOptionWithPreview="Shared/Mainline/Text", AddTextOptionsWithPreview="Shared/Mainline/Text",
                            CreateHDSDToggleOptions="Shared/Preset"}) do
                        expose(_G,name,name,rawget(definitions,name),file)
                    end
                    for name,file in pairs({NamePlatesTutorialMixin="Frame/Nameplates",
                            RaidFramePreviewMixin="Frame/Interface", ArachnophobiaMixin="Frame/Accessibility",
                            SettingsTabNarrationMixin="Shared/Graphics",
                            SettingsAdvancedQualityControlsMixin="Shared/Graphics"}) do
                        local source, target = rawget(definitions,name), rawget(_G,name)
                        if source and target then
                            for method,fn in pairs(source) do
                                local base = name == "SettingsTabNarrationMixin" and "NarrationSkipTooltipsMixin"
                                local inherited = base and st.installedFrom[base.."."..method] == "blizzard-ui" and _G[base][method]
                                expose(target,method,name.."."..method,fn,file,inherited)
                            end
                        end
                    end
                    for i,fn in ipairs(callbacks) do
                        local path = "SettingsRegistrar.registrants.#" .. i
                        if st.generated[path] and slots[i] == st.generated[path] then
                            slots[i] = take(path,fn)
                            all[#all+1] = path
                        end
                    end
                end
            end
            if commands and _G.SlashCmdList then
                local safeDump = st.installedFrom.DevTools_DumpCommand == "fake_clientpanels.lua" and _G.DevTools_DumpCommand
                for _, id in ipairs(report.loaded) do
                    for key in (publicCommands[id] or ""):gmatch("%S+") do
                        local path, fn = "SlashCmdList." .. key, commands[key]
                        -- ImportListToHash retains these Era callbacks without registering chat aliases.
                        local voice = client == "era" and key == "VOICECHAT"
                        local direct = voice or (client == "era" and key == "TRANSMOG_OUTFIT")
                        if st.generated[path] and (direct or type(_G["SLASH_" .. key .. "1"]) == "string")
                            and _G.SlashCmdList[key] == st.generated[path]
                            and not st.installedFrom[path] and type(fn) == "function"
                            and debug.getinfo(fn,"S").source == "@" .. index.text[id].path
                            and (key ~= "DUMP" or type(safeDump) == "function")
                            and (key ~= "SCRIPT" or st.recordScript)
                            and (key ~= "TABLEINSPECT" or st.inspectorDependencies) then
                            if key == "SCRIPT" then
                                setfenv(fn, setmetatable({ RunScript = st.recordScript }, { __index = getfenv(fn) }))
                            elseif key == "TABLEINSPECT" then
                                setfenv(fn, setmetatable(st.inspectorDependencies, { __index = getfenv(fn) }))
                            elseif key == "DUMP" then
                                -- The stock command's guards still run, but the dump dependency reads data only.
                                setfenv(fn, setmetatable({ DevTools_DumpCommand = safeDump }, { __index = getfenv(fn) }))
                            end
                            if voice then
                                -- Only this callback sees the supplied strings missing from Era's census.
                                local scope = setmetatable({}, { __index = getfenv(fn) })
                                setfenv(fn, scope)
                                local fallback = st.generated[path]
                                local handler = take(path, fn)
                                _G.SlashCmdList[key] = function(...)
                                    local strings = st.capi.get().voice.commandStrings
                                    if not strings then return fallback(...) end
                                    scope.VOICE_LEAVE_COMMAND, scope.VOICE_COMMAND_SYNTAX = strings.leave, strings.syntax
                                    if st.onChosen then st.onChosen(path) end
                                    return handler(...)
                                end
                            else
                                _G.SlashCmdList[key] = take(path, fn)
                            end
                            all[#all+1] = path
                        end
                    end
                end
            end
            for name, entry in pairs(report.fallbacks) do
                local fn, origin, getter = unpack(entry, 1, 3)
                -- The stock item alias delegates to the active confirmation model.
                local enchant = name == "ReplaceEnchant" and origin == "C_Item.ReplaceEnchant"
                    and st.installedFrom[name] == "fake_typed.lua (nothing)"
                if (getter and rawget(_G,name) == getter and st.installedFrom["C_PaperDollInfo.GetTemporaryEnchantmentInfo"] == "capi-state")
                    or (st.generated[name] and rawget(_G,name) == st.generated[name] and not st.installedFrom[name])
                    or enchant then
                    if not origin then
                        rawset(_G,name,take(name,fn))
                        all[#all+1] = name
                    elseif st.installedFrom[origin] then
                        local ns, key = origin:match("^([^.]+)%.(.+)$")
                        local current = _G[ns] and _G[ns][key]
                        if type(current) == "function" and current ~= st.generated[origin] then
                            st.inheritedFrom = st.inheritedFrom or {}
                            st.inheritedFrom[name] = origin
                            st.generated[name], st.installedFrom[name] = nil, st.installedFrom[origin]
                            installed[#installed+1], all[#all+1] = name, name
                            rawset(_G,name,current)
                        end
                    end
                end
            end
        end
    end
    local function markReviewedHook(path, member, fn)
        local candidates = index.hooks[member]
        if not (candidates and env and env.emptyBody and env.emptyBody(fn)) then return end
        local info = debug.getinfo(fn, "S")
        local lines = candidates[info.source]
        if lines and lines[info.linedefined] then
            st.clientHooks = st.clientHooks or {}
            st.clientHooks[path] = true
            return true
        end
    end
    if index.middleclass and st.generated.class and type(rawget(E, "Object")) == "table" then
        local source = "@" .. index.text[index.middleclass].path
        local names = { "class", "instanceOf", "subclassOf", "includes" }
        local complete = type(E.Object.static) == "table" and type(E.Object.__instanceDict) == "table"
        for _, name in ipairs(names) do
            local fn = rawget(E, name)
            if not st.generated[name] or type(fn) ~= "function" or debug.getinfo(fn, "S").source ~= source then
                complete = false
            end
        end
        if complete then
            rawset(_G, "Object", E.Object)
            for _, name in ipairs(names) do rawset(_G, name, E[name]); installedPath(name) end
            for _, part in ipairs({"static", "__instanceDict"}) do
                for key, fn in pairs(Object[part]) do
                    local path = "Object." .. part .. "." .. key
                    if st.generated[path] and type(fn) == "function" then
                        installedPath(path)
                        markReviewedHook(path, key, fn)
                    end
                end
            end
        end
    end
    if late and #index.tutorials > 0 then
        -- Wait for the class factory and existing profession providers. Never start the tutorial manager.
        st.loadTutorials = function(all)
            local first = #installed + 1
            local defs, result = M.sandbox({ files = index.tutorials, text = index.text }, st, true)
            st.uiSource.late.files = st.uiSource.late.files + #index.tutorials
            for _, id in ipairs(result.loaded) do report.loaded[#report.loaded + 1] = id end
            for id, err in pairs(result.skipped) do report.skipped[id] = err end
            for name, value in pairs(defs) do
                if type(value) == "table" and name:match("^Class_") and value.super == _G.Class_TutorialBase then
                    local prefix = name .. ".__instanceDict."
                    if st.generated[prefix .. "initialize"] then
                        for key, fn in pairs(value.__instanceDict) do
                            if type(fn) == "function" and key ~= "initialize" and not key:match("^__") and st.generated[prefix .. key] then
                                markReviewedHook(prefix .. key, key, fn)
                                value.__instanceDict[key] = take(prefix .. key, fn)
                            end
                        end
                        st.installTutorialClass(value, nil, name)
                    else
                        local existing = rawget(_G, name)
                        local methods = existing and existing.__instanceDict
                        if methods and env and env.emptyBody then
                            for key, fn in pairs(value.__instanceDict) do
                                local path = prefix .. key
                                if type(fn) == "function" and env.emptyBody(rawget(methods, key))
                                    and markReviewedHook(path, key, fn) then
                                    existing[key] = take(path, fn)
                                end
                            end
                        end
                        rawset(defs, name, existing)
                    end
                elseif type(value) == "function" and st.generated[name] and st.generated[name] == rawget(_G, name) then
                    rawset(_G, name, take(name, value))
                end
            end
            for i = first, #installed do all[#all + 1] = installed[i] end
        end
    end
    -- A line like "GetCVar = C_CVar.GetCVar" copies whatever that name holds while the file loads, here a census stub: not a definition.
    local isStub = {}
    for _, fn in pairs(st.generated) do isStub[fn] = true end
    local names = {}
    for name in pairs(index.byName) do names[#names + 1] = name end
    table.sort(names)
    -- A frame holds the fake client's own state (st, st.frames). Following it would search every frame of the client.
    local function containsInert(t, depth, seen)
        if t == inert then return true end
        if type(t) ~= "table" or t == st or t == st.frames or (depth or 0) > 4 then return false end
        seen = seen or {}
        if seen[t] then return false end
        seen[t] = true
        for _, v in pairs(t) do
            if v == inert or (type(v) == "table" and containsInert(v, (depth or 0) + 1, seen)) then return true end
        end
        return false
    end
    -- TransmogShared defines this global inside a do block, outside the top-level scan.
    local init = late and rawget(E, "InitializeSlotLocationInfo")
    if type(init) == "function" and not report.skipped["Blizzard_TransmogShared/Blizzard_TransmogShared.lua"]
        and st.generated.InitializeSlotLocationInfo and st.generated.InitializeSlotLocationInfo == _G.InitializeSlotLocationInfo then
        _G.InitializeSlotLocationInfo = take("InitializeSlotLocationInfo", init)
        st.transmogSlots = rawget(E, "TRANSMOG_SLOTS")
    end
    -- Keep the harness pool and registry identity. Install only census callbacks, with
    -- their definition data. Runtime lookups must see changes made by the addon.
    local dialogs = late and rawget(E, "StaticPopupDialogs")
    if dialogs and _G.StaticPopupDialogs then
        for key, row in pairs(dialogs) do
            local target = rawget(_G.StaticPopupDialogs, key)
            if type(target) == "table" and type(row) == "table" and not containsInert(row) then
                for field, value in pairs(row) do
                    local path = "StaticPopupDialogs." .. key .. "." .. field
                    if type(value) == "function" then
                        if not isStub[value] and value ~= inertCall and st.generated[path] and st.generated[path] == target[field] then
                            target[field] = take(path, value)
                        end
                    elseif target[field] == nil then target[field] = value end
                end
            end
        end
        rawset(E, "StaticPopupDialogs", _G.StaticPopupDialogs)
    end
    for _, name in ipairs(names) do
        local value, target = rawget(E, name), rawget(_G, name)
        local files = index.byName[name]
        local flow = files[#files]:match("^(Blizzard_CatalogShop%a+Flow)/")
        if flow and not flows[flow] then value = nil end
        if files[#files] == "Blizzard_WowTokenUI/Blizzard_WowTokenUIInbound.lua" and not tokenReady then value = nil end
        if files[#files]:match("^Blizzard_StoreUI/") and (name == "StoreFrame_OnAttributeChanged"
            or not rawget(E, "StoreFrame_OnAttributeChanged")) then value = nil end
        if name == "StaticPopupDialogs" or name == "SlashCmdList" or M.excluded(files[#files]) then value = nil end -- the last file to define a name wins, as in the game
        local file = files[#files]
        local reviewed = emptyGlobals[file]
        if reviewed and reviewed[name] and env and env.emptyBody and type(value) == "function"
            and debug.getinfo(value, "S").source == "@" .. index.text[file].path and env.emptyBody(value)
            and type(target) == "function" and (target == st.generated[name] or env.emptyBody(target)) then
            st.clientHooks = st.clientHooks or {}
            st.clientHooks[name] = true
        end
        if type(value) == "function" and (isStub[value] or value == inertCall) then -- an alias of a stub: no definition
        elseif type(value) == "function" and type(target) == "function"
            and (st.generated[name] == target or (late and st.installedFrom[name] == "fake_blizzard.lua (nothing)")
                -- Era loads this factory late. Its stock resize path needs the full list view, including acquire locks.
                or (late and name == "CreateScrollBoxListLinearView" and st.installedFrom[name] == "fake_blizzard.lua")
                or (late and st.installedFrom[name] == "fake_defaults.lua"
                    and (name == "ConvertSecondsToUnits" or name == "UICheckButtonFontString_SetParentKeyAlias" or name == "SharedTooltip_OnLoad"))
                or (late and name == "InClickBindingMode" and st.installedFrom[name] == "character-state")) then
            rawset(_G, name, take(name, value))
        elseif type(value) == "table" and type(target) == "table" and value ~= target then
            if name == "BANK_PANELS" and type(value[1]) == "table" and type(target[1]) == "table"
                and value[1].name == target[1].name then
                local path, fn = "BANK_PANELS.#1.SetTitle", value[1].SetTitle
                if st.generated[path] and target[1].SetTitle == st.generated[path]
                    and type(fn) == "function" and not isStub[fn] and fn ~= inertCall then
                    target[1].SetTitle = take(path, fn)
                end
            end
            if chatOptions[name] then
                -- Composite combat rows store a list of event types absent from the census.
                -- Match those by their captured label and leave the captured row intact.
                for n, row in pairs(value) do
                    local dest = type(n) == "number" and rawget(target, n)
                    if type(dest) == "table" and type(row) == "table" and (row.type == dest.type
                            or (type(row.type) == "table" and dest.type == nil and row.text and row.text == dest.text)) then
                        for key, fn in pairs(row) do
                            if type(key) == "string" and type(fn) == "function" and fn ~= inertCall and not isStub[fn] then
                                local path = name .. ".#" .. n .. "." .. key
                                if st.generated[path] and st.generated[path] == rawget(dest, key) then dest[key] = take(path, fn) end
                            end
                        end
                    end
                end
            end
            for member, fn in pairs(value) do
                if type(member) ~= "string" or fn == inertCall then goto continue end
                -- A mixin gathers its methods from the mixins it builds on (ScrollBarMixin takes CallbackRegistryMixin's): the table is
                -- completed with every member the census table lacks, or a real OnLoad finds no RegisterCallback.
                local existing = rawget(target, member)
                -- Only a subset of the settings files runs here. Preserve
                -- the captured post-login queue and its numeric callbacks.
                if name == "SettingsRegistrar" and member == "registrants" and existing then goto continue end
                if type(fn) == "function" and not isStub[fn] and existing == nil then rawset(target, member, fn); goto continue end
                -- An object Blizzard made and set up (EventRegistry: callbackTables, executingEvents) hands its state to the census table.
                -- Never overwrite a census table entry with a table that holds load-time inert placeholders (e.g., RAID_CLASS_COLORS).
                if type(fn) ~= "function" and fn ~= nil and (existing == nil or (type(fn) == "table" and type(existing) == "table")) and not containsInert(fn) then
                    rawset(target, member, fn); goto continue
                end
                local path = name .. "." .. member
                -- Some XML mixins arrive after the placeholder pass. Preserve measured and behavioral providers.
                local mixinDefault = late and st.installedFrom[path] == "fake_defaults.lua" and name:match("Mixin$")
                    and type(fn) == "function" and not env.emptyBody(fn)
                if type(fn) == "function" and not isStub[fn] and type(target[member]) == "function"
                    and (st.generated[path] == target[member] or mixinDefault) then
                    markReviewedHook(path, member, fn)
                    rawset(target, member, take(path, fn))
                end
                ::continue::
            end
            -- A snapshot of an initialized tracker holds only the private marker
            -- of its pool. Supply the same pool object to manager and module calls.
            if name == "ObjectiveTrackerManager" and st.installedFrom["ObjectiveTrackerManager.AcquireFrame"] == "blizzard-ui"
                and st.installedFrom.CreateFramePoolCollection == "blizzard-ui" then
                local marker = "ObjectiveTrackerManager.poolCollection.private"
                if target.poolCollection and st.generated[marker] and target.poolCollection.private == st.generated[marker] then
                    local ok, pool = pcall(_G.CreateFramePoolCollection)
                    if ok and type(pool) == "table" and type(pool.private) == "function" and not isStub[pool.private] then
                        pool.private = take(marker, pool.private)
                        target.poolCollection = pool
                        rawset(E, name, target)
                    end
                end
            end
            -- Use the active setting, layout and callback registries after loading the source controls.
            -- Source buttons and public manager methods must share pending keys and handlers.
            if late and (name == "Settings" or name == "CustomBindingManager" or name == "InputUtil") then rawset(E, name, target) end
            -- Share panel registrations with ShowUIPanel after installing nested callbacks.
            -- UIParentUtil reads the height cached on the receiver of UpdateAnchors.
            if name == "UIPanelWindows" or name == "DebugBarManager" then rawset(E, name, target) end
        end
    end
    -- Camelot builds the array from the named tabs. The census serialized each twice.
    local rows = late and client == "forever" and rawget(E, "PAPERDOLL_SIDEBARS")
    if rows and _G.PAPERDOLL_SIDEBARS then
        for i, key in ipairs({"STATS","EQUIPMENTMANAGER","TITLES","PET"}) do
            local name = "PAPERDOLL_SIDEBARTAB_" .. key
            local tab, row = _G[name], _G.PAPERDOLL_SIDEBARS[i]
            if tab and row and rawget(rows, i) and rows[i] == rawget(E, name) and st.installedFrom[name..".IsActive"] == "blizzard-ui" then
                local paths, shared = {}, true
                for member, fn in pairs(row) do
                    if type(fn) == "function" then
                        local path = "PAPERDOLL_SIDEBARS.#"..i.."."..member
                        if st.generated[path] ~= fn or st.installedFrom[name.."."..member] ~= "blizzard-ui" then
                            shared = false
                            break
                        end
                        paths[#paths+1] = path
                    end
                end
                if shared then
                    _G.PAPERDOLL_SIDEBARS[i] = tab
                    for _, path in ipairs(paths) do installedPath(path) end
                end
            end
        end
    end
    -- TableUtil captures table.removevalue before defaults load. A stale alias leaves
    -- released frames in ScrollBoxListView when a provider becomes empty.
    if _G.tDeleteItem then rawset(E, "tDeleteItem", nil) end
    -- The same stale alias can keep a cancelled effect in the active scene.
    if _G.tUnorderedRemove then rawset(E, "tUnorderedRemove", nil) end
    -- GuildMicroButton replaces this table on initial load. Rows read the same live acknowledgements.
    if late then rawset(E, "DISPLAYED_COMMUNITIES_INVITATIONS", nil) end
    -- Collection shortcuts use the existing panel bridge until the journal supplies CollectionsJournal_SetTab.
    if late and st.installedFrom.SetCollectionsJournalShown == "fake_blizzard.lua" then
        rawset(E, "SetCollectionsJournalShown", nil)
    end
    if st.level9 and client == "forever" then
        rawset(E,"GetKeysArray",nil)
        rawset(E,"GetValuesArray",nil)
    end
    -- The game has one global for these entry points, so stock event handlers must see a later hook or replacement.
    if late then
        for _, name in ipairs({ "ShowPerksProgramFrame", "ShowRuneforgeFrame", "ShowPendingPlayerChoiceResponseUI",
            "CheckActiveStoreForFree", "IsBoostTutorialScenario", "BoostTutorial_LoadUI", "ShowProfessionEquipmentHelpTip",
            "WarfrontsPartyPoseFrame_TryShow", "WowSurveyStatusFrame_OnSurveyDelivered", "WeeklyRewards_ShowUI" }) do
            if rawget(_G, name) then rawset(E, name, nil) end
        end
    end
    -- ItemUtil must see addon hooks and the active item-context predicates.
    if st.level9 and _G.ItemButtonUtil then rawset(E,"ItemButtonUtil",nil) end
    -- Late cooldown items share settings and alert hooks with the addon.
    if late and client == "forever" and st.installedFrom.CooldownViewerAlert_PlayAlert == "blizzard-ui" then
        rawset(E,"CooldownViewerAlert_PlayAlert",nil)
        rawset(E,"CooldownViewerSettings",nil)
    end
    if late and st.installedFrom["SimpleCheckoutInboundInterface.IsShown"] == "blizzard-ui" then
        local checkout = _G.CreateFrame("Frame", nil, _G.UIParent)
        checkout:Hide()
        checkout:SetAttribute("isshown", false)
        checkout:SetScript("OnShow", function(self) self:SetAttribute("isshown", true) end)
        checkout:SetScript("OnHide", function(self) self:SetAttribute("isshown", false) end)
        rawset(E, "SimpleCheckout", checkout)
    end
    if late and st.installedFrom["ClientSceneVisManagerMixin.OnLoad"] == "blizzard-ui" then
        local frame = _G.ClientSceneVisManager
        _G.Mixin(frame, _G.ClientSceneVisManagerMixin)
        frame:SetScript("OnEvent", frame.OnEvent)
        frame:OnLoad()
    end
    if tokenReady then
        local redemption = _G.CreateFrame("Frame", nil, _G.UIParent)
        local dialog = _G.CreateFrame("Frame", nil, _G.UIParent)
        redemption:Hide()
        dialog:Hide()
        rawset(E, "WowTokenRedemptionFrame", redemption)
        rawset(E, "WowTokenDialog", dialog)
        for _, label in ipairs({ {"Title", "GameFontNormalLarge"}, {"Description", "GameFontHighlight"},
            {"ConfirmationDesc", "GameFontNormal"}, {"ConfirmationDescLine2", "GameFontNormal"},
            {"PriceLabel", "NumberFontNormal"}, {"CautionText", "GameFontRed"} }) do
            dialog[label[1]] = dialog:CreateFontString(nil, "ARTWORK", label[2])
        end
        dialog.CompletionIcon, dialog.CautionIcon = dialog:CreateTexture(), dialog:CreateTexture()
        dialog.Spinner = _G.CreateFrame("Frame", nil, dialog)
        dialog.Button1, dialog.Button2 = _G.CreateFrame("Button", nil, dialog), _G.CreateFrame("Button", nil, dialog)
        redemption:SetScript("OnAttributeChanged", tokenScope.WowTokenRedemptionFrame_OnAttributeChanged)
        dialog:SetScript("OnShow", tokenScope.WowTokenDialog_OnShow)
        dialog:SetScript("OnHide", tokenScope.WowTokenDialog_OnHide)
        dialog:SetScript("OnEvent", tokenScope.WowTokenDialog_OnEvent)
        for _, name in ipairs({"TOKEN_SELL_CONFIRM_REQUIRED", "TOKEN_BUY_CONFIRM_REQUIRED", "AUCTION_HOUSE_CLOSED"}) do
            dialog:RegisterEvent(name)
        end
    end
    if late then
        for addon, methods in pairs(flows) do
            local name = addon:match("^Blizzard_(.-)Flow").."Frame"
            local frame = _G[name]
            if frame and methods.OnAttributeChanged then
                frame:Hide()
                frame:SetAttribute("isshown", false)
                if name == "CatalogShopTopUpFrame" then
                    for key, fn in pairs(methods) do frame[key] = fn end
                    local container = frame.TopUpProductContainerFrame
                    container.SetSuggestedProductID = E.TopUpProductContainerFrameMixin.SetSuggestedProductID
                end
                frame:SetScript("OnShow", function(self) self:SetAttribute("isshown", true) end)
                frame:SetScript("OnHide", function(self) self:SetAttribute("isshown", false) end)
                frame:SetScript("OnAttributeChanged", methods.OnAttributeChanged)
            end
        end
    end
    local storeAction = rawget(E, "StoreFrame_OnAttributeChanged")
    if storeAction and rawget(E, "StoreFrame_SetShown") then
        -- Private XML endpoints for the stock inbound bridge. Category and
        -- product requests stop at the frame attribute boundary.
        local function hidden(parent)
            local frame = _G.CreateFrame("Frame", nil, parent)
            frame:Hide()
            return frame
        end
        local frame = hidden(_G.UIParent)
        frame.ErrorFrame = hidden(frame)
        rawset(E, "StoreFrame", frame)
        rawset(E, "StoreConfirmationFrame", hidden(frame))
        rawset(E, "ServicesLogoutPopup", hidden(_G.UIParent))
        frame:SetScript("OnAttributeChanged", function(self, name, value)
            if name == "action" then storeAction(self, name, value) end
        end)
        frame:SetScript("OnShow", function(self) self:SetAttribute("isshown", true) end)
        frame:SetScript("OnHide", function(self) self:SetAttribute("isshown", false) end)
        frame:SetAttribute("isshown", false)
    end
    if late and st.installedFrom.StoreShowPreviews == "blizzard-ui" and rawget(E, "StoreFrame") then
        local preview, child = _G.ModelPreviewFrame, _G.StorePreviewFrame
        preview:Hide()
        local display = preview.Display
        local scene = _G.CreateFrame("ModelScene", nil, preview, "ModelSceneMixinTemplate")
        scene.CarouselLeftButton = _G.CreateFrame("Button", nil, scene)
        scene.CarouselRightButton = _G.CreateFrame("Button", nil, scene)
        display.ModelScene = scene
        display.CarouselText = preview:CreateFontString(nil, "ARTWORK", "GameFontNormalMed3")
        display.Name = preview:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
        child:SetParent(preview)
        child:Show()
        -- The harness dispatches visibility scripts only to the frame that changed.
        for _, event in ipairs({"OnShow", "OnHide"}) do
            local notify = E["StorePreviewFrame_"..event]
            child:SetScript(event, function() if preview:IsVisible() then notify() end end)
            preview:HookScript(event, function() if child:IsShown() then notify() end end)
        end
    end
    -- ItemRef must dispatch through the same handler registry and click hook an addon can modify.
    if late and st.installedFrom.SetItemRef == "blizzard-ui" then
        rawset(E, "LinkUtil", nil)
        rawset(E, "HandleModifiedItemClick", nil)
    end
    -- ColorManager builds a private palette before the client color overrides load.
    if late and client == "forever" and rawget(E, "ITEM_QUALITY_COLORS") and _G.ITEM_QUALITY_COLORS then
        rawset(E, "ITEM_QUALITY_COLORS", _G.ITEM_QUALITY_COLORS)
    end
    -- The census records the icon but omits the translation in Blizzard_TutorialEffects.xml.
    if late and st.installedFrom["TutorialDragButton.Show"] == "blizzard-ui" then
        local frame = _G.TutorialDragAnimationFrame
        if frame and (not rawget(frame, "Anim") or not rawget(frame.Anim, "Move")) then
            if not rawget(frame, "Anim") or not rawget(frame.Anim, "CreateAnimation") then
                frame.Anim = frame:CreateAnimationGroup()
            end
            frame.Anim:SetLooping("REPEAT")
            frame.Anim.Move = frame.Anim:CreateAnimation("Translation")
            frame.Anim.Move:SetOrder(1)
            frame.Anim.Move:SetDuration(2)
            frame.Anim.Move:SetEndDelay(1)
        end
        for _, cue in ipairs({_G.TutorialDragOriginFrame, _G.TutorialDragTargetFrame, frame}) do
            cue:SetSize(76,76)
            cue:Hide()
        end
    end
    -- Classic/StaticPopupSpecial.xml binds the captured children to the source mixin.
    if late and st.installedFrom["PlayerReportFrameMixin.OnLoad"] == "blizzard-ui" and _G.PlayerReportFrame then
        local frame = _G.PlayerReportFrame
        frame:Hide()
        _G.Mixin(frame, _G.PlayerReportFrameMixin)
        frame:OnLoad()
        frame:SetScript("OnShow", frame.OnShow)
        frame:SetScript("OnHide", frame.OnHide)
        frame.ReportButton:SetScript("OnClick", function() frame:ConfirmReport() end)
        frame.CancelButton:SetScript("OnClick", function() frame:CancelReport() end)
    end
    -- ChatConfigFrame asks the selected built-in frame to edit its subscriptions.
    -- Those frame methods normally come from the ChatFrame XML.
    if late and st.installedFrom.ToggleChatMessageGroup == "blizzard-ui" and _G.ChatFrameMixin and _G.GetChatWindowMessages then
        for i = 1, 10 do
            local frame = rawget(_G, "ChatFrame" .. i)
            if frame then
                frame.messageTypeList = frame.messageTypeList or { _G.GetChatWindowMessages(i) }
                for _, key in ipairs({ "AddMessageGroup", "RemoveMessageGroup", "ContainsMessageGroup" }) do
                    if not rawget(frame, key) and st.installedFrom["ChatFrameMixin." .. key] == "blizzard-ui" then
                        rawset(frame, key, _G.ChatFrameMixin[key])
                    end
                end
            end
        end
    end
    -- A census frame that has CallbackRegistryMixin (a ScrollBox of a Blizzard panel) is made without the XML OnLoad that sets its callback tables up:
    -- the first use sets them up, as the game's OnLoad has by then.
    local reg = rawget(_G, "CallbackRegistryMixin")
    if not late and type(reg) == "table" and type(reg.OnLoad) == "function" then
        local onLoad, wrapped = reg.OnLoad, {}
        for member, fn in pairs(reg) do
            if type(fn) == "function" and member ~= "OnLoad" and member ~= "GenerateCallbackEvents" then
                wrapped[fn] = function(self, ...)
                    if type(self) == "table" and rawget(self, "callbackTables") == nil then onLoad(self) end
                    return fn(self, ...)
                end
            end
        end
        -- Late mixins can inherit a wrapper instead of the source function.
        -- Only the inheritance generator needs the original identities.
        if env and env.inspectUISource then
            st.callbackOrigins = {}
            for fn,wrapper in pairs(wrapped) do st.callbackOrigins[wrapper] = fn end
        end
        -- Every installed table (a mixin built on CallbackRegistryMixin holds the same functions) gets the wrapped ones.
        for _, path in ipairs(installed) do
            local ns, member = path:match("^([^%.]+)%.(.+)$")
            local t = ns and rawget(_G, ns)
            if type(t) == "table" and wrapped[rawget(t, member)] then rawset(t, member, wrapped[rawget(t, member)]) end
        end
        for member, fn in pairs(reg) do if wrapped[fn] then reg[member] = wrapped[fn] end end
    end
    if late and client == "era" and st.clientHooks and st.clientHooks.QuestInfo_ShowGroupSize then
        -- QuestInfo wiring runs later. Record only callback slots confirmed by stock.
        local groupSize = rawget(E, "QuestInfo_ShowGroupSize")
        for _, name in ipairs({"QUEST_TEMPLATE_DETAIL", "QUEST_TEMPLATE_LOG", "QUEST_TEMPLATE_MAP_DETAILS"}) do
            local stock = rawget(E, name)
            if stock and stock.elements then
                for slot, callback in ipairs(stock.elements) do
                    if callback == groupSize then
                        st.clientHooks[name .. ".elements.#" .. slot] = true
                    end
                end
            end
        end
    end
    -- Keep choice mixins and confirmation callbacks private until their addon loads.
    local choice = rawget(E, "PlayerChoiceFrameMixin")
    if client == "forever" and type(choice) == "table" and type(choice.TryShow) == "function" then
        function st.publishPlayerChoiceMixin()
            for name in pairs(st.surface.playerChoice or { PlayerChoiceFrameMixin = true }) do
                local dialog = name:match("^StaticPopupDialogs%.(.+)$")
                local parent, key = dialog and StaticPopupDialogs or _G, dialog or name
                local value = rawget(dialog and dialogs or E, key)
                if not rawget(parent, key) and type(value) == "table" and not containsInert(value) then
                    rawset(parent, key, value)
                    for method, fn in pairs(value) do
                        if type(fn) == "function" and not isStub[fn] and fn ~= inertCall then
                            installedPath(name .. "." .. method)
                            markReviewedHook(name .. "." .. method, method, fn) -- inherited no-op callbacks count too
                        end
                    end
                end
            end
        end
    end
    if type(rawget(E, "GetLFGMode")) == "function" then st.stockLFGMode = E.GetLFGMode end
    if late then
        st.uiSource = st.uiSource or { folder = folder, client = client, installed = {} }
        st.managedFrames = index.managed
        -- Start window observers only when the selected TOC supplied the root
        -- definition and its stock OnLoad provider was installed. Partial source
        -- trees keep the ordinary event-only model.
        for _, def in ipairs(index.managed or {}) do
            if (def.name == "MailFrame" or def.name == "MerchantFrame") and st.installedFrom[def.managedMethod] == "blizzard-ui" then
                local function ensureHost()
                    local frame = rawget(_G, def.name)
                    if frame and frame:GetWidth() > 0 and frame:GetScript("OnEvent") then return frame end
                end
                if def.name == "MailFrame" then st.ensureMailHost = ensureHost
                else st.ensureMerchantHost = ensureHost end
            end
        end
        if st.installStartupWindowEvents then st.installStartupWindowEvents() end
        st.uiSource.late = { env = E, take = take, files = #index.files, loaded = report.loaded, skipped = report.skipped, installed = installed }
        return installed
    end
    st.stockEmpty = {} -- functions that Blizzard's own files leave empty: their empty answer is no assumption
    for _, names in pairs(emptyGlobals) do for name in pairs(names) do st.stockEmpty[name] = true end end
    st.uiSource = { env = E, folder = folder, client = client, files = #index.files, loaded = report.loaded, skipped = report.skipped, installed = installed }
    return installed
end

return M
