-- Coverage probe (#394): builds the newest offline fake client for one client and says how it answers each name the corpus
-- scan ranked. Run by tools/coverage.py:
--
--   luajit tools/coverage_probe.lua <era|forever> <names file>
--
-- The names file has one "category<TAB>name" line per name; the output one "category<TAB>name<TAB>class<TAB>source" line.
-- Classes: modeled (the fake client keeps state or behaves), measured (installed client data), defaulted (a chosen or
-- typed default), stub (answers nothing, or a chainable stub), missing (the fake client has no such name), catalog (event name only),
-- partial (some table methods are stubs).
local client, namesPath, loadfile = arg[1], arg[2], loadfile
-- Apply today's definitions to older merge bases, which tagged the shared empty function as modeled.
-- Inspect the original Lua function without running it. Compare the sole opcode
-- to RET0 for this LuaJIT build. Returning a parameter or nil is different.
local jitutil, upvalue = require("jit.util"), debug.getupvalue
local vmdef = arg[3] == "--below" and require("jit.vmdef")
local ret0 = jitutil.funcbc(function() end, 1) % 256
local function emptyBody(fn)
    if type(fn) ~= "function" then return false end
    local info = jitutil.funcinfo(fn)
    if info.source and info.source:match("tests/fake_uisource%.lua$") then
        for i = 1, info.upvalues do
            local name, value = upvalue(fn, i)
            if name == "inner" and type(value) == "function" then fn = value; info = jitutil.funcinfo(fn); break end
        end
    end
    return info.bytecodes == 2 and jitutil.funcbc(fn, 1) % 256 == ret0
end
local scope, info = setfenv, debug.getinfo
local H = select(5, dofile("tests/harness.lua")())
local surface = assert(H.clientSurface(client, "."))
local addons = { { name = "CoverageProbe", fields = { title = "CoverageProbe", version = "1" }, state = function() return true, true end } }
local st = H.stubClient({ client = surface, widgets = true, gameData = true, level8 = true, level9 = true, taint = true, addons = addons, uiSource = H.uiSourceDir(client),
    clock = { start = 1, precise = true, frameStep = H.FRAME_STEP } })
if arg[3] == "--ui-files" and st.uiSource then
    for _, phase in ipairs({ st.uiSource, st.uiSource.late }) do
        for _, id in ipairs(phase.loaded) do io.write("@ui\tloaded\t", id, "\n") end
        for id in pairs(phase.skipped) do io.write("@ui\tskipped\t", id, "\n") end
    end
end
local from = st.installedFrom or {}
local SOURCE_CLASS = { ["fake_windows.lua"] = "modeled", ["fake_scrolllist.lua"] = "modeled", ["fake_scrolldrag.lua"] = "modeled", ["fake_spellsearch.lua"] = "modeled", ["fake_chatconfig.lua"] = "modeled", ["fake_flowcontainer.lua"] = "modeled", ["fake_unitposition.lua"] = "modeled", ["fake_channelframe.lua"] = "modeled", ["fake_searchboxlist.lua"] = "modeled", ["fake_portraitframe.lua"] = "modeled", ["fake_widgetcontainer.lua"] = "modeled", ["fake_gameevent.lua"] = "modeled", ["fake_compact.lua"] = "modeled", ["fake_tracker.lua"] = "modeled", ["fake_nameplate.lua"] = "modeled", ["fake_castbar.lua"] = "modeled", ["fake_plateauras.lua"] = "modeled", ["fake_platehealth.lua"] = "modeled", ["fake_buffframe.lua"] = "modeled", ["fake_platedriver.lua"] = "modeled", ["fake_orbit.lua"] = "modeled", ["fake_modelscene.lua"] = "modeled", ["fake_scenecontrols.lua"] = "modeled", ["fake_stablemodel.lua"] = "modeled", ["fake_talentbutton.lua"] = "modeled", ["fake_talentframe.lua"] = "modeled", ["fake_talentedges.lua"] = "modeled", ["fake_actionbuttons.lua"] = "modeled", ["fake_animatedbars.lua"] = "modeled", ["fake_widgetbars.lua"] = "modeled", ["fake_vieweritem.lua"] = "modeled", ["fake_tradeframe.lua"] = "modeled", ["fake_bankbuttons.lua"] = "modeled", ["fake_equipmentmanager.lua"] = "modeled", ["fake_moneydisplay.lua"] = "modeled", ["fake_reputationframe.lua"] = "modeled", ["fake_friendbuttons.lua"] = "modeled", ["fake_multicast.lua"] = "modeled", ["fake_chatdelivery.lua"] = "modeled", ["fake_voicecontrols.lua"] = "modeled", ["fake_voiceactivity.lua"] = "modeled", ["fake_lfglisting.lua"] = "modeled", ["fake_partyframes.lua"] = "modeled", ["fake_compositor.lua"] = "modeled", ["fake_helptip.lua"] = "modeled", ["fake_glowemitter.lua"] = "modeled", ["fake_tooltipdata.lua"] = "modeled", ["fake_communityrows.lua"] = "modeled", ["fake_bagmanager.lua"] = "modeled", ["fake_worldpins.lua"] = "modeled", ["fake_colorquality.lua"] = "modeled", ["fake_iconselection.lua"] = "modeled", ["fake_pagedcontent.lua"] = "modeled", ["fake_resizelayout.lua"] = "modeled", ["fake_pingframes.lua"] = "modeled", ["fake_prompted.lua"] = "modeled", ["fake_unitactions.lua"] = "modeled", ["fake_trackingrows.lua"] = "modeled", ["fake_collectiongaps.lua"] = "modeled", ["fake_companionchoices.lua"] = "modeled", ["fake_clientpanels.lua"] = "modeled", ["fake_classpower.lua"] = "modeled", ["fake_diminishtray.lua"] = "modeled", ["fake_supertracked.lua"] = "modeled", ["fake_messagehistory.lua"] = "modeled", ["fake_canvascontrols.lua"] = "modeled", ["fake_accountsettings.lua"] = "modeled", ["fake_trackermodules.lua"] = "modeled", ["fake_channelcontrols.lua"] = "modeled", ["fake_gamedialog.lua"] = "modeled", ["fake_textsize.lua"] = "modeled", ["fake_devconsole.lua"] = "modeled", ["fake_reportframe.lua"] = "modeled", ["fake_lootcontrols.lua"] = "modeled", ["fake_socialtoast.lua"] = "modeled", ["fake_voicetest.lua"] = "modeled", ["fake_meterwindows.lua"] = "modeled", ["fake_metermenus.lua"] = "modeled", ["fake_quickkeys.lua"] = "modeled", ["fake_panelspells.lua"] = "modeled", ["fake_paneltransform.lua"] = "modeled", ["fake_rosterbuttons.lua"] = "modeled", ["fake_micromenu.lua"] = "modeled", ["fake_bagbar.lua"] = "modeled", ["fake_overridemenu.lua"] = "modeled", ["fake_uierrors.lua"] = "modeled", ["fake_quickjoin.lua"] = "modeled", ["fake_recentallies.lua"] = "modeled", ["fake_recruitfriend.lua"] = "modeled", ["fake_socialframe.lua"] = "modeled", ["fake_socialbnet.lua"] = "modeled", ["fake_socialignore.lua"] = "modeled", ["fake_socialraid.lua"] = "modeled", ["fake_communitylist.lua"] = "modeled", ["fake_communitiesframe.lua"] = "modeled", ["fake_communitymembers.lua"] = "modeled", ["fake_communitychat.lua"] = "modeled", ["fake_clubtickets.lua"] = "modeled", ["fake_clubsettings.lua"] = "modeled", ["fake_clublanguage.lua"] = "modeled", ["fake_guildutil.lua"] = "modeled", ["fake_guildnews.lua"] = "modeled", ["fake_guilddetails.lua"] = "modeled", ["fake_guildpreferences.lua"] = "modeled", ["fake_guildcontrol.lua"] = "modeled", ["fake_guildstatus.lua"] = "modeled", ["fake_guildrename.lua"] = "modeled", ["fake_guildachievements.lua"] = "modeled", ["fake_interactionmanager.lua"] = "modeled", ["fake_guildbank.lua"] = "modeled", ["fake_tutorials.lua"] = "modeled", ["fake_queuecontrols.lua"] = "modeled", ["fake_rewardrows.lua"] = "modeled", ["fake_statrows.lua"] = "modeled", ["fake_reprows.lua"] = "modeled", ["fake_icons.lua"] = "modeled", ["fake_platepreview.lua"] = "modeled", ["fake_editsystem.lua"] = "modeled", ["fake_editdialogs.lua"] = "modeled", ["fake_loadsystem.lua"] = "modeled", ["fake_timecontrols.lua"] = "modeled", ["fake_speechcommands.lua"] = "modeled", ["fake_combataudio.lua"] = "modeled", ["fake_privateaurasettings.lua"] = "modeled", ["fake_groupmap.lua"] = "modeled", ["fake_raidmanager.lua"] = "modeled", ["fake_dropdowncontrols.lua"] = "modeled", ["fake_modelpreview.lua"] = "modeled", ["fake_audioalerts.lua"] = "modeled", ["fake_playercontrols.lua"] = "modeled", ["fake_coolcontrols.lua"] = "modeled", ["fake_bagcontrols.lua"] = "modeled", ["fake_statcontrols.lua"] = "modeled", ["fake_viewercontrols.lua"] = "modeled", ["fake_capstonecontrols.lua"] = "modeled", ["fake_smartcontrols.lua"] = "modeled", ["fake_editsystems.lua"] = "modeled", ["fake_viewerlayout.lua"] = "modeled", ["fake_bookcontrols.lua"] = "modeled", ["fake_tipcontrols.lua"] = "modeled", ["fake_tutorialbase.lua"] = "modeled", ["fake_tutorialtalents.lua"] = "modeled", ["fake_tutorialprofessions.lua"] = "modeled", ["fake_consolecontrols.lua"] = "modeled", ["fake_tutorialbags.lua"] = "modeled", ["fake_padtarget.lua"] = "modeled", ["fake_gamepadmode.lua"] = "modeled", ["fake_headercontrols.lua"] = "modeled", ["fake_barcontrols.lua"] = "modeled", ["fake_gossipcontrols.lua"] = "modeled", ["fake_friendcontrols.lua"] = "modeled", ["fake_navigationcontrols.lua"] = "modeled", ["fake_keycontrols.lua"] = "modeled", ["fake_trackingbars.lua"] = "modeled", ["fake_chatcontrols.lua"] = "modeled", ["fake_speechcontrols.lua"] = "modeled", ["fake_itemcontrols.lua"] = "modeled", ["fake_addoncontrols.lua"] = "modeled", ["fake_petbar.lua"] = "modeled", ["fake_settingsnavigation.lua"] = "modeled", ["fake_spinnercontrols.lua"] = "modeled", ["fake_chatdock.lua"] = "modeled", ["fake_compactcontrols.lua"] = "modeled", ["fake_merchantcontrols.lua"] = "modeled", ["fake_panelhelpers.lua"] = "modeled", ["fake_interfacecontrols.lua"] = "modeled", ["fake_settingsinputs.lua"] = "modeled", ["fake_editframecontrols.lua"] = "modeled", ["fake_targetcontrols.lua"] = "modeled", ["fake_padbars.lua"] = "modeled", ["fake_padbuttons.lua"] = "modeled", ["fake_padflyouts.lua"] = "modeled", ["fake_vignettepins.lua"] = "modeled", ["fake_mapregions.lua"] = "modeled", ["fake_mapunits.lua"] = "modeled", ["fake_mapquests.lua"] = "modeled", ["fake_worldmapcontrols.lua"] = "modeled", ["fake_visualalerts.lua"] = "modeled", ["fake_panelcontrols.lua"] = "modeled", ["fake_containerframes.lua"] = "modeled", ["fake_unitpopupshared.lua"] = "modeled", ["fake_settingsmodel.lua"] = "modeled", ["fake_settingsregistrar.lua"] = "modeled", ["fake_combatlogutil.lua"] = "modeled", ["fake_dialogactions.lua"] = "modeled", ["fake_targetbars.lua"] = "modeled", ["fake_actionedit.lua"] = "modeled", ["fake_itemdialogs.lua"] = "modeled", ["fake_socialdialogs.lua"] = "modeled", ["fake_talentdisplay.lua"] = "modeled", ["fake_lfgbrowse.lua"] = "modeled", ["fake_menucallbacks.lua"] = "modeled", ["fake_unitindicators.lua"] = "modeled", ["fake_listviewextent.lua"] = "modeled", ["fake_canvasdetail.lua"] = "modeled", ["fake_widgetactions.lua"] = "modeled", ["fake_slicebuttons.lua"] = "modeled", ["fake_popupdifficulty.lua"] = "modeled", ["fake_widgetrows.lua"] = "modeled", ["fake_popupsocial.lua"] = "modeled", ["fake_popuploot.lua"] = "modeled", ["fake_bnetfriends.lua"] = "modeled", ["fake_channelactions.lua"] = "modeled", ["fake_questdetails.lua"] = "modeled", ["fake_accessibility.lua"] = "modeled", ["fake_stockindicators.lua"] = "modeled", ["fake_socialcommands.lua"] = "modeled", ["fake_poibutton.lua"] = "modeled",
    ["fake_controls.lua"] = "modeled", ["fake_compartment.lua"] = "modeled", ["fake_settingspanel.lua"] = "modeled", ["fake_grid.lua"] = "modeled", ["fake_status.lua"] = "modeled", ["fake_powerbar.lua"] = "modeled", ["fake_questframe.lua"] = "modeled", ["fake_questinfo.lua"] = "modeled", ["fake_questlog.lua"] = "modeled", ["fake_maptracking.lua"] = "modeled", ["fake_areapins.lua"] = "modeled", ["fake_mapfilters.lua"] = "modeled", ["fake_dropdownbutton.lua"] = "modeled", ["fake_worldquest.lua"] = "modeled", ["fake_scrollcontroller.lua"] = "modeled", ["fake_scrollbar.lua"] = "modeled", ["fake_scrollselection.lua"] = "modeled", ["fake_eventframe.lua"] = "modeled", ["fake_eventbutton.lua"] = "modeled", ["fake_eventedit.lua"] = "modeled", ["fake_scrollview.lua"] = "modeled", ["fake_mapscroll.lua"] = "modeled", ["fake_paperdoll.lua"] = "modeled", ["fake_mail.lua"] = "modeled", ["fake_lootframe.lua"] = "modeled", ["fake_textspan.lua"] = "modeled", ["fake_shared_utils.lua"] = "modeled",
    ["fake_unit_popup.lua"] = "modeled", ["fake_chat.lua"] = "modeled", ["fake_alerts.lua"] = "modeled", ["fake_popup.lua"] = "modeled", ["fake_defaults.lua"] = "defaulted", ["fake_blizzard.lua"] = "modeled", ["fake_final.lua"] = "modeled", ["character-state"] = "modeled", harvest = "measured", ["fake_defaults.lua (behavior)"] = "modeled", ["fake_encoding.lua"] = "modeled", ["fake_typed.lua"] = "defaulted", ["fake_typed.lua (nothing)"] = "defaulted", ["blizzard-ui"] = "modeled",
    census = "measured", ["item-database"] = "measured", ["events-list"] = "measured", ["capi-state"] = "modeled", ["census-data"] = "modeled", ["measured-values"] = "measured", ["fake_recorded.lua"] = "measured",
    addons = "modeled" } -- level 7: an addon's own code answers it
-- A source ending in "(nothing)" is a function the fake client answers with nothing on purpose; it counts as defaulted whatever its file.
local function sourceClass(src)
    if type(src) == "string" and src:sub(-9) == "(nothing)" then return "defaulted" end
    return SOURCE_CLASS[src]   -- nil for a tag nobody classified: the callers say "unknown", never "modeled"
end
local lookup
-- Only confirmed extension points can coexist with working methods without
-- making the table partial. Other empty bodies include load-on-demand stubs.
local function extension(path)
    return (st.clientHooks and st.clientHooks[path]) or path == "SelectableButtonMixin.OnSelected"
        or path == "AddonDialogMixin.OnLoad" -- overridden only on the login screen
        or (client == "era" and path == "ChatFrameUtil.GetNewcomerChatTarget")
        or (client == "forever" and path == "ChatFrameMixin.PlayerLevelChanged")
end
-- Template arrays can retain another path's generated function. Its
-- closure still reports calls under the original name.
local generatedName = {}
for name, fn in pairs(st.generated) do
    if type(fn) == "function" then generatedName[fn] = name end
end
-- Compare the two known direct failures with the same file in isolation.
-- Do not infer a stock defect from an arbitrary missing harness dependency.
local function stockSceneError(path, missing)
    if missing ~= "ModelSceneControlButtonMixin.OnLoad" or from[path] ~= "blizzard-ui" then return false end
    local owner = path:match("^([^.]+)%.OnLoad$")
    if owner ~= "ModelSceneResetButtonMixin" and owner ~= "ModelScenelRotateButtonMixin" then return false end
    local fn = lookup(path)
    local file = H.uiSourceDir(client) .. "/Interface/AddOns/Blizzard_SharedXML/ModelSceneControlFrame.lua"
    if info(fn, "S").source ~= "@" .. file then return false end
    local stock = { CreateFromMixins = CreateFromMixins }
    scope(assert(loadfile(file)), stock)()
    if stock.ModelSceneControlButtonMixin.OnLoad ~= nil then return false end
    local ok, err = pcall(stock[owner].OnLoad, {})
    if ok or not tostring(err):find("attempt to call field 'OnLoad' (a nil value)", 1, true) then return false end
    local success, actual = pcall(fn, {})
    return not success and actual == err
end
local function fnClass(path)
    local missing = st.missingDependencies and st.missingDependencies[path]
    if missing then
        if stockSceneError(path, missing) then return "defaulted", "verified stock error: " .. missing end
        return "defaulted", "missing dependency: " .. missing
    end
    local src = from[path]
    local fn = lookup(path)
    local original = generatedName[fn] or (st.generated[path] == fn and path)
    if original and original ~= path then return "stub", "census name via " .. original end
    if not src and original then
        -- Explicit recording mocks do not install a provider in this environment.
        return "stub", "census name"
    end
    -- Every modeled provider must pass the same empty-body check, including
    -- new modules. A second provider list let empty alert hooks count as behavior.
    if not src or SOURCE_CLASS[src] == "modeled" then
        if emptyBody(st.emptyHooks and st.emptyHooks[fn] or fn) then
            if extension(path) then return "defaulted", "client hook (nothing)" end
            return "defaulted", (src or "harness") .. " (nothing)"
        end
    end
    local parent = st.inheritedFrom and st.inheritedFrom[path]
    if src and parent then return sourceClass(src) or "unknown", src .. " via " .. parent end
    if src then return sourceClass(src) or "unknown", src == "blizzard-ui" and "Blizzard UI Lua" or src end
    return "modeled", "harness"
end
function lookup(path)
    local v = _G
    for part in path:gmatch("[^%.]+") do
        if type(v) ~= "table" then return nil end
        v = v[tonumber(part:match("^#(%-?%d+)$")) or part]
    end
    return v
end

-- Script handlers the fake client runs by itself (the others run only when a test calls them).
local FIRED = { OnEvent = true, OnUpdate = true, OnShow = true, OnHide = true, OnLoad = true, OnClick = true, OnAttributeChanged = true,
    OnSizeChanged = false }
local LIFECYCLE = { ADDON_LOADED = true, VARIABLES_LOADED = true, PLAYER_LOGIN = true, PLAYER_ENTERING_WORLD = true, SPELLS_CHANGED = true,
    PLAYER_LEAVING_WORLD = true, ADDONS_UNLOADING = true, PLAYER_LOGOUT = true }
local eventList = assert(H.eventList(client), "missing event catalog for " .. client)
local templates = surface.templates8 or surface.templates or {}

local classify = {}
function classify.api(name) if type(rawget(_G, name)) ~= "function" then return "missing", "" end; return fnClass(name) end
function classify.cApi(name)
    if type(lookup(name)) ~= "function" then return "missing", "" end
    return fnClass(name)
end
function classify.tableMethods(name)
    local owner = name:match("^(.+)%.[^.]+$")
    if surface.playerChoice and surface.playerChoice[owner] and st.loadPlayerChoiceUI then
        st.loadPlayerChoiceUI()
    end
    return classify.cApi(name)
end
-- A hooksecurefunc target needs the global function to exist; what it answers does not matter to the hook.
function classify.hooks(name)
    if st.forbiddenHooks and st.forbiddenHooks[name] then return "missing", "SecureHooksAllowed=false" end
    local owner, key = name:match("^([^.]+)%.([^.]+)$")
    local t = _G
    if owner then t = rawget(_G, owner) end
    if type(t) == "table" and type(rawget(t, key or name)) == "function" then
        return "modeled", "exists for hooksecurefunc"
    end
    return "missing", ""
end
function classify.widgetMethods(name)
    local class = H.memberClass(st.frames, name)
    if H.state9 and H.state9.idleClass and H.state9.idleClass(st.frames, name) then return class, "CTProbe W23 idle widget" end
    local spec = st.frames.state9 and st.frames.state9[name]
    -- Older harnesses count every generic action. Check for an independent implementation.
    if class == "modeled" and spec and spec[1] == "a" and name ~= "Clear" then
        class = H.memberClass(setmetatable({ state9 = {} }, { __index = st.frames }), name)
    end
    if class == "defaulted" and spec and spec[1] == "a" then
        return class, #st.frames.returns[name] == 0 and "widget action (nothing)" or "widget action (typed)"
    end
    return class, "widget"
end
function classify.frames(name)
    local raw = rawget(_G, name)
    if raw ~= nil then
        if from[name] then return sourceClass(from[name]) or "unknown", from[name] end
        return "modeled", "harness"
    end
    -- The previous chat window is nil until selected, and after clearing it.
    if name == "LAST_ACTIVE_CHAT_EDIT_BOX" and from["ChatFrameUtil.SetLastActiveWindow"] == "fake_chat.lua"
        and from["ChatFrameUtil.GetLastActiveWindow"] == "fake_chat.lua" then return "modeled", "fake_chat.lua" end
    if lookup(name) ~= nil then return "measured", "census frame" end
    if name == "PlayerChoiceFrame" and st.loadPlayerChoiceUI then
        st.loadPlayerChoiceUI()
        if rawget(_G, name) then return "modeled", "after Blizzard_PlayerChoice loads" end
    end
    return "missing", ""
end
-- Tables the fake client models as addons use them (an addon adds its own entries; the harness runs them).
local MODELED_TABLES = { SlashCmdList = true, StaticPopupDialogs = true, UISpecialFrames = true }
function classify.tables(name)
    if MODELED_TABLES[name] then return "modeled", "harness" end
    local v = rawget(_G, name)
    if type(v) ~= "table" then return v == nil and "missing" or "measured", "" end
    local stubs, fns, real, modeled, defaults, hooks = 0, 0, 0, 0, 0, 0
    for k, f in pairs(v) do
        if type(f) == "function" then
            local path = name .. "." .. k
            fns = fns + 1
            if st.generated[path] == f then stubs = stubs + 1 end
            if from[path] == "blizzard-ui" then real = real + 1 end
            -- Use the same provenance as the callable inventory. Hand-built harness
            -- methods often have no installedFrom tag and are not measurements.
            local cls, origin = fnClass(path)
            if cls == "modeled" then modeled = modeled + 1 end
            if origin == "client hook (nothing)" then hooks = hooks + 1
            elseif cls == "defaulted" then defaults = defaults + 1 end
        end
    end
    if fns > 0 and stubs == fns then return "stub", "census table, methods answer nothing" end
    if stubs > 0 then return "partial", "census table, some methods answer nothing" end
    if defaults > 0 then return "partial", "census table, some methods return defaults" end
    -- An empty client extension point implements the table interface. It never
    -- counts as a substantive call or makes an all-empty table substantive.
    if hooks > 0 and hooks == fns then return "defaulted", "client hooks (nothing)" end
    if from[name] then return sourceClass(from[name]) or "unknown", from[name] end
    if fns > 0 and modeled + hooks == fns then return "modeled", real == fns and "Blizzard UI Lua" or "modeled methods" end
    return "measured", "census table"
end
local function present(name) return lookup(name) ~= nil and "measured" or "missing", "census" end
classify.values, classify.strings = present, present
function classify.enums(name) return (type(_G.Enum) == "table" and _G.Enum[name] ~= nil) and "measured" or "missing", "census" end
function classify.templates(name)
    local blocked = H.FORBIDDEN_TEMPLATES and H.FORBIDDEN_TEMPLATES[client]
    if blocked and blocked[name] and H.FORBIDDEN_TEMPLATE_BUILD then
        local ok,err = pcall(CreateFrame,"Frame",nil,UIParent,name)
        if ok or err ~= "CreateFrame(): Cannot create a forbidden frame from a tainted context." then
            return "unknown", "unexpected CreateFrame result"
        end
        local build = H.FORBIDDEN_TEMPLATE_BUILD[client]
        return surface.build == build and "measured" or "modeled", "CreateFrame forbidden (CTProbe "..build..")"
    end
    if templates[name] then return "modeled", "templates.json" end
    local overlay = st.frames and st.frames.templates8 and st.frames.templates8[name]
    if overlay and overlay == st.frames.customAuraTemplate then return "modeled", "fake_aura_container.lua" end
    if overlay then return "modeled", overlay.intrinsic and "UI source (intrinsic)" or "UI source XML" end
    if surface.game and surface.game.templateNames and surface.game.templateNames[name] then return "stub", "name only" end
    return "missing", ""
end
function classify.scripts(name) return FIRED[name] and "modeled" or "stub", FIRED[name] and "fired by the fake client" or "a test runs it" end
function classify.events(name)
    if eventList[name] == nil then return "missing", "" end
    if LIFECYCLE[name] then return "modeled", "load or logout sequence" end
    return "catalog", "event name only"
end
local LUA = {
    ["format positional %n$"] = function() return pcall(string.format, "%2$s %1$s", "a", "b") end,
    debugstack = function() return type(rawget(_G, "debugstack")) == "function" end,
    ["getfenv/setfenv"] = function() return type(getfenv) == "function" end,
    loadstring = function() return type(loadstring) == "function" end,
    securecall = function() return type(rawget(_G, "securecall")) == "function" end,
    hooksecurefunc = function() return type(rawget(_G, "hooksecurefunc")) == "function" end,
    coroutine = function() return type(coroutine) == "table" end,
    ["goto"] = function() return false end, -- a keyword the client's Lua 5.1 rejects (tools/lua51_check.lua): the runner fails a plan that uses it
}
function classify.lua(name)
    local probe = LUA[name]
    if not probe then return "unknown", "" end
    return probe() and "modeled" or "missing", "Lua"
end

-- Replay only the fixed development probe. Saved variables never cross into Lua.
if namesPath == "--inventory" then
    local ns = { say = function() end }
    assert(loadfile("CheckThat/Model/Json.lua"))("CheckThat", ns)
    assert(loadfile("tools/ctprobe/CTProbe/Inventory.lua"))("CTProbe", ns)
    _G.CTProbeDB = {}
    ns.inventory("")
    local _, err = st.advance(10)
    assert(not err, err)
    local scan = assert(CTProbeDB.inventory[surface.build], "inventory build mismatch or unfinished scan")
    assert(scan.complete and scan.checked == scan.total)
    local results = {}
    for path, row in pairs(scan.calls) do
        local member = path:match("^Frame%.(.+)$")
        local class, source
        if member then class, source = classify.widgetMethods(member)
        else class, source = classify.cApi(path) end
        local value = row.error and "error" or row.missing and "missing"
        if not value then row.n = nil; value = row end
        results[path] = { value = value, class = class, source = source or "" }
    end
    io.write(ns.Json.Encode({ build = scan.build, interface = scan.interface, calls = results }), "\n")
    return
end

-- What Blizzard's function rests on (#1131): each answer of ours that its code, or Blizzard's code below it, can reach. The walk reads the
-- names in the code. It pairs a table of functions with every name, so it can list too much. "Frame.Name" is a widget method. "?Name" is a
-- call the walk cannot follow: a method of an unknown object, a function argument, or a namespace this client does not have.
local function unwrap(fn) -- fake_uisource.lua wraps some of Blizzard's functions in a guard
    if (jitutil.funcinfo(fn).source or ""):match("tests/fake_uisource%.lua$") then
        for i = 1, jitutil.funcinfo(fn).upvalues do
            local name, value = upvalue(fn, i)
            if name == "inner" and type(value) == "function" then return value end
        end
    end
    return fn
end
local function origin(fn)
    local about = jitutil.funcinfo(fn)
    return about.addr and "lua" or about.source:find("/Interface/AddOns/", 1, true) and "blizzard" or "ours"
end
local widgetMethods, objectMethods, tableNames, functionNames = {}, {}, {}, {}
local function sorted(t)
    local keys = {}
    for key in pairs(t) do if type(key) == "string" then keys[#keys + 1] = key end end
    table.sort(keys, function(a, b)
        local x, y = a:find("Mixin$") ~= nil, b:find("Mixin$") ~= nil
        if x ~= y then return x end
        return a < b
    end)
    return keys
end
if vmdef then -- one fixed name for each function and table, whatever order Lua iterates in
    for _, methods in pairs(surface.widgets) do for key in pairs(methods) do widgetMethods[key] = true end end
    local names = sorted(_G)
    for _, name in ipairs(names) do
        local value = rawget(_G, name)
        if type(value) == "function" then functionNames[unwrap(value)] = functionNames[unwrap(value)] or name end
    end
    for _, name in ipairs(names) do
        local value = rawget(_G, name)
        if type(value) == "table" and value ~= _G then
            tableNames[value] = tableNames[value] or name
            for _, key in ipairs(sorted(value)) do
                local fn = rawget(value, key)
                if type(fn) == "function" then
                    if name:find("Mixin$") then objectMethods[key] = true end
                    if not widgetMethods[key] then functionNames[unwrap(fn)] = functionNames[unwrap(fn)] or name .. "." .. key end
                end
            end
        end
    end
end

-- Name each call of the code that does not reach a function under a fixed name: unknown(name). known: the values of the locals it holds.
local function calls(code, known, unknown)
    local function op(ins) return (vmdef.bcnames:sub(ins % 256 * 6 + 1, ins % 256 * 6 + 6):gsub("%s", "")) end
    local function field(ins, shift, size) return math.floor(ins / 2 ^ shift) % 2 ^ size end
    local function writer(pc, slot)
        for at = pc - 1, 1, -1 do
            local ins, mode = jitutil.funcbc(code, at)
            ins = ins % 2 ^ 32
            if mode % 8 == 1 and field(ins, 8, 8) == slot then return op(ins), ins, at end
            if op(ins):find("^CALL") and field(ins, 8, 8) <= slot then return "CALL" end
        end
    end
    -- What a slot holds: the instruction that wrote it, its value (for TGETS the slot of the object), its name and its place.
    local function read(pc, slot)
        local kind, ins, at = writer(pc, slot)
        if kind == "GGET" then
            local name = jitutil.funck(code, -field(ins, 16, 16) - 1)
            return kind, rawget(_G, name), name, at
        elseif kind == "UGET" then
            local name = jitutil.funcuvname(code, field(ins, 16, 16))
            return kind, known[name], name, at
        elseif kind == "TGETS" then return kind, field(ins, 24, 8), jitutil.funck(code, -field(ins, 16, 8) - 1), at end
        return kind
    end
    for pc = 1, jitutil.funcinfo(code).bytecodes - 1 do
        local ins = jitutil.funcbc(code, pc) % 2 ^ 32
        if op(ins):find("^CALL") then
            local kind, value, name, at = read(pc, field(ins, 8, 8))
            if kind == "TGETS" then
                local owner, object, where = read(at, value)
                local fixed = owner == "GGET" or owner == "UGET"
                local ok, fn = pcall(function() return object[name] end)
                if fixed and not (ok and type(fn) == "function") then unknown(where .. "." .. name)
                elseif not fixed and not widgetMethods[name] and not string[name] then unknown(name) end
            elseif kind == "GGET" or kind == "UGET" then
                if type(value) ~= "function" then unknown(name) end
            elseif kind ~= "FNEW" then unknown("call") end
        end
    end
end

local function below(path)
    local seen, found, ours, strings, tables, held, queue = {}, {}, {}, {}, {}, {}, { unwrap(lookup(path)) }
    -- A shared function has many names. Keep the first in sorted order that this code can reach.
    local function visit(fn, name)
        fn = unwrap(fn)
        local owner = origin(fn)
        if owner == "blizzard" then queue[#queue + 1] = fn
        elseif owner == "ours" then ours[fn] = ours[fn] or {}; if name then ours[fn][name] = true end end
    end
    local function unknown(name) found["?" .. name] = true end
    local function read(code, known)
        calls(code, known, unknown)
        for i = 1, math.huge do
            local value = jitutil.funck(code, -i)
            if value == nil then return end
            if type(value) == "string" then strings[value] = true elseif type(value) == "proto" then read(value, known) end
        end
    end
    while #queue > 0 do
        while #queue > 0 do
            local fn = table.remove(queue)
            if not seen[fn] then
                seen[fn] = true
                local known = {}
                for i = 1, jitutil.funcinfo(fn).upvalues do
                    local name, value = upvalue(fn, i)
                    known[name] = value
                    if type(value) == "function" then visit(value)
                    elseif type(value) == "table" then if tableNames[value] then tables[tableNames[value]] = value else held[value] = true end end
                end
                read(fn, known)
            end
        end
        for text in pairs(strings) do
            local value = text ~= "_G" and rawget(_G, text)
            if value == nil and text:find("^C_%u%w+$") then unknown(text) end
            if type(value) == "function" then visit(value, text) elseif type(value) == "table" then tables[text] = value end
            if widgetMethods[text] then found["Frame." .. text] = true elseif objectMethods[text] and type(value) ~= "function" then unknown(text) end
        end
        for value in pairs(held) do -- a wrapped namespace has no global name: take each namespace that has the method
            for key in pairs(strings) do
                local ok, fn = pcall(function() return value[key] end)
                if ok and type(fn) == "function" then
                    for space, methods in pairs(surface.namespaces) do if methods[key] then tables[space] = rawget(_G, space) end end
                end
            end
        end
        for owner, value in pairs(tables) do
            for key, fn in pairs(value) do
                if type(fn) == "function" and strings[key] and not widgetMethods[key] then visit(fn, owner .. "." .. key) end
            end
        end
        for i = #queue, 1, -1 do if seen[queue[i]] then table.remove(queue, i) end end
    end
    for fn, names in pairs(ours) do found[sorted(names)[1] or functionNames[fn] or "?local"] = true end
    return table.concat(sorted(found), " ")
end

for line in io.lines(namesPath) do
    local cat, name = line:match("^([^\t]+)\t(.+)$")
    if cat and arg[3] == "--below" then
        local fn = cat ~= "widgetMethods" and lookup(name)
        if type(fn) == "function" then
            local owner = origin(unwrap(fn))
            io.write("@below\t", name, "\t", owner, "\t", owner == "blizzard" and below(name) or "", "\n")
        end
    elseif cat then
        local fn = classify[cat]
        local class, source = "unknown", ""
        if fn then
            local ok, a, b = pcall(fn, name)
            if ok then class, source = a, b or "" else class, source = "error", tostring(a):gsub("[\t\n]", " ") end
        end
        io.write(cat, "\t", name, "\t", class, "\t", source, "\n")
    end
end
