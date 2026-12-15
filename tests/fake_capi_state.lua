-- Offline level 9 (feat/bar-capi, second file): C_* functions that keep a list or a flag a test can fill (st.capi.set / ctx.state), or that
-- read the character state (tests/fake_character.lua) and the harvested maps. Every area is empty or off by default, as for an idle character.
-- return function(env) -> defs; env.capiSources[path] = "capi-state" (modeled). Areas it adds to st.capi.set:
--   mounts, equipmentSets, lossOfControl, lootHistory, engravings, keystone, challenge, azerite, scenario, scriptedAnimations, uiWidgets, genericWidgetDisplay, bnet, areas, mapGroups, tracking,
--   toyBox, restrictions, secrets, flags, overlays, summons, petSpells, zonePvP, editMode, garrison, calendar, worldTimers
-- Calls that change the game (pick up, use, abandon, slot a keystone, whisper) change the state and queue the events the game fires; the
-- queue is delivered at the start of the next frame, like the item events (st.beforeAdvance).
local unpack = unpack or table.unpack
return function(env)
    local st, client = env.st, env.client
    local capi = st.capi
    local d, src = {}, env.capiSources or {}
    env.capiSources = src
    local S = capi.get()
    local function def(path, fn) d[path] = fn; src[path] = "capi-state" end
    if client == "forever" then
        st.frameVisibility = {}
        def("C_FrameManager.GetFrameVisibilityState", function(kind) return st.frameVisibility[kind] == true end)
    end
    local function copy(t) if type(t) ~= "table" then return t end; local c = {}; for k, v in pairs(t) do c[k] = copy(v) end; return c end
    local function nonnegativeInteger(n) return type(n) == "number" and n >= 0 and n % 1 == 0 end
    local function checkedList(rows, check, message)
        if type(rows) ~= "table" then error(message, 0) end
        local count = 0
        for i, row in pairs(rows) do
            if not nonnegativeInteger(i) or i < 1 or i > #rows or not check(row) then
                error(message, 0)
            end
            count = count + 1
        end
        if count ~= #rows then error(message, 0) end
    end
    local function sameValue(a, b)
        if a == b then return true end
        if type(a) ~= "table" or type(b) ~= "table" then return false end
        for k, value in pairs(a) do if not sameValue(value, b[k]) then return false end end
        for k in pairs(b) do if a[k] == nil then return false end end
        return true
    end
    local function C() local c = st.character; return c and c.state and c.state() or nil end
    local function now() local f = rawget(_G, "GetTime"); return type(f) == "function" and f() or 0 end
    local function global(path)
        local ns, member = path:match("^([^.]+)%.(.+)$")
        if ns then local t = rawget(_G, ns); return type(t) == "table" and t[member] or nil end
        return rawget(_G, path)
    end
    -- Events a call fires: delivered before the next frame, after the item events.
    S.queue = S.queue or {}
    local function fire(name, ...) local e = { name, ... }; e.n = select("#", ...) + 1; S.queue[#S.queue + 1] = e end
    -- Events marked synchronous in the client documentation run before the call returns.
    local function event(name, ...)
        if not st.fireEvent then return end
        local n, err = st.fireEvent(name, ...)
        if not n then error(err, 0) end
    end
    local function deliver()
        local q = S.queue
        if #q == 0 then return end
        S.queue = {}
        local f = st.fireEvent
        if not f then return end
        for _, e in ipairs(q) do
            local n, err = f(e[1], unpack(e, 2, e.n))
            if not n then return err end
        end
    end
    local prevAdvance = st.beforeAdvance
    st.beforeAdvance = function(...)
        local err = prevAdvance and prevAdvance(...)
        return deliver() or err
    end
    -- An area: a list or a table the test fills; the setter keeps a copy and answers the events it fires.
    local function area(name, ev, default)
        S[name] = copy(default)
        capi.areas[name] = function(v)
            S[name] = v == false and copy(default) or copy(v)
            return ev and { { ev, n = 1 } } or {}
        end
    end
    -- Both pins document the open notification. Only Forever exposes the map API.
    capi.areas.adventureMap = function(v)
        if client == "era" then
            if v ~= false and (type(v) ~= "table" or not nonnegativeInteger(v.followerTypeID)) then
                error("adventureMap needs a numeric followerTypeID or false", 0)
            end
        else
            S.adventureMap = v and copy(v) or nil
        end
        if v and v.followerTypeID then return { { "ADVENTURE_MAP_OPEN", v.followerTypeID, n = 2 } } end
    end
    if client == "forever" then
        capi.areas.clientScene = function(kind)
            local types = _G.Enum.ClientSceneType
            if kind ~= false and kind ~= types.DefaultSceneType and kind ~= types.MinigameSceneType then
                error("clientScene needs an Enum.ClientSceneType or false", 0)
            end
            if kind == S.clientScene then return end
            local events = {}
            if S.clientScene then events[1] = { "CLIENT_SCENE_CLOSED", n = 1 } end
            S.clientScene = kind
            if kind then events[#events+1] = { "CLIENT_SCENE_OPENED", kind, n = 2 } end
            return events
        end
        def("C_ClientScene.IsSceneTypeActive", function(kind)
            return S.clientScene ~= nil and S.clientScene ~= false and S.clientScene == kind
        end)
        -- AdventureMapDocumentation, AM_QuestOfferDataProvider and AM_QuestChoiceDataProvider.
        -- Share the giver with GetQuestInfo and StartQuest so acceptance removes the offer.
        local function offers(zone, index)
            local giver = (C() or {}).questgiver
            local n = 0
            for _, q in ipairs(giver and giver.available or {}) do
                if q.adventure and (q.zoneChoice == true) == zone then
                    n = n + 1
                    if index == n then return q end
                end
            end
            if not index then
                if not giver and st.onChosen then st.onChosen(zone and "C_AdventureMap.GetNumZoneChoices" or "C_AdventureMap.GetNumQuestOffers") end
                return n
            end
        end
        def("C_AdventureMap.GetNumQuestOffers", function() return offers(false) end)
        def("C_AdventureMap.GetNumZoneChoices", function() return offers(true) end)
        def("C_AdventureMap.GetQuestOfferInfo", function(index)
            local q = offers(false, index or 0)
            if q then
                return q.id, q.isTrivial == true, q.frequency, q.isLegendary == true, q.title, q.description,
                    q.normalizedX, q.normalizedY, q.insetIndex
            end
        end)
        def("C_AdventureMap.GetZoneChoiceInfo", function(index)
            local q = offers(true, index or 0)
            if q then return q.id, q.textureKit, q.name, q.zoneDescription, q.normalizedX, q.normalizedY end
        end)
        def("C_AdventureMap.GetQuestPortraitInfo", function(id)
            local giver = (C() or {}).questgiver
            for _, q in ipairs(giver and giver.available or {}) do
                if q.adventure and q.id == id and q.portraitInfo then return copy(q.portraitInfo) end
            end
        end)
        -- Blizzard_AdventureMap and Blizzard_AdventureMapInset enumerate insets and tiles from 1.
        local function insets() return S.adventureMap and S.adventureMap.insets or {} end
        def("C_AdventureMap.GetMapID", function() return (S.adventureMap or {}).mapID end)
        def("C_AdventureMap.GetAdventureMapTextureKit", function() return (S.adventureMap or {}).textureKit end)
        def("C_AdventureMap.GetNumMapInsets", function()
            if not S.adventureMap and st.onChosen then st.onChosen("C_AdventureMap.GetNumMapInsets") end
            return #insets()
        end)
        def("C_AdventureMap.GetMapInsetInfo", function(i)
            local r = insets()[i]
            if r then return r.mapID, r.title, r.description, r.collapsedIcon, r.areaTableID, #(r.detailTiles or {}), r.normalizedX, r.normalizedY end
        end)
        def("C_AdventureMap.GetMapInsetDetailTileInfo", function(i, j)
            local r = insets()[i]
            if r and r.detailTiles then return r.detailTiles[j] end
        end)
        def("C_AdventureMap.Close", function()
            if S.adventureMap then
                S.adventureMap = nil
                event("ADVENTURE_MAP_CLOSE")
            end
        end)

        -- Mainline Blizzard_EncounterJournal.lua and XML. A zero-based primary offset picks a
        -- fixture page, whose three display slots carry their own rewards and actions.
        area("adventureJournal")
        local function journal(method)
            if not S.adventureJournal and st.onChosen then st.onChosen("C_AdventureJournal." .. method) end
            return S.adventureJournal or {}
        end
        local function page(j) return (j.pages or {})[(j.offset or 0) + 1] or {} end
        local function slot(j, index)
            if index == 1 or index == 2 or index == 3 then return page(j)[index] end
        end
        def("C_AdventureJournal.CanBeShown", function()
            local j = journal("CanBeShown")
            if S.adventureJournal and j.canBeShown == nil and st.onChosen then st.onChosen("C_AdventureJournal.CanBeShown") end
            return j.canBeShown == true
        end)
        def("C_AdventureJournal.GetNumAvailableSuggestions", function() return #(journal("GetNumAvailableSuggestions").pages or {}) end)
        def("C_AdventureJournal.GetPrimaryOffset", function() return journal("GetPrimaryOffset").offset or 0 end)
        def("C_AdventureJournal.SetPrimaryOffset", function(offset)
            local j = journal("SetPrimaryOffset")
            if type(offset) == "number" and offset % 1 == 0 and offset >= 0 and offset < #(j.pages or {}) and offset ~= (j.offset or 0) then
                j.offset = offset
                event("AJ_REFRESH_DISPLAY", false)
            end
        end)
        def("C_AdventureJournal.UpdateSuggestions", function()
            local j = journal("UpdateSuggestions")
            if S.adventureJournal then event("AJ_REFRESH_DISPLAY", j.newAdventureNotice == true) end
        end)
        def("C_AdventureJournal.GetSuggestions", function(out)
            if type(out) ~= "table" then
                if st.onChosen then st.onChosen("C_AdventureJournal.GetSuggestions") end
                return
            end
            local rows = page(journal("GetSuggestions"))
            for i = 1, 3 do
                local row = copy(rows[i])
                if row then row.action, row.reward, row.lfgDungeonID, row.battleMasterListID = nil, nil, nil, nil end
                out[i] = row
            end
        end)
        def("C_AdventureJournal.GetReward", function(index)
            local row = slot(journal("GetReward"), index)
            if row and row.reward then return copy(row.reward) end
        end)
        -- AdventureJournalDocumentation enumerates each action and its synchronous payload.
        local simple = { AJ_OPEN_COLLECTIONS_ACTION = true, AJ_PVE_LFG_ACTION = true, AJ_PVP_LFG_ACTION = true,
            AJ_PVP_RBG_ACTION = true, AJ_PVP_SKIRMISH_ACTION = true, AJ_PVP_SPECIAL_BG_ACTION = true, AJ_PVP_TRAINING_GROUNDS_ACTION = true }
        def("C_AdventureJournal.ActivateEntry", function(index)
            local row = slot(journal("ActivateEntry"), index)
            if not row then return end
            local name = row.action
            if simple[name] then event(name)
            elseif name == "AJ_QUEST_LOG_OPEN" and type(row.questID) == "number" and type(row.uiMapID) == "number" then
                event(name, row.questID, row.uiMapID)
            elseif name == "AJ_PVP_ACTION" and type(row.battleMasterListID) == "number" then event(name, row.battleMasterListID)
            elseif (name == "AJ_DUNGEON_ACTION" or name == "AJ_RAID_ACTION") and type(row.lfgDungeonID) == "number" then
                event(name, row.lfgDungeonID)
            elseif st.onChosen then st.onChosen("C_AdventureJournal.ActivateEntry") end
        end)
    end
    -- VideoDocumentation and SettingsDefinitions_Shared/Graphics. Keep
    -- monitor modes separate from the client's current window.
    do
        area("video", nil, {})
        -- UIManagerDocumentation: attached hardware, the current window and the shift preference are independent.
        def("C_UI.GetUIParent", function() return _G.UIParent end)
        def("C_UI.GetWorldFrame", function() return _G.WorldFrame end)
        def("C_UI.DoesAnyDisplayHaveNotch", function() return S.video.notchPresent == true end)
        def("C_UI.ShouldUIParentAvoidNotch", function() return tonumber(_G.GetCVar("NotchedDisplayMode")) == 1 end)
        for _, side in ipairs({"Left", "Right"}) do
            def("C_UI.GetTop" .. side .. "NotchSafeRegion", function()
                local rect = S.video.notchPresent and S.video["notch" .. side]
                if rect then return unpack(rect, 1, 4) end
                return 0, 0, 0, 0
            end)
        end
        local function api(name, fn) def("C_VideoOptions." .. name, fn) end
        -- Graphics.lua reserves option 1 for the primary selector (CVar 0).
        -- Monitor names use the option index, window modes use the CVar value.
        local function displays()
            local last, primary = 1, nil
            for id, row in pairs(S.video.monitors or {}) do
                if type(id) == "number" and id > 0 and id % 1 == 0 then
                    last = math.max(last, id)
                    if row.primary == true and (not primary or id < primary) then primary = id end
                end
            end
            return last, primary or 1
        end
        local function monitor(id)
            local rows = S.video.monitors or {}
            if id == 0 and not rows[0] then id = select(2, displays()) end
            return rows[id] or {}
        end
        def("GetMonitorCount", function() return displays() + 1 end)
        def("GetMonitorName", function(index)
            local last, primary = displays()
            if type(index) ~= "number" or index % 1 ~= 0 or index < 2 or index > last + 1 then return end
            local id = index - 1
            return monitor(id).name, id == primary
        end)
        def("GetScreenDPIScale", function()
            local scale = S.video.dpiScale
            if type(scale) == "number" and scale > 0 and scale < math.huge then return scale end
            return 1
        end)
        local function size(row)
            if row then return _G.CreateVector2D(row.x, row.y) end
            return _G.CreateVector2D(_G.GetPhysicalScreenSize())
        end
        api("GetCurrentGameWindowSize", function() return size(S.video.current) end)
        api("GetDefaultGameWindowSize", function(id) return size(monitor(id).default) end)
        api("GetGameWindowSizes", function(id, fullscreen)
            local sizes = {}
            for i, row in ipairs(monitor(id)[fullscreen and "fullscreen" or "windowed"] or {}) do sizes[i] = size(row) end
            return sizes
        end)
        local function selectedMonitor() return tonumber(_G.GetCVar("gxMonitor")) or 0 end
        local function fullscreen() return _G.GetCVarBool("gxMaximize") end
        api("SetGameWindowSize", function(x, y)
            -- Graphics.lua passes the selected monitor's default mode as 0x0.
            if x == 0 and y == 0 then
                local default = d["C_VideoOptions.GetDefaultGameWindowSize"](selectedMonitor())
                x, y = default.x, default.y
            end
            if type(x) ~= "number" or type(y) ~= "number" or x <= 0 or y <= 0 or x % 1 ~= 0 or y % 1 ~= 0 then return end
            local before = size(S.video.current)
            if before.x == x and before.y == y then return end
            S.video.current = { x = x, y = y }
            fire("DISPLAY_SIZE_CHANGED")
        end)
        api("GetGxAdapterInfo", function() return copy(S.video.adapters or {}) end)
        for name, key in pairs({ AreHighResTexturesAvailable = "highResTextures", IsLinearEnabledOnStart = "linear",
            IsOutlineModeSupported = "outline", IsPBRWaterSupported = "pbrWater", IsSecondaryLightingSupported = "secondaryLighting",
            IsSpellVisualDensitySystemSupported = "spellVisualDensity" }) do
            api(name, function() return S.video[key] == true end)
        end
        def("IsOutlineModeSupported", d["C_VideoOptions.IsOutlineModeSupported"])
        if client == "era" then
            def("AreHighResTexturesAvailable", d["C_VideoOptions.AreHighResTexturesAvailable"])
        end

        -- The shared Graphics settings use gxMonitor for the CVar monitor ID and
        -- gxMaximize for borderless fullscreen. Reuse the C_VideoOptions size model.
        -- SettingsPanel applies these selections after it commits the individual settings.
        def("UpdateWindow", function()
            local current = size(S.video.current)
            S.video.window = { width = current.x, height = current.y, monitor = selectedMonitor(),
                fullscreen = fullscreen(), vsync = _G.GetCVarBool("vsync"),
                notchMode = tonumber(_G.GetCVar("NotchedDisplayMode")) }
        end)
        def("GetMonitorAspectRatio", function()
            local dimensions = d["C_VideoOptions.GetDefaultGameWindowSize"](selectedMonitor())
            if dimensions.y > 0 then return dimensions.x / dimensions.y end
        end)
        def("GetCurrentScaledResolution", function()
            local dimensions = d["C_VideoOptions.GetCurrentGameWindowSize"]()
            local scale = tonumber(_G.GetCVar("RenderScale")) or 1
            return math.floor(dimensions.x * scale), math.floor(dimensions.y * scale)
        end)
        def("SetSelectedScreenResolutionIndex", function(index)
            if type(index) ~= "number" or index < 1 or index % 1 ~= 0 then return end
            local modes = monitor(selectedMonitor())[fullscreen() and "fullscreen" or "windowed"]
            local selected = modes and modes[index]
            if selected then d["C_VideoOptions.SetGameWindowSize"](selected.x, selected.y) end
        end)
        def("ToggleWindowed", function() _G.SetCVar("gxMaximize", fullscreen() and 0 or 1) end)

        -- Hardware-dependent values come from the video profile. The requested
        -- gxapi CVar can differ from the running graphics backend.
        def("GetGraphicsAPIs", function() return unpack(S.video.graphicsAPIs or { "auto" }) end)
        def("GetCurrentGraphicsAPI", function() return S.video.currentGraphicsAPI or "" end)
        def("GetMinRenderScale", function() return S.video.renderScaleMin or 1 / 3 end)
        def("GetMaxRenderScale", function() return S.video.renderScaleMax or 2 end)
        def("AntiAliasingSupported", function()
            return S.video.fxaa == true, S.video.cmaa == true, S.video.cmaa2 == true
        end)
        def("MultiSampleAntiAliasingSupported", function() return S.video.msaa == true end)
        def("GetVideoCaps", function(capability)
            return (S.video.capabilities or {})[capability] == true
        end)
        local function qualityCVar(raid) return raid and "raidGraphicsQuality" or "graphicsQuality" end
        def("GetCurrentGraphicsSetting", function(raid) return tonumber(_G.GetCVar(qualityCVar(raid))) end)
        def("SetCurrentGraphicsSetting", function(value, raid)
            -- Graphics.lua displays slider values 0–9 as quality levels 1–10.
            if type(value) == "number" and value >= 0 and value <= 9 and value % 1 == 0 then
                _G.SetCVar(qualityCVar(raid), value)
            end
        end)
        def("AutoChooseCurrentGraphicsSetting", function()
            local value = S.video.recommendedGraphicsQuality or tonumber(_G.GetCVarDefault("graphicsQuality"))
            d.SetCurrentGraphicsSetting(value)
        end)
        local function lookup(values, cvar, value)
            local row = values and values[cvar]
            return row and row[value]
        end
        def("GetGraphicsCVarValueForQualityLevel", function(cvar, quality)
            local value = lookup(S.video.graphicsPresets, cvar, quality)
            if value ~= nil then return value end
            if st.onChosen then st.onChosen("GetGraphicsCVarValueForQualityLevel") end
            return tonumber(_G.GetCVar(cvar)) or -1
        end)
        def("IsGraphicsCVarValueSupported", function(cvar, value)
            return lookup(S.video.graphicsErrors, cvar, value)
        end)
        def("IsGraphicsSettingValueSupported", function(cvar, value)
            return lookup(S.video.graphicsSettingErrors, cvar, value)
        end)
    end

    -- PhotoSharingUI and ImageSharingConstants. Never capture pixels, inspect
    -- callback URLs, retain supplied text or contact an external service.
    do
        area("photoSharing", nil, {})
        local function api(name, fn) def("C_PhotoSharing." .. name, fn) end
        local function state() return S.photoSharing end
        local function status()
            local p, e = state(), _G.Enum.PhotoSharingStatus
            if not p.enabled then return e.Disabled end
            return p.status or e.NotConfigured
        end
        local function authorized() return status() == _G.Enum.PhotoSharingStatus.Configured end
        api("IsEnabled", function() return state().enabled == true end)
        api("IsAuthorized", authorized)
        api("GetStatus", status)
        api("GetCropRatio", function() return state().cropRatio or 1 end)
        api("GetPhotoSharingAuthURL", function() return state().authURL or "" end)
        api("BeginAuthorizationFlow", function()
            local p, e = state(), _G.Enum.PhotoSharingStatus
            if p.pending or (status() ~= e.NotConfigured and status() ~= e.Expired) or not p.authURL then return end
            p.pending = true
            fire("PHOTO_SHARING_THIRD_PARTY_AUTHORIZATION_NEEDED", p.authURL)
        end)
        api("CompleteAuthorizationFlow", function(callback)
            local p, e = state(), _G.Enum.PhotoSharingStatus
            if not p.pending or type(callback) ~= "string" or callback == "" then return end
            p.pending = nil
            p.status = p.authorizedOnComplete == true and e.Configured or e.Error
            fire("PHOTO_SHARING_AUTHORIZATION_UPDATED", true)
        end)
        api("ClearAuthorization", function()
            local p = state()
            if not p.pending and not authorized() and status() ~= _G.Enum.PhotoSharingStatus.Expired then return end
            p.pending, p.status = nil, _G.Enum.PhotoSharingStatus.NotConfigured
            fire("PHOTO_SHARING_AUTHORIZATION_UPDATED", false)
        end)
        api("TakePhoto", function()
            local p = state()
            if p.enabled and p.preview then p.ready = true; fire("PHOTO_SHARING_SCREENSHOT_READY") end
        end)
        api("SetScreenshotPreviewTexture", function(texture)
            if state().ready then texture:SetTexture(state().preview) end
        end)
        api("UploadPhotoToService", function()
            local p, result = state(), _G.Enum.PhotoSharingUploadStatus
            if not p.enabled then fire("PHOTO_SHARING_PHOTO_UPLOAD_STATUS", result.Disabled)
            elseif not authorized() then fire("PHOTO_SHARING_AUTHORIZATION_NEEDED")
            elseif not p.ready then fire("PHOTO_SHARING_PHOTO_UPLOAD_STATUS", result.Failed)
            else fire("PHOTO_SHARING_PHOTO_UPLOAD_STATUS", p.uploadStatus or result.Failed) end
        end)
    end

    -- TextureUtilsDocumentation and CatalogShop. URL keys only select local assets.
    do
        area("textures", nil, {})
        if client == "era" then
            local setTextures = capi.areas.textures
            capi.areas.textures = function(v)
                if v and v.kits ~= nil then
                    assert(type(v.kits) == "table", "textures.kits needs an ID map")
                    for id, name in pairs(v.kits) do
                        assert(nonnegativeInteger(id) and type(name) == "string" and name ~= "",
                            "textures.kits needs kit names keyed by numeric ID")
                    end
                end
                return setTextures(v)
            end
            def("GetUITextureKitInfo", function(id) return (S.textures.kits or {})[id] end)
        end
        local function atlas(name)
            if type(name) ~= "string" then return end
            local key = name:lower()
            for n, row in pairs(S.textures.atlases or {}) do if n:lower() == key then return row end end
        end
        env.fixtureAtlas = function(name) return copy(atlas(name)) end
        local recorded = {}
        for name, row in pairs(env.recorded and env.recorded.atlases or {}) do recorded[name:lower()] = row end
        local function entry(name)
            return type(name) == "string" and (recorded[name:lower()] or atlas(name)) or nil
        end
        def("C_Texture.GetAtlasExists", function(name) return entry(name) ~= nil end)
        def("C_Texture.GetAtlasID", function(name) return (entry(name) or {}).atlasID end)
        def("C_Texture.GetAtlasElementID", function(name) return (entry(name) or {}).elementID end)
        def("C_Texture.GetFilenameFromFileDataID", function(id)
            local files = S.textures.files or {}
            if files[id] then return files[id] end
            for _, row in pairs(recorded) do if row.file == id and row.filename then return row.filename end end
        end)
        def("C_Texture.SetURLTexture", function(texture, url)
            local value = (S.textures.urls or {})[url]
            local result = _G.Enum.UrlTextureResult
            if value then texture:SetTexture(value) end
            fire("URL_TEXTURE_REQUEST_RESULT", texture, value and result.Found or value == false and result.NotFound or result.NotAllowed)
        end)
    end

    if client == "forever" then
        -- EnhancedCombatTactics reads only slots 2, 8 and 12. The tutorial
        -- payload is independent of the regular combat log.
        local current
        capi.areas.tutorialCombat = function(v)
            if v == false then return end
            assert(type(v) == "table" and (v.effect == "SPELL_AURA_APPLIED" or v.effect == "SPELL_AURA_REFRESH"
                or v.effect == "SPELL_AURA_REMOVED") and type(v.destGUID) == "string" and v.destGUID:find("%S")
                and nonnegativeInteger(v.spellID) and v.spellID > 0,
                "tutorialCombat needs an aura effect, destGUID and positive spellID")
            if not _G.C_PlayerInfo.IsPlayerNPERestricted() then return end
            local previous = current
            current = { [2] = v.effect, [8] = v.destGUID, [12] = v.spellID }
            local ok, err = pcall(event, "TUTORIAL_COMBAT_EVENT")
            current = previous
            if not ok then error(err, 0) end
        end
        def("C_Tutorial.GetCombatEventInfo", function(...)
            if current and select("#", ...) == 0 and _G.C_PlayerInfo.IsPlayerNPERestricted() then
                if st.onChosen then st.onChosen("C_Tutorial.GetCombatEventInfo") end
                return unpack(current, 1, 12)
            end
            if st.onDefault then st.onDefault("C_Tutorial.GetCombatEventInfo", ...) end
        end)
        -- TutorialDocumentation and GameDialogDefs: the leave prompt has two responses.
        capi.areas.tutorialArea = function(v)
            if v ~= false and v ~= "leaving" then
                error("st.capi.set: tutorialArea must be leaving or false", 0)
            end
            local previous = S.tutorialArea
            S.tutorialArea = v or nil
            if v == "leaving" and previous ~= v then return { { "LEAVING_TUTORIAL_AREA", n = 1 } } end
            return {}
        end
        def("C_Tutorial.ReturnToTutorialArea", function()
            if S.tutorialArea == "leaving" then S.tutorialArea = "returned" end
        end)
        def("C_Tutorial.AbandonTutorialArea", function()
            if S.tutorialArea == "leaving" then S.tutorialArea = "abandoned" end
        end)
        -- Read the same conversation flags maintained by the Talking Head actions.
        def("C_TalkingHead.GetConversationsDeferred", function() return (C() or {}).conversationsDeferred == true end)
        def("C_TalkingHead.IsCurrentTalkingHeadIgnored", function()
            local line = (C() or {}).talkingHead
            return line ~= nil and line.ignored == true
        end)
    end
    -- GlueXML CharacterSelect and CharacterServicesShared. Transfer service
    -- IDs come from the fixture because the glue enums are absent in game.
    do
        area("characterServices", nil, {})
        local function state() return S.characterServices end
        if client == "forever" then
            -- LevelUpDisplay 7.3.5 reads the tier and iterates its spell IDs.
            local setServices = capi.areas.characterServices
            capi.areas.characterServices = function(v)
                assert(v == false or type(v) == "table", "characterServices needs a table or false")
                if v and v.upgradeTiers ~= nil then
                    assert(type(v.upgradeTiers) == "table", "upgradeTiers needs a tier map")
                    for index, tier in pairs(v.upgradeTiers) do
                        assert(nonnegativeInteger(index) and type(tier) == "table" and type(tier.unlockAll) == "boolean"
                            and type(tier.name) == "string" and nonnegativeInteger(tier.talentTier), "upgradeTiers needs tier records")
                        if tier.spells ~= nil then
                            checkedList(tier.spells, function(id) return nonnegativeInteger(id) and id > 0 end,
                                "upgradeTiers needs a list of spell IDs")
                        end
                    end
                end
                return setServices(v)
            end
            def("GetSpellsForCharacterUpgradeTier", function(index)
                local tier = (state().upgradeTiers or {})[index]
                if tier then return tier.unlockAll, copy(tier.spells), tier.name, tier.talentTier end
                if st.onEmpty then st.onEmpty("GetSpellsForCharacterUpgradeTier", index) end
            end)
            -- ExpansionDocumentation and CharacterSelect's account upgrade panel.
            -- With no fixture, preserve the existing typed answers.
            def("GetUpgradeExpansionLevel", function()
                local level = state().upgradeExpansionLevel
                if type(level) == "number" and level >= 0 and level % 1 == 0 then return level end
                return 0
            end)
            def("ShouldShowExpansionUpgradeBanner", function() return state().showUpgradeBanner == true end)
            def("IsDemonHunterAvailable", function() return state().demonHunterAvailable == true end)
        end
        local c, shared = {}, {}
        function c.CapitalizeCharName(name)
            return name:sub(1, 1):upper() .. name:sub(2):lower()
        end
        function c.GetCharacterServiceDisplayData(id) return copy((state().boosts or {})[id]) end
        function c.GetCharacterServiceDisplayDataByVASType(id) return copy((state().services or {})[id]) end
        function c.GetCharacterServiceDisplayInfo() return copy(state().display or {}) end
        function c.GetCharacterServiceDisplayOrder()
            local rows = c.GetCharacterServiceDisplayInfo()
            table.sort(rows, function(a, b) return (a.priority or 0) < (b.priority or 0) end)
            return rows
        end
        function c.SetAutomaticBoost(id) state().automaticBoost = id end
        function c.GetAutomaticBoost() return state().automaticBoost end
        function c.SetAutomaticBoostCharacter(guid) state().automaticCharacter = guid end
        function c.GetAutomaticBoostCharacter() return state().automaticCharacter end
        function c.GetActiveCharacterUpgradeBoostType() return state().activeBoost end
        function c.GetActiveClassTrialBoostType() return state().trialBoost end
        local function upgrade(id)
            local row = (state().upgrades or {})[id]
            if row and (row.amount or 0) > 0 and not row.inReview then return row end
        end
        function c.HasRequiredBoostForClassTrial() return upgrade(state().trialBoost) ~= nil end
        function c.HasRequiredBoostForUnrevoke()
            local id = state().unrevokeBoost or state().activeBoost
            return upgrade(id) ~= nil, id
        end
        function shared.GetUpgradeDistributions() return copy(state().upgrades or {}) end
        function shared.IsPurchaseIDPendingUpgrade(id) return (state().pendingPurchases or {})[id] == true end
        function c.AssignUpgradeDistribution(guid, faction, spec, classID, boostType)
            local row = upgrade(boostType)
            if not row or not guid or guid == "" then return end
            row.amount = row.amount - 1
            if row.purchaseID then
                local s = state()
                s.pendingPurchases = s.pendingPurchases or {}
                s.pendingPurchases[row.purchaseID] = true
            end
        end
        function c.GetVASDistributions() return copy(state().distributions or {}) end
        function c.ArePaidCharacterTransfersBetweenBnetAccountsEnabled() return state().betweenAccounts == true end
        function c.IsRealmlessRealmSelectionEnabled() return state().realmless == true end
        function c.GetHardcoreTransferSuperDistrictDestinations() return copy(state().hardcoreDestinations or {}) end
        function c.GetPaidCharacterTransferSuperDistrictDestinations() return copy(state().paidDestinations or {}) end
        -- A true return reports an immediate error. Accepted requests deliver
        -- their result on the next frame, including server-side rejections.
        local function assign(id, guid, validate)
            if not id or not guid or guid == "" then return true end
            for _, row in ipairs(state().distributions or {}) do
                if row.serviceType == id and not row.inReview and (row.amount or 0) > 0 then
                    local err, result = row.storeError or 0, row.vasPurchaseResult or 0
                    if not validate and err == 0 and result == 0 then row.amount = row.amount - 1 end
                    fire("ASSIGN_VAS_RESPONSE", err, result)
                    return false
                end
            end
            return true
        end
        function c.AssignNameChangeDistribution(guid, name, surname, validate, id)
            return assign(id, guid, validate)
        end
        c.AssignRaceOrFactionChangeDistribution = c.AssignNameChangeDistribution
        function c.AssignPCTDistribution(realm, guid, dest, account, bnet, district, validate)
            return assign((state().transfers or {}).PCT, guid, validate)
        end
        function c.AssignFCMDistribution(realm, guid, dest, account, bnet, validate)
            return assign((state().transfers or {}).FCM, guid, validate)
        end
        function c.AssignHCTDistribution(realm, guid, district, validate)
            return assign((state().transfers or {}).HCT, guid, validate)
        end
        -- CharacterCreate 8.2.0 asks for a result. No service response is implied.
        function shared.QueryClassTrialBoostResult() state().trialBoostResultRequested = true end
        function shared.GetLastSeenCharacterUpgradePopup() return state().upgradeSeen or 0 end
        function shared.SetCharacterUpgradePopupSeen(expansion) state().upgradeSeen = expansion end
        function shared.GetLastSeenExpansionTrialPopup() return state().trialSeen or 0 end
        function shared.SetExpansionTrialPopupSeen(expansion) state().trialSeen = expansion end
        function shared.HasFreePromotionalUpgrade() return state().promotional == true end
        function shared.HasSeenFreePromotionalUpgradePopup() return state().promotionalSeen == true end
        function shared.SetPromotionalPopupSeen(seen) state().promotionalSeen = seen end
        def("C_CharacterServicesPublic.ShouldSeeControlPopup", function() return state().controlPopup == true end)
        for name, fn in pairs(c) do def("C_CharacterServices." .. name, fn) end
        for name, fn in pairs(shared) do def("C_SharedCharacterServices." .. name, fn) end
    end
    -- AccountStore and PerksProgram documentation. Only local fixture rows
    -- can be purchased. Timers start when the fixture is installed.
    do
        local function contains(ids, id)
            for _, value in ipairs(ids or {}) do if value == id then return true end end
            return false
        end
        local function left(deadline)
            return deadline and math.max(0, math.ceil(deadline - now())) or 0
        end
        local function setup(key)
            S[key] = {}
            capi.areas[key] = function(v)
                local x = copy(v or {})
                x.expires, x.refunds = {}, {}
                for id, row in pairs(x.items or {}) do
                    if row.timeRemaining and row.timeRemaining > 0 and not row.doesNotExpire then
                        x.expires[id] = now() + row.timeRemaining
                    end
                    if row.refundSecondsRemaining then x.refunds[id] = now() + row.refundSecondsRemaining end
                end
                S[key] = x
                return {}
            end
        end
        setup("accountStore")
        local a = {}
        local function store() return S.accountStore end
        local function front(id) return (store().stores or {})[id] or {} end
        function a.GetCategories(id) return copy(front(id).categoryIDs or {}) end
        function a.GetStoreFrontState(id) return front(id).state or _G.Enum.AccountStoreState.Unknown end
        function a.GetCurrencyIDForStore(id) return front(id).currencyID end
        function a.GetCategoryInfo(id)
            local row = copy((store().categories or {})[id])
            if row then row.id, row.itemIDs = id, nil end
            return row
        end
        function a.GetCategoryItems(id) return copy(((store().categories or {})[id] or {}).itemIDs or {}) end
        function a.GetCurrencyInfo(id)
            local row = copy((store().currencies or {})[id])
            if row then row.id = id end
            return row
        end
        function a.GetCurrencyAvailable(id) return ((store().currencies or {})[id] or {}).amount or 0 end
        function a.GetItemInfo(id)
            local row = copy((store().items or {})[id])
            if not row then return nil end
            local status = _G.Enum.AccountStoreItemStatus
            row.id, row.status = id, row.status or status.Unowned
            if row.status == status.Refundable then
                row.refundSecondsRemaining = left(store().refunds[id])
                if row.refundSecondsRemaining == 0 then row.status = status.Owned end
            else row.refundSecondsRemaining = nil end
            return row
        end
        function a.RequestStoreFrontInfoUpdate(id)
            if (store().stores or {})[id] then fire("ACCOUNT_STORE_FRONT_UPDATED", id) end
        end
        local function offered(id)
            for key, f in pairs(store().stores or {}) do
                if a.GetStoreFrontState(key) == _G.Enum.AccountStoreState.Available then
                    for _, cat in ipairs(f.categoryIDs or {}) do
                        if contains(((store().categories or {})[cat] or {}).itemIDs, id) then return true end
                    end
                end
            end
        end
        local function transact(id, refund)
            local row, x = a.GetItemInfo(id), store()
            local status, result = _G.Enum.AccountStoreItemStatus, _G.Enum.AccountStoreTransactionResult
            local function fail(code) fire("ACCOUNT_STORE_TRANSACTION_ERROR", code); return false end
            if not row then return fail(result.ItemUnknown) end
            if not offered(id) then return fail(result.Unavailable) end
            local currency = (x.currencies or {})[row.currencyID]
            if not currency or not row.price or row.price < 0 then return fail(result.InvalidCurrencyType) end
            local amount = currency.amount or 0
            if refund then
                if row.status == status.Unowned then return fail(result.ItemNotOwned) end
                if row.nonrefundable or row.status ~= status.Refundable then return fail(result.OwnedButRefundTimeExpired) end
                x.items[id].status, x.refunds[id] = status.Unowned, nil
                currency.amount = amount + row.price
            else
                if row.status ~= status.Unowned then return fail(result.ItemAlreadyOwned) end
                if amount < row.price then return fail(result.InsufficientFunds) end
                local refundable = not row.nonrefundable and (x.refundSeconds or 0) > 0
                x.items[id].status = refundable and status.Refundable or status.Owned
                x.refunds[id] = refundable and now() + x.refundSeconds or nil
                currency.amount = amount - row.price
            end
            fire("ACCOUNT_STORE_ITEM_INFO_UPDATED", id)
            fire("ACCOUNT_STORE_CURRENCY_AVAILABLE_UPDATED", row.currencyID)
            return true
        end
        function a.BeginPurchase(id) return transact(id, false) end
        function a.RefundItem(id) return transact(id, true) end
        for name, fn in pairs(a) do def("C_AccountStore." .. name, fn) end

        setup("perks")
        local p = {}
        local function perks() return S.perks end
        local function item(id) return (perks().items or {})[id] end
        function p.GetAvailableCategoryIDs() return copy(perks().categoryIDs or {}) end
        function p.GetAvailableVendorItemIDs() return copy(perks().vendorItemIDs or {}) end
        function p.GetCategoryInfo(id)
            local row = copy((perks().categories or {})[id])
            if row then row.ID = id end
            return row
        end
        function p.GetCurrencyAmount() return perks().currency or 0 end
        function p.GetTimeRemaining(id) return left((perks().expires or {})[id]) end
        function p.GetVendorItemInfoRefundTimeLeft(id) return left((perks().refunds or {})[id]) end
        function p.GetVendorItemInfo(id)
            local row = copy(item(id))
            if not row then return nil end
            row.perksVendorItemID, row.timeRemaining = id, p.GetTimeRemaining(id)
            row.purchased, row.isPurchasePending = row.purchased == true, row.isPurchasePending == true
            row.refundable = row.purchased and row.refundable ~= false and p.GetVendorItemInfoRefundTimeLeft(id) > 0
            row.subItems = row.subItems or {}
            row.refundSecondsRemaining = nil
            return row
        end
        function p.GetPerksProgramItemDisplayInfo(id) return copy((perks().displays or {})[id]) end
        function p.GetPendingChestRewards() return copy(perks().pendingRewards or {}) end
        function p.RequestPendingChestRewards()
            if perks().pendingRewards then fire("CHEST_REWARDS_UPDATED_FROM_SERVER") end
        end
        function p.IsAttackAnimToggleEnabled() return perks().attackAnim == true end
        function p.IsMountSpecialAnimToggleEnabled() return perks().mountSpecialAnim == true end
        function p.ItemSelectedTelemetry(id) if perks().open and item(id) then perks().selected = id end end
        function p.GetDraggedPerksVendorItem() return perks().dragged or 0 end
        function p.ResetHeldItemDragAndDrop() perks().dragged = nil end
        function p.IsFrozenPerksVendorItem(id) return id ~= nil and id == perks().frozen end
        function p.GetFrozenPerksVendorItemInfo()
            if item(perks().frozen) then return p.GetVendorItemInfo(perks().frozen) end
        end
        local function available(id)
            local x, row = perks(), item(id)
            return x.open and row and not row.isPurchasePending and not row.purchased and
                (x.frozen == id or (contains(x.vendorItemIDs, id) and (not x.expires[id] or left(x.expires[id]) > 0)))
        end
        function p.PickupPerksVendorItem(id)
            if available(id) then perks().dragged = id end
        end
        local function freeze(id)
            local x = perks()
            if not x.open or x.frozen == id or (item(x.frozen) or {}).isPurchasePending then return end
            x.frozen = id
            fire("PERKS_PROGRAM_SET_FROZEN_ITEM", id or 0)
        end
        function p.SetFrozenPerksVendorItem()
            if available(perks().dragged) then freeze(perks().dragged) end
            p.ResetHeldItemDragAndDrop()
        end
        function p.ClearFrozenPerksVendorItem() freeze(nil) end
        function p.CloseInteraction()
            if perks().open then
                perks().open, perks().dragged = false, nil
                fire("PERKS_PROGRAM_CLOSE")
            end
        end
        local function balance(value)
            local old = p.GetCurrencyAmount()
            perks().currency = value
            fire("PERKS_PROGRAM_CURRENCY_REFRESH", old, value)
        end
        local function checkout(ids, cart)
            local x, total, seen = perks(), 0, {}
            if type(ids) ~= "table" or #ids == 0 then fire("PERKS_PROGRAM_RESULT_ERROR"); return end
            for i = 1, #ids do
                local id = ids[i]
                if seen[id] or not available(id) or not item(id).price or item(id).price < 0 then
                    fire("PERKS_PROGRAM_RESULT_ERROR")
                    return
                end
                total, seen[id] = total + item(id).price, true
            end
            if total > p.GetCurrencyAmount() then fire("PERKS_PROGRAM_RESULT_ERROR"); return end
            balance(p.GetCurrencyAmount() - total)
            for _, id in ipairs(ids) do
                item(id).purchased = true
                x.refunds[id] = now() + (x.refundSeconds or 0)
                if x.frozen == id then freeze(nil) end
                fire("PERKS_PROGRAM_DATA_SPECIFIC_ITEM_REFRESH", id)
            end
            if cart then fire("PERKS_PROGRAM_PURCHASE_CART_SUCCESS", copy(ids))
            else fire("PERKS_PROGRAM_PURCHASE_SUCCESS", ids[1]) end
        end
        function p.RequestPurchase(id) checkout({ id }, false) end
        function p.RequestCartCheckout(ids) checkout(ids, true) end
        function p.RequestRefund(id)
            local row = p.GetVendorItemInfo(id)
            if not perks().open or not row or not row.refundable or row.isPurchasePending or not row.price or row.price < 0 then
                fire("PERKS_PROGRAM_RESULT_ERROR")
                return
            end
            item(id).purchased, perks().refunds[id] = false, nil
            balance(p.GetCurrencyAmount() + row.price)
            fire("PERKS_PROGRAM_REFUND_SUCCESS", id)
        end
        for name, fn in pairs(p) do def("C_PerksProgram." .. name, fn) end
    end

    -- CatalogShopDocumentation and BattlepayConstants. Session and order data stay local.
    do
        S.catalogShop = {}
        capi.areas.catalogShop = function(v)
            S.catalogShop = copy(v or {})
            S.catalogShop.startTime = now()
        end
        local function shop() return S.catalogShop.enabled and S.catalogShop or {} end
        local function product(id) return (shop().products or {})[id] end
        local function ids(rows)
            local out = {}
            for _, r in ipairs(rows or {}) do out[#out + 1] = r.ID end
            return out
        end
        local function lookup(rows, id)
            for _, r in ipairs(rows or {}) do if r.ID == id then return r end end
        end
        local function category(id) return lookup(shop().categories, id) or {} end
        local function section(id, sid) return lookup(category(id).sections, sid) or {} end
        local function metadata(row)
            if not row.ID then return nil end
            local data = copy(row)
            data.sections, data.productIDs, data.sortOrder = nil, nil, nil
            return data
        end
        local c = {}
        function c.IsShop2Enabled() return S.catalogShop.enabled end
        function c.GetAvailableCategoryIDs() return ids(shop().categories) end
        function c.GetCategoryInfo(id) return metadata(category(id)) end
        function c.GetSectionIDsForCategory(id) return ids(category(id).sections) end
        function c.GetCategorySectionInfo(id, sid) return metadata(section(id, sid)) end
        function c.GetProductIDsForCategorySection(id, sid) return copy(section(id, sid).productIDs or {}) end
        function c.GetProductSortOrder(id, sid, pid) return (section(id, sid).sortOrder or {})[pid] end
        function c.GetProductIDsForCategory(id)
            local cat, list, seen = category(id), {}, {}
            if cat.productIDs then return copy(cat.productIDs) end
            for _, sec in ipairs(cat.sections or {}) do
                for _, pid in ipairs(sec.productIDs or {}) do
                    if not seen[pid] then list[#list + 1], seen[pid] = pid, true end
                end
            end
            return list
        end
        function c.GetFirstCategoryByProductID(id)
            for _, cat in ipairs(shop().categories or {}) do
                for _, pid in ipairs(c.GetProductIDsForCategory(cat.ID)) do
                    if pid == id then return metadata(cat) end
                end
            end
            return nil
        end
        function c.GetProductInfo(id)
            local row = copy(product(id))
            if row then
                row.catalogShopProductID = id
                local bundle = (shop().bundles or {})[id]
                if bundle then row.isBundle, row.bundleChildrenSize = true, #bundle end
            end
            return row
        end
        function c.GetProductIDsForBundle(id) return copy((shop().bundles or {})[id] or {}) end
        function c.IsProductIncludedInAnyBundle(id)
            for _, children in pairs(shop().bundles or {}) do
                for _, child in ipairs(children) do if child.childProductID == id then return true end end
            end
            return false
        end
        function c.GetCatalogShopProductDisplayInfo(id) return copy((shop().displays or {})[id]) end
        function c.GetAvailableTransmogRaceInfos() return copy(shop().races or {}) end
        function c.GetSpellVisualInfoForMount(id) return copy((shop().spellVisuals or {})[id]) end
        function c.HasNewProducts() return #(shop().newProducts or {}) > 0 end
        function c.GetNewProducts() return copy(shop().newProducts or {}) end
        function c.GetVCProductInfos() return copy(shop().vcProducts or {}) end
        function c.FindBestCurrencyProductForNeededAmount(code, amount)
            local best, size
            for _, row in ipairs(shop().vcProducts or {}) do
                for _, vc in ipairs((product(row.vcProductID) or {}).virtualCurrencies or {}) do
                    if vc.currencyCode == code and vc.amount >= amount and (not size or vc.amount < size) then
                        best, size = row.vcProductID, vc.amount
                    end
                end
            end
            return best
        end
        function c.GetVirtualCurrencyBalance(code)
            local n = (shop().balances or {})[code]
            if n ~= nil then return tostring(n) end
            return nil
        end
        function c.RefreshVirtualCurrencyBalance(code)
            local value = c.GetVirtualCurrencyBalance(code)
            if value then fire("CATALOG_SHOP_VIRTUAL_CURRENCY_BALANCE_UPDATE", code, value)
            else fire("CATALOG_SHOP_VIRTUAL_CURRENCY_BALANCE_UPDATE_FAILURE", code) end
        end
        function c.GetFailureInfo()
            local f = shop().failure or {}
            return f[1], f[2]
        end
        local function open(source)
            local s = shop()
            if not s.enabled then fire("CATALOG_SHOP_DISABLED"); return "" end
            s.session = { source = source, actions = {} }
            local id = s.sessionID or ""
            fire(s.failure and "CATALOG_SHOP_FETCH_FAILURE" or "CATALOG_SHOP_FETCH_SUCCESS", id)
            return id
        end
        function c.OpenCatalogShopInteractionFromHouse() return open("house") end
        function c.OpenCatalogShopInteractionFromShop() return open("shop") end
        function c.CloseCatalogShopInteraction()
            local s = shop()
            s.session, s.confirmVC, s.confirmProducts = nil, nil, nil
        end
        for _, key in ipairs({ "ProductDisplayedTelemetry", "ProductSelectedTelemetry", "OnLegalDisclaimerClicked", "OnLegalPersonalizedOptOutClicked" }) do
            c[key] = function(...)
                local session = shop().session
                if session then session.actions[#session.actions + 1] = { key, ... } end
            end
        end
        function c.ShouldShowHousingWarning() return shop().housingWarning == true end
        function c.StartHousingVCPurchaseConfirmation(id)
            for _, row in ipairs(shop().vcProducts or {}) do
                if row.vcProductID == id then shop().confirmVC = id end
            end
        end
        local function remaining(seconds)
            if seconds then return math.max(0, seconds - math.floor(now() - shop().startTime)) end
            return nil
        end
        function c.GetProductAvailabilityTimeRemainingSecs(id) return remaining((shop().availability or {})[id]) end
        local function available(list)
            if not list or #list == 0 or shop().failure then return false end
            for _, id in ipairs(list) do
                local p = product(id)
                if not p or p.isPurchasePending or p.hasPendingOrders or p.isFullyOwned or p.isHidden
                    or c.GetProductAvailabilityTimeRemainingSecs(id) == 0 then return false end
            end
            return true
        end
        function c.ConfirmHousingPurchase(list)
            if available(list) then shop().confirmProducts = copy(list) end
        end
        function c.BulkPurchaseProducts(list)
            if not available(list) then return false end
            for _, id in ipairs(list) do
                local p = product(id)
                if not p.isPurchasePending then
                    p.isPurchasePending = true
                    fire("CATALOG_SHOP_ADD_PENDING_PRODUCT", id)
                end
            end
            shop().confirmProducts = nil
            return true
        end
        function c.PurchaseProduct(id) return c.BulkPurchaseProducts({ id }) end
        function c.GetRefundableDecors(filter)
            local list, min = {}, nil
            for _, r in ipairs(shop().refunds or {}) do
                local left = remaining(r.timeRemainingSeconds)
                if left and left > 0 and (not filter or filter == r.productID) then
                    local item = copy(r)
                    item.productID, item.timeRemainingSeconds = nil, left
                    list[#list + 1] = item
                    min = math.min(min or left, left)
                end
            end
            return list, min or 0
        end
        function c.RefreshRefundableDecors()
            if shop().enabled then fire("CATALOG_SHOP_REFUNDABLE_DECORS_UPDATED") end
        end
        function c.BulkRefundDecors(guids)
            local s, requested, valid = shop(), {}, {}
            local e = _G.Enum.BulkRefundResult
            local result = s.refundResult or e.ResultFailed
            for _, r in ipairs(s.refunds or {}) do valid[r.decorGUID] = remaining(r.timeRemainingSeconds) end
            for _, guid in ipairs(guids) do
                if not valid[guid] or requested[guid] then result = e.ResultInvalidRequest; break end
                if valid[guid] == 0 then result = e.ResultRefundWindowExpired; break end
                requested[guid] = true
            end
            if not s.enabled then result = e.ResultSystemDisabled
            elseif #guids == 0 then result = e.ResultInvalidRequest end
            fire("BULK_REFUND_RESULT_RECEIVED", result)
            if result == e.ResultOk then
                for j = #s.refunds, 1, -1 do
                    if requested[s.refunds[j].decorGUID] then table.remove(s.refunds, j) end
                end
                c.RefreshRefundableDecors()
            end
        end
        for name, fn in pairs(c) do def("C_CatalogShop." .. name, fn) end
    end
    local function auctionQuantity(n)
        return type(n) == "number" and n > 0 and n % 1 == 0
    end
    local function auctionDeposit(id, duration, quantity)
        local cost = ((S.auctions.deposits or {})[id] or {})[duration]
        if cost and auctionQuantity(quantity) then return cost * quantity end
    end
    -- Era browse pages and Forever replication share an 18-position item record.
    do
        local function isEnum(enum, value)
            if type(value) ~= "number" then return false end
            for _, member in pairs(enum or {}) do
                if value == member then return true end
            end
            return false
        end
        S.auctions = {}
        capi.areas.auctions = function(v)
            local old, events = S.auctions, {}
            local a = copy(v or {})
            local notices = a.notices
            if notices ~= nil and notices ~= false then
                assert(type(notices) == "table", "auctions.notices needs a table or false")
                local enum = _G.Enum or {}
                local notification, formatted = notices.notification, notices.formatted
                local commodityWon, errorID = notices.commodityWon, notices.error
                assert(notification == nil or isEnum(enum.AuctionHouseNotification, notification),
                    "auctions.notices.notification needs an AuctionHouseNotification")
                assert(formatted == nil or (type(formatted) == "table"
                    and isEnum(enum.AuctionHouseNotification, formatted.notification) and type(formatted.text) == "string"
                    and (formatted.auctionID == nil or auctionQuantity(formatted.auctionID))),
                    "auctions.notices.formatted needs a notification, text and optional auction ID")
                assert(commodityWon == nil or (type(commodityWon) == "table"
                    and type(commodityWon.commodityName) == "string" and auctionQuantity(commodityWon.commodityQuantity)),
                    "auctions.notices.commodityWon needs a name and quantity")
                assert(errorID == nil or isEnum(enum.AuctionHouseError, errorID),
                    "auctions.notices.error needs an AuctionHouseError")
                -- Incoming server notices are one-shot. The generated docs give payloads on both pins.
                a.notices = nil
            end
            S.auctions = a
            if a.disabled == true then a.open = false end
            local open = old.open == true
            if open ~= (a.open == true) then
                events[#events + 1] = { open and "AUCTION_HOUSE_CLOSED" or "AUCTION_HOUSE_SHOW", n = 1 }
            end
            if a.disabled == true and old.disabled ~= true then
                events[#events + 1] = { "AUCTION_HOUSE_DISABLED", n = 1 }
            end
            local bought, cancelled = a.purchasedItemDeliveryDelay, a.cancelledItemDeliveryDelay
            if a.open and type(bought) == "number" and bought >= 0 and bought < math.huge
                and type(cancelled) == "number" and cancelled >= 0 and cancelled < math.huge
                and (not open or bought ~= old.purchasedItemDeliveryDelay or cancelled ~= old.cancelledItemDeliveryDelay) then
                events[#events + 1] = { "AUCTION_HOUSE_ITEM_DELIVERY_DELAY_UPDATE", bought, cancelled, n = 3 }
            end
            if notices then
                if notices.notification ~= nil then
                    events[#events + 1] = { "AUCTION_HOUSE_SHOW_NOTIFICATION", notices.notification, n = 2 }
                end
                local formatted = notices.formatted
                if formatted then
                    events[#events + 1] = { "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", formatted.notification,
                        formatted.text, formatted.auctionID, n = formatted.auctionID and 4 or 3 }
                end
                local won = notices.commodityWon
                if won then
                    events[#events + 1] = { "AUCTION_HOUSE_SHOW_COMMODITY_WON_NOTIFICATION",
                        won.commodityName, won.commodityQuantity, n = 3 }
                end
                if notices.error ~= nil then
                    events[#events + 1] = { "AUCTION_HOUSE_SHOW_ERROR", notices.error, n = 2 }
                end
            end
            return events
        end
        local function ready()
            return S.auctions.disabled ~= true and not S.auctions.pending and not S.auctions.query and S.auctions.ready ~= false
        end
        local function rows(kind)
            local a = S.auctions
            local view = (a.views or {})[kind]
            return view and view.rows or a[kind] or {}, view and view.total
        end
        local function row(kind, i) return (rows(kind))[i] end
        function st.character.tooltip.SetAuctionItem(kind, i) return st.character.tooltip.item(row(kind, i)) end
        function st.character.tooltip.SetAuctionSellItem() return st.character.tooltip.item(S.auctions.sell) end
        local function pet(r) if r then return r.creatureID, r.displayID end end
        local function info(r)
            if not r then return end
            return r.name, r.texture, r.count or 1, r.qualityID, r.usable, r.level, r.levelType,
                r.minBid, r.minIncrement, r.buyoutPrice, r.bidAmount, r.highBidder, r.bidderFullName,
                r.owner, r.ownerFullName, r.saleStatus, r.itemID, r.hasAllInfo
        end
        local requestKinds = { "owner", "bidder" }
        local updates = { owner = "AUCTION_OWNED_LIST_UPDATE", bidder = "AUCTION_BIDDER_LIST_UPDATE" }
        local previous = st.beforeAdvance
        st.beforeAdvance = function(...)
            local a = S.auctions
            if a.pending then
                if client == "era" then a.browse = a.pending end
                a.list, a.total, a.pending = a.pending.rows, a.pending.total, nil
                if a.selection then a.selection.list = nil end
                fire(client == "era" and "AUCTION_ITEM_LIST_UPDATE" or "REPLICATE_ITEM_LIST_UPDATE")
            end
            if a.requests then
                a.views = a.views or {}
                for _, kind in ipairs(requestKinds) do
                    local request = a.requests[kind]
                    if request then
                        a.views[kind] = request
                        if a.selection then a.selection[kind] = nil end
                        fire(updates[kind])
                    end
                end
                a.requests = nil
            end
            return previous(...)
        end
        if client == "era" then
            local function bid(r)
                return r.bidAmount and r.bidAmount > 0 and r.bidAmount or r.minBid
            end
            local function perUnit(value, r)
                if value then return value / math.max(r.count or 1, 1) end
            end
            local sortFields = {
                name = "name", quality = "qualityID", level = "level", duration = "timeLeft",
                seller = "owner", buyout = "buyoutPrice", totalbuyout = "buyoutPrice",
            }
            local sortValues = {
                bid = bid,
                quantity = function(r) return r.count or 1 end,
                status = function(r, kind)
                    if kind == "list" then return r.owner end
                    if kind == "owner" then return r.saleStatus end
                    if r.highBidder ~= nil then return r.highBidder and 1 or 0 end
                end,
                minbidbuyout = function(r) return r.buyoutPrice and r.buyoutPrice > 0 and r.buyoutPrice or r.minBid end,
                unitbid = function(r) return perUnit(bid(r), r) end,
                unitprice = function(r) return perUnit(r.buyoutPrice, r) end,
            }
            local function sortValue(row, column, kind)
                local value = sortValues[column]
                if value then return value(row, kind) end
                return row[sortFields[column]]
            end
            local function sortOrder(kind)
                return (S.auctions.sorts or {})[kind] or {}
            end
            local function validSort(kind, column)
                return (kind == "list" or updates[kind] ~= nil) and (sortFields[column] ~= nil or sortValues[column] ~= nil)
            end
            local function pageOf(kind, items, page, all)
                local sort = sortOrder(kind)
                local order = {}
                for i = 1, #items do order[i] = i end
                if #sort > 0 then
                    table.sort(order, function(a, b)
                        for _, entry in ipairs(sort) do
                            local x = sortValue(items[a], entry.column, kind)
                            local y = sortValue(items[b], entry.column, kind)
                            if x ~= y then
                                if x == nil then return false end
                                if y == nil then return true end
                                if entry.reverse then return x > y end
                                return x < y
                            end
                        end
                        return a < b
                    end)
                end
                local size = global("NUM_AUCTION_ITEMS_PER_PAGE") or 50
                local offset = all and 0 or math.max(0, math.floor((page or 0) * size))
                local result = { rows = {}, total = #items, page = page }
                if kind == "list" then result.items, result.all = items, all end
                for i = offset + 1, all and #items or math.min(#items, offset + size) do
                    result.rows[#result.rows + 1] = items[order[i]]
                end
                return result
            end
            def("SortAuctionClearSort", function(kind)
                if kind and S.auctions.sorts then S.auctions.sorts[kind] = nil end
            end)
            def("SortAuctionSetSort", function(kind, column, reverse)
                if not validSort(kind, column) then return end
                local a = S.auctions
                a.sorts = a.sorts or {}
                a.sorts[kind] = a.sorts[kind] or {}
                table.insert(a.sorts[kind], 1, { column = column, reverse = reverse == true })
            end)
            def("GetAuctionSort", function(kind, index)
                local entry = sortOrder(kind)[index]
                if entry then return entry.column, entry.reverse end
            end)
            local function request(kind, page)
                local a = S.auctions
                a.requests = a.requests or {}
                if not a.requests[kind] then a.requests[kind] = pageOf(kind, a[kind] or {}, page) end
            end
            def("GetOwnerAuctionItems", function(page) request("owner", page) end)
            def("GetBidderAuctionItems", function(page) request("bidder", page) end)
            def("SortAuctionApplySort", function(kind)
                if not updates[kind] then return end
                local a = S.auctions
                local view = (a.views or {})[kind]
                request(kind, view and view.page)
            end)
            local function reversed(kind, column)
                local a = S.auctions
                for _, entry in ipairs(sortOrder(kind)) do
                    if entry.column == column then return entry.reverse == true end
                end
                local directions = (a.legacySorts or {})[kind]
                return directions ~= nil and directions[column] == true
            end
            def("IsAuctionSortReversed", function(kind, column)
                if column == nil then
                    local entry = sortOrder(kind)[1]
                    return entry ~= nil and entry.reverse == true, entry ~= nil
                end
                return reversed(kind, column), validSort(kind, column)
            end)
            def("SortAuctionItems", function(kind, column)
                if not validSort(kind, column) then return end
                local a = S.auctions
                local reverse = not reversed(kind, column)
                a.legacySorts = a.legacySorts or {}
                a.legacySorts[kind] = a.legacySorts[kind] or {}
                a.legacySorts[kind][column] = reverse
                d["SortAuctionClearSort"](kind)
                d["SortAuctionSetSort"](kind, column, reverse)
                if kind == "list" then
                    local browse = a.pending or a.browse
                    if browse and browse.items then
                        a.pending = pageOf(kind, browse.items, browse.page, browse.all)
                    elseif a.list then
                        a.pending = pageOf(kind, a.list, 0, true)
                        a.pending.total = a.total or a.pending.total
                    end
                else
                    a.requests = a.requests or {}
                    local view = a.requests[kind] or (a.views or {})[kind]
                    a.requests[kind] = pageOf(kind, a[kind] or {}, view and view.page)
                end
            end)
            local function category(r, filters)
                if not filters or #filters == 0 then return true end
                for _, f in ipairs(filters) do
                    if (not f.classID or f.classID == r.classID) and (not f.subClassID or f.subClassID == r.subClassID)
                        and (not f.inventoryType or f.inventoryType == r.inventoryType) then return true end
                end
            end
            def("CanSendAuctionQuery", function() return ready(), ready() and S.auctions.canGetAll ~= false end)
            def("QueryAuctionItems", function(text, low, high, page, usable, quality, all, exact, filters)
                if not ready() or (all and S.auctions.canGetAll == false) then return end
                local items = {}
                text = (text or ""):lower()
                for _, r in ipairs(S.auctions.rows or {}) do
                    local name = (r.name or ""):lower()
                    if all or ((text == "" or name == text or (not exact and name:find(text, 1, true)))
                        and (not usable or r.usable) and (not low or low <= 0 or (r.level and r.level >= low))
                        and (not high or high <= 0 or (r.level and r.level <= high))
                        and (not quality or quality < 0 or (r.qualityID and r.qualityID >= quality))
                        and category(r, filters)) then
                        items[#items + 1] = r
                    end
                end
                S.auctions.pending = pageOf("list", items, page, all)
            end)
            def("GetNumAuctionItems", function(kind)
                local items, total = rows(kind)
                return #items, kind == "list" and S.auctions.total or total or #items
            end)
            def("GetAuctionItemInfo", function(kind, i) return info(row(kind, i)) end)
            def("GetAuctionItemTimeLeft", function(kind, i) local r = row(kind, i); return r and r.timeLeft end)
            def("GetAuctionItemBattlePetInfo", function(kind, i) return pet(row(kind, i)) end)
            def("GetAuctionItemLink", function(kind, i) local r = row(kind, i); return r and r.link end)
            -- Classic bid and buyout dialogs pass the visible row and copper.
            -- Capture intent only. Hardware authorization and server acceptance are unknown.
            def("PlaceAuctionBid", function(kind, index, amount)
                local a = S.auctions
                local item = a.open == true and (kind == "list" or kind == "bidder")
                    and auctionQuantity(index) and auctionQuantity(amount) and row(kind, index)
                if item then
                    a.bidRequest = { kind = kind, index = index, itemID = item.itemID, amount = amount }
                elseif st.onDefault then
                    st.onDefault("PlaceAuctionBid", kind, index, amount)
                end
            end)
            def("SetSelectedAuctionItem", function(kind, i)
                local a = S.auctions
                a.selection = a.selection or {}
                a.selection[kind] = row(kind, i) and i or nil
            end)
            def("GetSelectedAuctionItem", function(kind) return (S.auctions.selection or {})[kind] or 0 end)
            def("SetAuctionsTabShowing", function(show) S.auctions.tabShowing = show end)
            def("CloseAuctionHouse", function()
                local a = S.auctions
                if not a.open then return end
                a.open = false
                a.pending, a.requests, a.query, a.sell, a.selection, a.browse = nil, nil, nil, nil, nil, nil
                a.post, a.postWarning, a.bidRequest = nil, nil, nil
                fire("AUCTION_HOUSE_CLOSED")
            end)
            local function cancelCost(r)
                return r.cancelCost or math.floor((r.bidAmount or 0) * (global("AUCTION_CANCEL_COST") or 5) / 100)
            end
            local function canCancel(i)
                local a = S.auctions
                local r = row("owner", i)
                if a.open ~= true or not r or r.saleStatus == 1 or r.canCancel == false then return false end
                local cost = cancelCost(r)
                return type(cost) == "number" and cost >= 0 and cost % 1 == 0 and cost <= C().money
            end
            def("CanCancelAuction", canCancel)
            def("CancelAuction", function(i)
                if not canCancel(i) then return end
                local a = S.auctions
                local selected = row("owner", i)
                for index, r in ipairs(a.owner or {}) do
                    if r == selected then
                        local cost = cancelCost(r)
                        if cost > 0 then C().money = C().money - cost; fire("PLAYER_MONEY") end
                        table.remove(a.owner, index)
                        local view = (a.views or {}).owner
                        if view then table.remove(view.rows, i) end
                        a.requests = a.requests or {}
                        a.requests.owner = pageOf("owner", a.owner, view and view.page)
                        break
                    end
                end
            end)
            def("GetAuctionSellItemInfo", function()
                local r = S.auctions.sell
                if r then
                    if r.guid then
                        return r.name, r.texture, r.count, r.qualityID, r.usable, r.price, r.pricePerUnit,
                            r.stackCount, r.totalCount, r.itemID, r.guid
                    end
                    return r.name, r.texture, r.count, r.qualityID, r.usable, r.price, r.pricePerUnit, r.stackCount, r.totalCount, r.itemID
                end
            end)
            local function sellSource(sell)
                local from = sell and sell.from
                local bag = from and C().bags[from.bag]
                local item = bag and bag.slots[from.slot]
                if item == (sell and sell.item) then return item, bag end
            end
            def("ClickAuctionSellItemButton", function()
                local a, c = S.auctions, C()
                if a.open ~= true or a.post then return end
                local cur = c.cursor
                if cur then
                    local from = cur.type == "item" and cur.from
                    if not from or not from.bag or from.bag < 0 or from.bag > 4 then return end
                    local item = st.character.cursorSource(cur, false)
                    if not item or item.locked or item.bound or item.isBound or item.canAuction == false then return end
                    local sell = copy(item)
                    sell.count = cur.split or item.count
                    sell.item, sell.from, sell.itemID, sell.qualityID = item, from, item.id, item.quality
                    sell.stackCount, sell.totalCount = item.maxStack or item.count, item.count
                    a.sell = sell
                    global("ClearCursor")()
                elseif a.sell then
                    local sell = a.sell
                    a.sell = nil
                    if sellSource(sell) then
                        d["C_Container.PickupContainerItem"](sell.from.bag, sell.from.slot)
                    end
                else
                    return
                end
                a.postWarning = nil
                event("NEW_AUCTION_UPDATE")
            end)
            def("GetAuctionDeposit", function(duration, _, _, stackSize, stacks)
                local sell = S.auctions.sell
                if not sell then return 0 end
                stackSize, stacks = stackSize or sell.count, stacks or 1
                if not auctionQuantity(stackSize) or not auctionQuantity(stacks) then return 0 end
                return auctionDeposit(sell.itemID, duration, stackSize * stacks) or 0
            end)
            -- Legacy callers pass the duration alone. The current UI calls GetAuctionDeposit.
            def("CalculateAuctionDeposit", function(duration) return d.GetAuctionDeposit(duration) end)
            def("GetAuctionHouseDepositRate", function() return S.auctions.depositRate or 5 end)
            def("CancelSell", function()
                local a = S.auctions
                local post = a.post
                a.post, a.postWarning = nil, nil
                if post and post.stacks > 1 then event("AUCTION_MULTISELL_FAILURE") end
            end)
            local function completePost(post)
                local a, c = S.auctions, C()
                if a.post ~= post then return end
                local sell = post.sell
                local item, bag = sellSource(sell)
                if not item or item.count < post.size or c.money < post.cost then
                    d.CancelSell()
                else
                    item.count = item.count - post.size
                    if item.count == 0 then bag.slots[sell.from.slot] = nil end
                    sell.count, sell.totalCount = math.min(sell.count, item.count), item.count
                    c.money = c.money - post.cost
                    local listing = {
                        name = sell.name, texture = sell.texture, itemID = sell.itemID, link = sell.link,
                        count = post.size, qualityID = sell.qualityID, usable = sell.usable, hasAllInfo = true,
                        minBid = post.bid, buyoutPrice = post.buyout, saleStatus = 0,
                    }
                    a.owner, a.requests = a.owner or {}, a.requests or {}
                    table.insert(a.owner, listing)
                    local view = a.requests.owner or (a.views or {}).owner
                    a.requests.owner = pageOf("owner", a.owner, view and view.page)
                    post.done = post.done + 1
                    if post.done == post.stacks then a.post = nil end
                    if item.count == 0 then a.sell = nil end
                    if post.cost > 0 then fire("PLAYER_MONEY") end
                    fire("BAG_UPDATE", sell.from.bag)
                    if post.stacks > 1 then event("AUCTION_MULTISELL_UPDATE", post.done, post.stacks) end
                    event("NEW_AUCTION_UPDATE")
                    if a.post == post then _G.C_Timer.After(0, function() completePost(post) end) end
                end
            end
            def("PostAuction", function(bid, buyout, duration, size, stacks, confirm)
                local a, c = S.auctions, C()
                if a.open ~= true or a.post then return false end
                local sell = a.sell
                local item = sellSource(sell)
                local maxBid = global("MAXIMUM_BID_PRICE") or math.huge
                local warning = a.postWarning
                a.postWarning = nil
                if not item or not auctionQuantity(bid) or bid > maxBid
                    or (buyout ~= 0 and (not auctionQuantity(buyout) or buyout < bid or buyout > maxBid))
                    or not auctionQuantity(duration) or duration > 3
                    or not auctionQuantity(size) or size > sell.stackCount or not auctionQuantity(stacks)
                    or size * stacks > item.count then return false end
                local cost = auctionDeposit(sell.itemID, duration, size)
                if not cost or cost < 0 or cost % 1 ~= 0 or cost * stacks > c.money then return false end
                if confirm and (not warning or warning.sell ~= sell or warning.bid ~= bid or warning.buyout ~= buyout
                    or warning.duration ~= duration or warning.size ~= size or warning.stacks ~= stacks or warning.cost ~= cost)
                then return false end
                local post = { sell = sell, bid = bid, buyout = buyout, duration = duration, size = size, stacks = stacks, cost = cost, done = 0 }
                if a.confirmPost and not confirm then
                    a.postWarning = post
                    fire("AUCTION_HOUSE_POST_WARNING")
                    return false
                end
                a.post = post
                if stacks > 1 then event("AUCTION_MULTISELL_START", stacks) end
                _G.C_Timer.After(0, function() completePost(post) end)
                return true
            end)
            def("GetAuctionItemSubClasses", function(classID)
                return unpack((S.auctions.subClasses or {})[classID] or {})
            end)
        else
            def("C_AuctionHouse.MakeItemKey", function(id, level, suffix, species)
                return { itemID = id, itemLevel = level or 0, itemSuffix = suffix or 0, battlePetSpeciesID = species or 0 }
            end)
            def("C_AuctionHouse.IsThrottledMessageSystemReady", ready)
            def("C_AuctionHouse.ReplicateItems", function()
                if ready() then S.auctions.pending = { rows = S.auctions.rows or {} } end
            end)
            def("C_AuctionHouse.GetNumReplicateItems", function() return #(S.auctions.list or {}) end)
            def("C_AuctionHouse.GetReplicateItemInfo", function(i) return info(row("list", i)) end)
            def("C_AuctionHouse.GetReplicateItemTimeLeft", function(i) local r = row("list", i); return r and r.timeLeft end)
            def("C_AuctionHouse.GetReplicateItemBattlePetInfo", function(i) return pet(row("list", i)) end)
            def("C_AuctionHouse.GetReplicateItemLink", function(i) local r = row("list", i); return r and r.link end)
        end
    end

    -- LocalizationDocumentation and DeclensionFrame. Each one-based page expands into separate strings.
    area("locale", nil, {})
    do
        local european = { deDE=true, esES=true, frFR=true, itIT=true, ptBR=true, ptPT=true, ruRU=true }
        st.activeLocale = function() return S.locale.active or "enUS" end
        def("GetOSLocale", function() return S.locale.os or "enUS" end)
        def("IsEuropeanNumbers", function()
            local enabled = S.locale.europeanNumbers
            if enabled ~= nil then return enabled end
            return european[st.activeLocale()] == true
        end)
        def("SetEuropeanNumbers", function(enabled)
            assert(type(enabled) == "boolean", "SetEuropeanNumbers requires a boolean")
            S.locale.europeanNumbers = enabled
        end)
        if client == "forever" then
            def("C_NameUtil.ReplaceSurnameSeparatorWithLinkSeparator", function(name)
                local s = Constants.CharacterNameSeparatorConsts
                return (name:gsub(s.CHARACTERNAME_SURNAME_SEPARATOR, s.CHARACTERNAME_LINK_SEPARATOR))
            end)
            -- The ICU locale can be supplied explicitly when it differs from the WoW locale.
            def("C_Intl.GetCurrentLocale", function()
                return S.locale.intl or (st.activeLocale():gsub("^(%l%l)(%u%u)$", "%1_%2"))
            end)
        end
        -- LocaleDocumentation. The client supplies the ID and the order.
        -- Restricted rows appear only when ignoreLocaleRestrictions is true.
        local setLocale = capi.areas.locale
        capi.areas.locale = function(v)
            if v ~= false then
                assert(type(v) == "table", "locale must be a table or false")
                if v.sortKeys ~= nil then
                    assert(type(v.sortKeys) == "table", "locale.sortKeys needs a locale map")
                    for locale, levels in pairs(v.sortKeys) do
                        assert(type(locale) == "string" and locale ~= "" and type(levels) == "table", "invalid sortKeys locale")
                        for strength, keys in pairs(levels) do
                            assert(nonnegativeInteger(strength) and strength <= 4 and type(keys) == "table", "invalid sortKeys strength")
                            for text, key in pairs(keys) do
                                assert(type(text) == "string" and type(key) == "string" and not key:find("%z"), "invalid sortKeys bytes")
                            end
                        end
                    end
                end
                for _, key in ipairs({ "active", "os", "intl" }) do
                    assert(v[key] == nil or (type(v[key]) == "string" and v[key] ~= ""),
                        "locale." .. key .. " must be a nonempty string")
                end
                assert(v.europeanNumbers == nil or type(v.europeanNumbers) == "boolean",
                    "locale.europeanNumbers must be a boolean")
                if v.available ~= nil then
                    assert(type(v.available) == "table", "locale.available must be a list")
                    local count, last = 0, 0
                    for i, row in pairs(v.available) do
                        assert(type(i) == "number" and i > 0 and i % 1 == 0 and type(row) == "table"
                            and type(row.localeId) == "number" and type(row.localeName) == "string" and row.localeName ~= ""
                            and (row.restricted == nil or type(row.restricted) == "boolean"),
                            "locale.available requires rows with localeId, localeName and optional restricted")
                        count, last = count + 1, math.max(last, i)
                    end
                    assert(count == last, "locale.available must be a dense list")
                end
            end
            return setLocale(v)
        end
        local function locales(all)
            local out = {}
            for _, row in ipairs(S.locale.available or {}) do
                if all or not row.restricted then out[#out+1] = {localeId=row.localeId,localeName=row.localeName} end
            end
            return out
        end
        def("GetAvailableLocaleInfo", locales)
        def("GetAvailableLocales", function(all)
            local out = locales(all)
            for i, row in ipairs(out) do out[i] = row.localeName end
            return unpack(out)
        end)
        local function pages(name, gender, part)
            for _, row in ipairs(S.locale.declensions or {}) do
                if row.name == name and row.gender == gender and (row.part or 0) == (part or 0) then return row.sets end
            end
            return {}
        end
        def("GetNumDeclensionSets", function(name, gender, part) return #pages(name, gender, part) end)
        def("DeclineName", function(name, gender, index, part)
            local names = pages(name, gender, part)[index]
            if names then return unpack(names) end
        end)
        def("LocalizedClassList", function(female)
            local names = (S.locale.classes or {})[female and "female" or "male"]
            return copy(names or global(female and "LOCALIZED_CLASS_NAMES_FEMALE" or "LOCALIZED_CLASS_NAMES_MALE"))
        end)
    end

    -- IntlDocumentation and IntlSharedTypesDocumentation. A small Latin subset, not a system collator.
    -- Whole-string fixtures take priority. Unknown text must not silently pass a normalization test.
    do
        local multi = "[\194-\244][\128-\191]*"
        local decompose, compose = {}, {}
        local function accents(mark, letters, accented)
            local index = 0
            for char in accented:gmatch(multi) do
                index = index + 1
                local pair = letters:sub(index, index) .. string.char(204, mark)
                decompose[char], compose[pair] = pair, char
            end
        end
        accents(128, "AEIOUaeiou", "ÀÈÌÒÙàèìòù")
        accents(129, "AEIOUYaeiouy", "ÁÉÍÓÚÝáéíóúý")
        accents(130, "AEIOUaeiou", "ÂÊÎÔÛâêîôû")
        accents(131, "ANOano", "ÃÑÕãñõ")
        accents(136, "AEIOUYaeiouy", "ÄËÏÖÜŸäëïöüÿ")
        accents(138, "Aa", "Åå")
        accents(167, "Cc", "Çç")
        local compatibility = { ["ﬁ"] = "fi", ["ﬂ"] = "fl", ["ﬀ"] = "ff", ["ﬃ"] = "ffi", ["ﬄ"] = "ffl", ["²"] = "2", ["³"] = "3" }
        local pair = "[A-Za-z]\204[\128-\191]"
        local function normalize(text, form)
            local given = ((S.locale.normalization or {})[form] or {})[text]
            if given ~= nil then return given end
            if form ~= 0 and form ~= 1 and form ~= 2 and form ~= 3 then return end
            local decomposed = text:gsub(multi, decompose)
            if form >= 2 then decomposed = decomposed:gsub(multi, compatibility) end
            local composed = decomposed:gsub(pair, compose)
            if composed:gsub(multi, function(c)
                if decompose[c] or compatibility[c] then return "" end
            end):find("[\128-\255]") then return end
            return form % 2 == 0 and composed or decomposed
        end
        local function fallback(path, ...)
            if st.onDefault then st.onDefault(path, ...) end
        end
        local scoped = {}
        local function textMethod(path, fn)
            scoped[path:sub(8)] = fn
            def(path, function(...)
                local current = d["C_Intl.GetCurrentLocale"]
                return fn(current and current() or st.activeLocale(), ...)
            end)
        end
        local function english(locale)
            return locale == "enUS" or locale == "en_US"
        end
        local function characterBreaks(text)
            local offsets, index = { 1 }, 1
            while index <= #text do
                local unit = text:match("^" .. pair, index)
                if not compose[unit] then
                    unit = text:match("^" .. multi, index) or text:sub(index, index)
                    if unit == "\r" and text:sub(index + 1, index + 1) == "\n" then unit = "\r\n" end
                    if not decompose[unit] and not compatibility[unit] and unit:find("[%z\128-\255]") then return end
                end
                index = index + #unit
                offsets[#offsets + 1] = index
            end
            return offsets
        end
        textMethod("C_Intl.Length", function(locale, text)
            local offsets = characterBreaks(text)
            if offsets then return #offsets - 1 end
            fallback("C_Intl.Length", text)
        end)
        if client == "forever" then
            textMethod("C_Intl.FindBreaks", function(locale, text, kind)
                if kind == 0 then
                    local offsets = characterBreaks(text)
                    if offsets then return offsets end
                elseif kind == 1 and not text:find("[^A-Za-z0-9 ]") then
                    local offsets, index = { 1 }, 1
                    while index <= #text do
                        local unit = text:match("^ +", index) or text:match("^[A-Za-z0-9]+", index)
                        index = index + #unit
                        offsets[#offsets + 1] = index
                    end
                    return offsets
                end
                fallback("C_Intl.FindBreaks", text, kind)
            end)
        end
        local lowercase, uppercase, fold = { ["ẞ"] = "ß", ["ß"] = "ß" }, { ["ß"] = "SS", ["ẞ"] = "ẞ" },
            { ["ß"] = "ss", ["ẞ"] = "ss" }
        for char, decomposed in pairs(decompose) do
            local base, mark = decomposed:sub(1, 1), decomposed:sub(2)
            lowercase[char] = compose[base:lower() .. mark]
            uppercase[char] = compose[base:upper() .. mark]
            fold[char] = lowercase[char]
        end
        local function casing(path, mapping, convert, localeDependent)
            textMethod(path, function(locale, text)
                if (localeDependent and not english(locale))
                    or text:gsub(multi, function(char) return mapping[char] and "" end):find("[%z\128-\255]") then
                    return fallback(path, text)
                end
                return (convert(text):gsub(multi, mapping))
            end)
        end
        casing("C_Intl.ToLower", lowercase, string.lower, true)
        casing("C_Intl.ToUpper", uppercase, string.upper, true)
        casing("C_Intl.FoldCase", fold, string.lower, false)
        textMethod("C_Intl.ToTitle", function(locale, text)
            if not english(locale) or text:find("[^A-Za-z ]") then return fallback("C_Intl.ToTitle", text) end
            return (text:lower():gsub("[A-Za-z]+", function(word) return word:sub(1, 1):upper() .. word:sub(2) end))
        end)
        textMethod("C_Intl.FindStringMatches", function(locale, text, pattern, strength)
            -- English ASCII letter sequences have no multi-byte boundaries or accent variants.
            if not english(locale) or not text:match("^[A-Za-z]+$") or not pattern:match("^[A-Za-z]+$")
                or type(strength) ~= "number" or strength < 0 or strength > 4 or strength % 1 ~= 0 then
                return fallback("C_Intl.FindStringMatches", text, pattern, strength)
            end
            if strength < 2 then text, pattern = text:lower(), pattern:lower() end
            local offsets, start = {}, 1
            while true do
                local first, last = text:find(pattern, start, true)
                if not first then return offsets end
                offsets[#offsets + 1], start = first, last + 1
            end
        end)
        def("C_Intl.Normalize", function(text, form)
            local result = normalize(text, form)
            if result then return result end
            fallback("C_Intl.Normalize", text, form)
        end)
        def("C_Intl.IsNormalized", function(text, form)
            local result = normalize(text, form)
            if not result then fallback("C_Intl.IsNormalized", text, form) end
            return text == result
        end)
        -- Compare each level across the full string before applying the next tie breaker.
        local function weights(text)
            local nfd = normalize(text, 1)
            if not nfd then return end
            local letters = nfd:gsub("[%s%p]", "")
            local bases = letters:gsub("\204[\128-\191]", "")
            if bases:find("[\128-\255]") then return end
            local accentsKey = letters:gsub("[A-Za-z0-9](\204?[\128-\191]?)", function(mark)
                return mark == "" and " " or mark
            end)
            local caseKey = bases:gsub("[A-Za-z]", function(c) return c == c:lower() and "0" or "1" end)
            return { bases:lower(), accentsKey, caseKey, nfd, nfd }
        end
        local function sortKeys(locale, strength)
            return ((S.locale.sortKeys or {})[locale] or {})[strength] or {}
        end
        textMethod("C_Intl.GetSortKey", function(locale, text, strength)
            local key = sortKeys(locale, strength)[text]
            if key then return key end
            fallback("C_Intl.GetSortKey", text, strength)
        end)
        textMethod("C_Intl.CompareStrings", function(locale, left, right, strength)
            if left == right then return 0 end
            local keys = sortKeys(locale, strength)
            if keys[left] and keys[right] then
                if keys[left] == keys[right] then return 0 end
                return keys[left] < keys[right] and -1 or 1
            end
            if locale ~= d["C_Intl.GetCurrentLocale"]() then return fallback("C_Intl.CompareStrings", left, right, strength) end
            local rows = (S.locale.comparisons or {})[strength] or {}
            local direct, reverse = (rows[left] or {})[right], (rows[right] or {})[left]
            if direct then return direct end
            if reverse then return -reverse end
            local a, b = weights(left), weights(right)
            if not a or not b or not strength or strength < 0 or strength > 4 then
                return fallback("C_Intl.CompareStrings", left, right, strength)
            end
            for i = 1, strength + 1 do
                if a[i] ~= b[i] then return a[i] < b[i] and -1 or 1 end
            end
            return 0
        end)
        local ascii = { ["Æ"] = "AE", ["æ"] = "ae", ["Ø"] = "O", ["ø"] = "o", ["ß"] = "ss", ["Ł"] = "L", ["ł"] = "l" }
        local function latinASCII(text, form)
            local nfd = normalize(text:gsub(multi, ascii), form)
            if nfd then return (nfd:gsub("\204[\128-\191]", "")) end
        end
        local quotes = { ["«"] = '"', ["»"] = '"' }
        def("CaseAccentInsensitiveParse", function(text)
            assert(type(text) == "string", "CaseAccentInsensitiveParse requires a string")
            local plain = latinASCII(text:gsub(multi, quotes), 1)
            if plain then return plain:lower() end
            fallback("CaseAccentInsensitiveParse", text)
            return text
        end)
        def("C_Intl.Transliterate", function(text, id)
            local given = ((S.locale.transliterations or {})[id] or {})[text]
            if given ~= nil then return given end
            if id == "Latin-ASCII" then
                local plain = latinASCII(text, 3)
                if plain then return plain end
            end
            fallback("C_Intl.Transliterate", text, id)
        end)

        -- IntlDocumentation and LuaLocaleContextAPI. Only the listed locale
        -- conventions are modeled. WoW's EuropeanNumbers override is separate.
        if client == "forever" then
            local categories = {}
            for category, chars in pairs({
                Po = [[!"#%&'*,./:;?@\]], Ps = "([{", Pe = ")]}", Sc = "$", Pc = "_", Pd = "-",
                Sm = "+<=>|~", Sk = "^`", Zs = " ",
            }) do
                for char in chars:gmatch(".") do categories[char] = category end
            end
            def("C_Intl.GetCharacterProperties", function(text)
                local char = text:match("^" .. multi) or text:sub(1, 1)
                local base = decompose[char] and decompose[char]:sub(1, 1) or char
                local code, trailing = char:byte(1, 2)
                if not code or (code >= 128 and not decompose[char]) then
                    return fallback("C_Intl.GetCharacterProperties", text)
                end
                if trailing then code = (code - 192) * 64 + trailing - 128 end
                local category = base:match("[A-Z]") and "Lu" or base:match("[a-z]") and "Ll"
                    or base:match("[0-9]") and "Nd" or categories[char] or "Cc"
                local letter = category == "Lu" or category == "Ll"
                return { codePoint = code, isAlphabetic = letter, isDigit = category == "Nd",
                    isWhitespace = code == 32 or code >= 9 and code <= 13, generalCategory = category,
                    scriptCode = letter and "Latn" or "Zyyy",
                    blockCode = code < 128 and "ASCII" or code < 256 and "Latin_1_Sup" or "Latin_Ext_A" }
            end)
            local space = " "
            local formats = {
                en_US={",", ".", "", USD="$", EUR="€", GBP="£", JPY="¥"},
                en_GB={",", ".", "", USD="US$", EUR="€", GBP="£", JPY="JP¥"},
                de_DE={".", ",", space, USD="$", EUR="€", GBP="£", JPY="¥"},
                fr_FR={" ", ",", space, USD="$US", EUR="€", GBP="£GB", JPY="JPY"},
            }
            local englishCurrencies = { USD="US Dollar", EUR="Euro", GBP="British Pound", JPY="Japanese Yen" }
            local currencyNames = {
                en_US=englishCurrencies, en_GB=englishCurrencies,
                de_DE={ USD="US-Dollar", EUR="Euro", GBP="Britisches Pfund", JPY="Japanischer Yen" },
                fr_FR={ USD="dollar des États-Unis", EUR="euro", GBP="livre sterling", JPY="yen japonais" },
            }
            textMethod("C_Intl.GetCurrencyName", function(locale, code, style)
                local names = currencyNames[locale]
                if names and code:match("^[A-Z][A-Z][A-Z]$") then
                    if style == 0 or style == 3 or style == 4 then return formats[locale][code] or code end
                    if style == 1 then return formats.en_US[code] or code end
                    if style == 2 then return names[code] or code end
                end
                fallback("C_Intl.GetCurrencyName", code, style)
            end)
            local englishDisplay = { en_US="English (United States)", en_GB="English (United Kingdom)",
                de_DE="German (Germany)", fr_FR="French (France)" }
            local displays = {
                en_US=englishDisplay, en_GB=englishDisplay,
                de_DE={ en_US="Englisch (Vereinigte Staaten)", en_GB="Englisch (Vereinigtes Königreich)",
                    de_DE="Deutsch (Deutschland)", fr_FR="Französisch (Frankreich)" },
                fr_FR={ en_US="anglais (États-Unis)", en_GB="anglais (Royaume-Uni)",
                    de_DE="allemand (Allemagne)", fr_FR="français (France)" },
            }
            textMethod("C_Intl.GetDisplayName", function(locale, displayLocale)
                local name = (displays[displayLocale] or {})[locale]
                if name then return name end
                fallback("C_Intl.GetDisplayName", displayLocale)
            end)
            local defaultRegion = { en="US", fr="FR", de="DE" }
            textMethod("C_Intl.TransformLocale", function(locale, transform)
                local lang, script, region = locale:match("^(%a%a)[_-](%a%a%a%a)[_-](%a%a)$")
                if not lang then lang, region = locale:match("^(%a%a)[_-](%a%a)$") end
                lang = lang or locale:match("^(%a%a)$")
                if not lang then return fallback("C_Intl.TransformLocale", transform) end
                lang, script, region = lang:lower(), script and script:sub(1, 1):upper() .. script:sub(2):lower(),
                    region and region:upper()
                local canonical = lang .. (script and "_" .. script or "") .. (region and "_" .. region or "")
                if transform == 0 then return canonical end
                if transform == 3 then return lang end
                if transform == 4 then return script or "" end
                if transform == 5 then return region or "" end
                if transform == 6 then return "" end
                if transform == 7 then return canonical:match("^(.*)_") or "" end
                if defaultRegion[lang] and (not script or script == "Latn") then
                    if transform == 1 then return lang .. "_Latn_" .. (region or defaultRegion[lang]) end
                    if transform == 2 then return region and region ~= defaultRegion[lang] and lang .. "_" .. region or lang end
                end
                fallback("C_Intl.TransformLocale", transform)
            end)
            -- The simulated default time zone is UTC. Only short date and time patterns are modeled.
            local function shortDateTime(locale, seconds, dateStyle, timeStyle, zone)
                if not formats[locale] or seconds ~= seconds or math.abs(seconds) > 253402300799
                    or (zone ~= "" and zone ~= "UTC" and zone ~= "Etc/UTC" and zone ~= "GMT")
                    or (dateStyle ~= 0 and dateStyle ~= 1) or (timeStyle ~= 0 and timeStyle ~= 1) then return end
                local t = env.calendarAt(math.floor(seconds))
                if not t or t.year < 1 then return end
                local day, time = "", ""
                if dateStyle == 1 then
                    if locale == "en_US" then
                        day = ("%d/%d/%02d"):format(t.month, t.monthDay, t.year % 100)
                    elseif locale == "de_DE" then
                        day = ("%02d.%02d.%02d"):format(t.monthDay, t.month, t.year % 100)
                    else
                        day = ("%02d/%02d/%04d"):format(t.monthDay, t.month, t.year)
                    end
                end
                if timeStyle == 1 then
                    if locale == "en_US" then
                        time = ("%d:%02d %s"):format((t.hour - 1) % 12 + 1, t.minute, t.hour < 12 and "AM" or "PM")
                    else
                        time = ("%02d:%02d"):format(t.hour, t.minute)
                    end
                end
                if day ~= "" and time ~= "" then return day .. (locale == "fr_FR" and " " or ", ") .. time end
                return day .. time
            end
            textMethod("C_Intl.FormatDateTime", function(locale, seconds, dateStyle, timeStyle, zone)
                return shortDateTime(locale, seconds, dateStyle, timeStyle, zone)
                    or fallback("C_Intl.FormatDateTime", seconds, dateStyle, timeStyle, zone)
            end)
            textMethod("C_Intl.FormatDate", function(locale, seconds, style, zone)
                return shortDateTime(locale, seconds, style, 0, zone) or fallback("C_Intl.FormatDate", seconds, style, zone)
            end)
            textMethod("C_Intl.FormatTime", function(locale, seconds, style, zone)
                return shortDateTime(locale, seconds, 0, style, zone) or fallback("C_Intl.FormatTime", seconds, style, zone)
            end)
            local digits = { USD=2, EUR=2, GBP=2, JPY=0 }
            local function render(f, value, places, fixed)
                local whole, fraction = string.format("%."..places.."f", math.abs(value)):match("^(%d+)%.?(%d*)$")
                if not whole then return end
                if not fixed then fraction = fraction:gsub("0+$", "") end
                local first = (#whole - 1) % 3 + 1
                local grouped = whole:sub(1,first) .. whole:sub(first+1):gsub("%d%d%d", f[1].."%0")
                return grouped .. (fraction == "" and "" or f[2]..fraction)
            end
            local function parse(f, text)
                local left, right = text, ""
                local pos = text:find(f[2], 1, true)
                if pos then
                    left, right = text:sub(1,pos-1), text:sub(pos+1)
                    if not right:match("^%d+$") then return end
                end
                if left:find(f[1], 1, true) then
                    local sep = f[1] == "." and "%." or f[1]
                    local head = left:match("^(%d+)")
                    if not head or #head > 3 or left:sub(#head+1):gsub(sep.."%d%d%d", "") ~= "" then return end
                    left = left:gsub(sep, "")
                end
                if left:match("^%d+$") then return tonumber(left.."."..right) end
            end
            local function sign(v) return v < 0 and "-" or "" end
            local function unsigned(text)
                if text:sub(1,1) == "-" then return text:sub(2), -1 end
                return text, 1
            end
            local ops = {}
            function ops.FormatNumber(f, v, style)
                if style ~= 0 and style ~= 1 and style ~= 2 then return end
                local body = render(f, style == 2 and v*100 or v, style == 0 and 3 or 0)
                if body then return sign(v)..body..(style == 2 and f[3].."%" or "") end
            end
            function ops.ParseNumber(f, text, style)
                if style ~= 0 and style ~= 1 and style ~= 2 then return end
                local body, polarity = unsigned(text)
                if style == 2 then
                    local suffix = f[3].."%"
                    if body:sub(-#suffix) ~= suffix then return end
                    body = body:sub(1,-#suffix-1)
                end
                local n = parse(f, body)
                if n then return n*polarity/(style == 2 and 100 or 1) end
            end
            function ops.FormatCurrency(f, v, code)
                if not digits[code] then fallback("C_Intl.FormatCurrency", v, code); return end
                local body = render(f, v, digits[code], true)
                if body then return sign(v)..(f[3] == "" and f[code]..body or body..f[3]..f[code]) end
            end
            function ops.ParseCurrency(f, text)
                local body, polarity = unsigned(text)
                for code in pairs(digits) do
                    local prefix = f[3] == "" and f[code] or ""
                    local suffix = f[3] == "" and "" or f[3]..f[code]
                    if body:sub(1,#prefix) == prefix and body:sub(#body-#suffix+1) == suffix then
                        local n = parse(f, body:sub(#prefix+1,#body-#suffix))
                        if n then return { amount=polarity*n, currencyCode=code } end
                    end
                end
            end
            function ops.SelectPlural(f, n, kind)
                n = math.abs(n)
                if kind == 0 then
                    if f == formats.fr_FR then
                        if n % 1000000 == 0 and n > 0 then return "many" end
                        return n < 2 and "one" or "other"
                    end
                    return n == 1 and "one" or "other"
                elseif kind == 1 then
                    if f == formats.fr_FR then return n == 1 and "one" or "other" end
                    if f == formats.de_DE or n % 100 >= 11 and n % 100 <= 13 then return "other" end
                    return ({ "one", "two", "few" })[n % 10] or "other"
                end
            end
            def("C_Intl.GetCurrencyFractionDigits", function(code)
                if not digits[code] then fallback("C_Intl.GetCurrencyFractionDigits", code) end
                return digits[code] or 0
            end)
            local function call(locale, key, ...)
                local f = formats[locale]
                if f then return ops[key](f, ...) end
                fallback("C_Intl."..key, ...)
            end
            for key in pairs(ops) do
                def("C_Intl."..key, function(...) return call(d["C_Intl.GetCurrentLocale"](), key, ...) end)
            end
            def("C_Intl.CreateLocaleContext", function(locale)
                local context, methods = newproxy(true), {}
                getmetatable(context).__index = methods
                function methods:GetLocale() return locale end
                function methods:SetLocale(id)
                    if type(id) ~= "string" or id == "" then return false end
                    locale = id
                    return true
                end
                for key in pairs(ops) do
                    methods[key] = function(_, ...) return call(locale, key, ...) end
                end
                for key, fn in pairs(scoped) do
                    methods[key] = function(_, ...) return fn(locale, ...) end
                end
                return context
            end)
        end
    end

    -- The professions pages cancel callback containers when the view closes.
    -- Keep callable code outside fixture tables and ignore results from replaced snapshots.
    do
        local callbacks = setmetatable({}, { __mode = "k" })
        local function cancel(handle) callbacks[handle] = nil end
        def("C_FunctionContainers.CreateCallback", function(fn)
            if type(fn) ~= "function" then error("CreateCallback requires a function", 2) end
            local handle = { Cancel = cancel }
            callbacks[handle] = fn
            return handle
        end)

        -- Event.lua uses a cancellable container. Direct registrations pass functions.
        local listeners = {}
        st.eventListeners = listeners
        function st.eventFunction(cb)
            if type(cb) == "function" then return cb end
            return callbacks[cb]
        end
        local function change(event, cb, unit, add)
            if type(event) ~= "string" then error("event name required", 3) end
            event = event:upper()
            if add and not st.eventFunction(cb) then error("event callback required", 3) end
            if add and env.events and not env.events[event] then error("unknown event " .. event, 3) end
            -- Replace the list so registration during delivery starts with the next event.
            local nextList = {}
            for _, row in ipairs(listeners[event] or {}) do
                if row.cb == cb and row.unit == unit then
                    if add then return end
                    row.removed = true
                else
                    nextList[#nextList + 1] = row
                end
            end
            if add then nextList[#nextList + 1] = { cb = cb, unit = unit } end
            listeners[event] = nextList[1] and nextList or nil
        end
        local function unitChange(event, cb, unit, add)
            if type(unit) ~= "string" then error("unit token required", 3) end
            change(event, cb, unit, add)
        end
        def("RegisterEventCallback", function(event, cb) change(event, cb, nil, true) end)
        def("UnregisterEventCallback", function(event, cb) change(event, cb, nil, false) end)
        def("RegisterUnitEventCallback", function(event, cb, unit) unitChange(event, cb, unit, true) end)
        def("UnregisterUnitEventCallback", function(event, cb, unit) unitChange(event, cb, unit, false) end)

        area("orders", nil, {})
        local function api(name, fn) def("C_CraftingOrders." .. name, fn) end
        local function clock() return _G.GetServerTime() end
        local function rows() return S.orders.rows or {} end
        local function player() return _G.UnitGUID("player") end
        local function mine(r) return r.customerGuid ~= nil and r.customerGuid == player() end
        local function state(r)
            local e = _G.Enum.CraftingOrderState
            local s = r.orderState or e.Created
            if s == e.Created or s == e.Claimed then
                if r.expirationTime and r.expirationTime <= clock() then s = e.Expired
                elseif s == e.Claimed and r.claimEndTime and r.claimEndTime <= clock() then s = e.Created end
                if r.orderState == e.Claimed and s ~= e.Claimed then
                    if r.crafterGuid == player() then fire("CRAFTINGORDERS_CLAIMED_ORDER_REMOVED") end
                    r.crafterGuid, r.claimEndTime, r.isFulfillable = nil, nil, false
                end
            end
            r.orderState = s
            return s
        end
        local function available(r)
            return state(r) == _G.Enum.CraftingOrderState.Created and not (S.orders.ignored or {})[r.customerName]
        end
        local function claimed()
            for _, r in ipairs(rows()) do
                if state(r) == _G.Enum.CraftingOrderState.Claimed and r.crafterGuid == player() then return r end
            end
        end
        local function order(id)
            for _, r in ipairs(rows()) do if r.orderID == id then return r end end
        end
        local function option(id)
            for _, r in ipairs(S.orders.options or {}) do if r.skillLineAbilityID == id then return r end end
        end
        local function favorite(id) return (S.orders.favorites or {})[id] == true end
        local function count()
            local n = 0
            for _, on in pairs(S.orders.favorites or {}) do if on then n = n + 1 end end
            return n
        end
        api("GetCraftingOrderTime", clock)
        api("GetClaimedOrder", function() return copy(claimed()) end)
        api("OrderCanBeRecrafted", function(id) local r = order(id); return r ~= nil and r.recraftable == true end)
        api("AreOrderNotesDisabled", function() return S.orders.notesDisabled == true end)
        api("ShouldShowCraftingOrderTab", function() return S.orders.showTab == true or S.orders.skillLineID ~= nil and S.orders.showTab ~= false end)
        api("GetDefaultOrdersSkillLine", function() return S.orders.skillLineID end)
        api("SkillLineHasOrders", function(line)
            for _, r in ipairs(S.orders.options or {}) do if r.skillUpSkillLineID == line then return true end end
            return false
        end)
        api("GetOrderClaimInfo", function(profession)
            return copy((S.orders.claims or {})[profession] or { claimsRemaining = 0 })
        end)
        api("GetPersonalOrdersInfo", function()
            local totals, out = {}, {}
            for _, r in ipairs(rows()) do
                if r.orderType == 2 and r.profession and not mine(r) and available(r) then
                    local p = totals[r.profession]
                    if not p then
                        p = { profession = r.profession, professionName = r.professionName, numPersonalOrders = 0 }
                        totals[r.profession], out[#out + 1] = p, p
                    end
                    p.numPersonalOrders = p.numPersonalOrders + 1
                end
            end
            return out
        end)
        api("UpdateIgnoreList", function()
            local ignored = {}
            for _, name in ipairs((C().social or {}).ignores or {}) do ignored[name] = true end
            S.orders.ignored = ignored
        end)
        for _, role in ipairs({ "Customer", "Crafter" }) do
            local function show(on)
                if (S.orders[role] == true) == on then return end
                S.orders[role] = on
                fire("CRAFTINGORDERS_" .. (on and "SHOW_" or "HIDE_") .. role:upper())
            end
            api("Open" .. role .. "CraftingOrders", function() show(true) end)
            api("Close" .. role .. "CraftingOrders", function() show(false) end)
        end
        api("GetCustomerCategories", function() return copy(S.orders.categories or {}) end)
        api("ParseCustomerOptions", function() S.orders.parsed = true; fire("CRAFTINGORDERS_CUSTOMER_OPTIONS_PARSED") end)
        api("GetNumFavoriteCustomerOptions", count)
        api("HasFavoriteCustomerOptions", function() return count() > 0 end)
        api("IsCustomerOptionFavorited", favorite)
        api("SetCustomerOptionFavorited", function(id, on)
            if favorite(id) == on then return end
            S.orders.favorites = S.orders.favorites or {}
            S.orders.favorites[id] = on or nil
            fire("CRAFTINGORDERS_CUSTOMER_FAVORITES_CHANGED")
        end)
        local qualities = { [0] = "Poor", "Common", "Uncommon", "Rare", "Epic", "Legendary", "Artifact" }
        local function matches(r, q)
            if q.isFavoritesSearch and not favorite(r.spellID) or q.usableOnly and not r.canUse or
                q.upgradesOnly and not r.upgrade or q.uncollectedOnly and r.collected then return false end
            if q.currentExpansionOnly and r.expansionID ~= S.orders.expansionID then return false end
            for k, id in pairs(q.categoryFilters or {}) do if r[k] ~= id then return false end end
            if r.level and (r.level < (q.minLevel or 0) or (q.maxLevel or 0) > 0 and r.level > q.maxLevel) then return false end
            if qualities[r.quality] and q["include" .. qualities[r.quality]] == false then return false end
            return (r.itemName or ""):lower():find((q.searchText or ""):lower(), 1, true)
        end
        api("GetCustomerOptions", function(q)
            local options = {}
            for _, r in ipairs(S.orders.options or {}) do if matches(r, q) then options[#options + 1] = copy(r) end end
            return { options = options, extraColumnType = S.orders.extraColumnType or 0 }
        end)
        local function canOrder(id)
            local r = option(id)
            return r ~= nil and r.canOrder ~= false
        end
        api("CanOrderSkillAbility", canOrder)
        api("CalculateCraftingOrderPostingFee", function(id, kind, duration)
            local r = option(id) or {}
            return ((r.fees or {})[kind] or {})[duration] or r.fee or 0
        end)
        api("PlaceNewOrder", function(info)
            local o, r, result = S.orders, option(info.skillLineAbilityID), _G.Enum.CraftingOrderResult
            local function reply(code) fire("CRAFTINGORDERS_ORDER_PLACEMENT_RESPONSE", code) end
            if not r then return reply(result.InvalidRecipe) end
            if not canOrder(info.skillLineAbilityID) then return reply(result.CannotBeOrdered) end
            if o.notesDisabled and (info.customerNotes or "") ~= "" then return reply(result.InvalidNotes) end
            if o.placementResult and o.placementResult ~= result.Ok then return reply(o.placementResult) end
            local id = o.nextID or 1
            while order(id) do id = id + 1 end
            o.nextID, o.rows = id + 1, o.rows or {}
            local duration = (o.durations or {})[info.orderDuration]
            o.rows[#o.rows + 1] = { orderID = id, orderState = _G.Enum.CraftingOrderState.Created,
                spellID = r.spellID, skillLineAbilityID = r.skillLineAbilityID, profession = r.professionID, itemID = r.itemID,
                orderType = info.orderType, tipAmount = info.tipAmount, customerNotes = info.customerNotes, customerGuid = player(),
                reagents = copy(info.reagentInfos), minQuality = info.minCraftingQualityID, isRecraft = info.recraftItem ~= nil,
                expirationTime = duration and clock() + duration }
            reply(result.Ok)
        end)
        api("CancelOrder", function(id)
            local r, result = order(id), _G.Enum.CraftingOrderResult
            local ok = r and mine(r) and available(r)
            if ok then r.orderState = _G.Enum.CraftingOrderState.Canceled end
            fire("CRAFTINGORDERS_ORDER_CANCEL_RESPONSE", ok and result.Ok or result.CannotCancel)
        end)
        -- Claim, craft and fulfill are distinct responses. No ordinary recipe
        -- inventory changes or actual commission payments for fixture orders.
        local function transition(op, id, profession, note, spell, casts)
            local r, e, code = order(id), _G.Enum.CraftingOrderState, _G.Enum.CraftingOrderResult
            local function reply(result) fire("CRAFTINGORDERS_" .. op .. "_ORDER_RESPONSE", result, id) end
            if not r then return reply(code.MissingOrder) end
            if state(r) == e.Expired then return reply(code.Expired) end
            if profession and r.profession and r.profession ~= profession then return reply(code.InvalidRecipe) end
            local quota = r.orderType == 0 and (S.orders.claims or {})[profession or r.profession]
            if op == "CLAIM" then
                if mine(r) then return reply(code.CannotClaimOwnOrder) end
                if claimed() then return reply(code.AlreadyClaimed) end
                if not available(r) then return reply(code.CannotClaim) end
                -- CrafterOrderView compares remaining seconds to the live census constant.
                local stale = r.expirationTime and r.expirationTime - clock() <= _G.Constants.ProfessionConsts.PUBLIC_CRAFTING_ORDER_STALE_THRESHOLD
                if r.orderType == 0 and not stale and (not quota or (quota.claimsRemaining or 0) <= 0) then
                    return reply(code.OutOfPublicOrderCapacity)
                end
                if r.spellID then
                    local info = _G.C_TradeSkillUI.GetRecipeInfo(r.spellID)
                    if not info or not info.learned or (r.skillLineAbilityID and info.skillLineAbilityID ~= r.skillLineAbilityID) then
                        return reply(code.InvalidRecipe)
                    end
                end
                if r.isRecraft and not r.recraftable then return reply(code.CannotRecraft) end
                r.orderState, r.crafterGuid, r.isFulfillable = e.Claimed, player(), false
                if S.orders.claimDuration then r.claimEndTime = clock() + S.orders.claimDuration end
                fire("CRAFTINGORDERS_CLAIMED_ORDER_ADDED")
            elseif op == "REJECT" then
                if mine(r) or r.orderType ~= 2 or not available(r) then return reply(code.CannotReject) end
                r.orderState, r.crafterNote = e.Rejected, note
            elseif claimed() ~= r then return reply(code.NotClaimed)
            elseif op == "CRAFT" then
                if r.isFulfillable then return reply(code.AlreadyCrafted) end
                if (casts or 1) ~= 1 or r.spellID ~= spell or r.canCraft == false then return reply(code.CannotCraft) end
                r.isFulfillable = true
                fire("CRAFTINGORDERS_CLAIMED_ORDER_UPDATED", id)
            else
                if op == "RELEASE" then
                    if r.isFulfillable then return reply(code.CannotRelease) end
                    r.orderState, r.crafterGuid = e.Created, nil
                else
                    if not r.isFulfillable then return reply(code.NotCrafted) end
                    r.orderState, r.crafterNote = e.Fulfilled, note
                    if quota then quota.claimsRemaining = math.max(0, (quota.claimsRemaining or 0) - 1) end
                end
                r.claimEndTime = nil
                fire("CRAFTINGORDERS_CLAIMED_ORDER_REMOVED")
            end
            reply(code.Ok)
        end
        api("ClaimOrder", function(id, prof) transition("CLAIM", id, prof) end)
        api("ReleaseOrder", function(id, prof) transition("RELEASE", id, prof) end)
        api("RejectOrder", function(id, note, prof) transition("REJECT", id, prof, note) end)
        api("FulfillOrder", function(id, note, prof) transition("FULFILL", id, prof, note) end)
        capi.craftOrder = function(id, spell, casts) transition("CRAFT", id, nil, nil, spell, casts) end

        -- CrafterOrderPage requests buckets first and flat rows for a recipe.
        -- The caller appends later pages using the zero-based offset.
        local sortKeys = { [0] = "itemName", "tipAmountAvg", "tipAmountMax", "numAvailable",
            "reagentState", "tipAmount", "expirationTime", "orderState" }
        local function compare(a, b, spec)
            if not spec then return end
            local k = sortKeys[spec.sortType]
            local x, y = a[k], b[k]
            if x == y then return end
            if x == nil or y == nil then return y == nil end
            if spec.reversed then return x > y end
            return x < y
        end
        local function page(o, q, own, grouped)
            local result, buckets = {}, {}
            for _, r in ipairs(rows()) do
                local ability = r.skillLineAbilityID
                if own then
                    if mine(r) then state(r); result[#result + 1] = r end
                elseif available(r) and (not q.profession or not r.profession or q.profession == r.profession)
                    and (not q.orderType or r.orderType == q.orderType)
                    and (not q.searchFavorites or favorite(r.spellID))
                    and (not q.selectedSkillLineAbility or q.selectedSkillLineAbility == ability) then
                    if grouped and ability then
                        local b = buckets[ability]
                        if not b then
                            b = { skillLineAbilityID = ability, itemID = r.itemID, spellID = r.spellID, itemName = r.itemName,
                                tipAmountMax = 0, tipAmountAvg = 0, numAvailable = 0 }
                            buckets[ability], result[#result + 1] = b, b
                        end
                        local tip = r.tipAmount or 0
                        b.numAvailable, b.tipAmountAvg = b.numAvailable + 1, b.tipAmountAvg + tip
                        b.tipAmountMax = math.max(b.tipAmountMax, tip)
                    elseif not grouped then result[#result + 1] = r end
                end
            end
            for _, b in pairs(buckets) do b.tipAmountAvg = math.floor(b.tipAmountAvg / b.numAvailable) end
            if q.primarySort then
                table.sort(result, function(a, b)
                    local less = compare(a, b, q.primarySort)
                    if less == nil then less = compare(a, b, q.secondarySort) end
                    if less ~= nil then return less end
                    return (a.orderID or a.skillLineAbilityID) < (b.orderID or b.skillLineAbilityID)
                end)
            end
            local out, offset = {}, q.offset or 0
            local last = offset + (o.pageSize or #result)
            for i = offset + 1, math.min(last, #result) do out[#out + 1] = copy(result[i]) end
            return out, last < #result
        end
        local function request(key, input)
            local o, handle = S.orders, input.callback
            local q = { orderType = input.orderType, selectedSkillLineAbility = input.selectedSkillLineAbility,
                searchFavorites = input.searchFavorites, profession = input.profession, offset = input.offset or 0,
                primarySort = copy(input.primarySort), secondarySort = copy(input.secondarySort) }
            local own = key == "myOrders"
            local grouped = key == "crafterOrders" and q.orderType == 0 and not q.selectedSkillLineAbility
            if grouped then key = "buckets" end
            _G.C_Timer.After(0, function()
                local callback = callbacks[handle]
                if S.orders ~= o or handle and not callback then return end
                local records, more = page(o, q, own, grouped)
                o[key] = records
                if callback then
                    local ok = _G.Enum.CraftingOrderResult.Ok
                    if own then callback(ok, more, q.offset, true)
                    else callback(ok, q.orderType, grouped, more, q.offset, true) end
                end
            end)
        end
        api("RequestCrafterOrders", function(q) request("crafterOrders", q) end)
        api("RequestCustomerOrders", function(q) request("customerOrders", q) end)
        api("ListMyOrders", function(q) request("myOrders", q) end)
        api("GetCrafterBuckets", function() return copy(S.orders.buckets or {}) end)
        api("GetCrafterOrders", function() return copy(S.orders.crafterOrders or {}) end)
        api("GetCustomerOrders", function() return copy(S.orders.customerOrders or {}) end)
        api("GetMyOrders", function() return copy(S.orders.myOrders or {}) end)
    end

    -- BarberShopDocumentation, Blizzard_CustomizationUI and Classic BarberShopUI.
    -- Choice IDs are API inputs. The category arrays expose one-based indices.
    S.barber = {}
    capi.areas.barber = function(v)
        if v ~= false and (type(v) ~= "table" or v.open ~= nil and type(v.open) ~= "boolean") then
            error("barber needs a table with optional boolean open or false", 0)
        end
        local wasOpen = S.barber.open == true
        S.barber = copy(v or {})
        if wasOpen ~= (S.barber.open == true) then
            return { { wasOpen and "BARBER_SHOP_CLOSE" or "BARBER_SHOP_OPEN", n = 1 } }
        end
    end
    do
        local function api(name, fn) def("C_BarberShop." .. name, fn) end
        local function each(fn)
            for _, cat in ipairs(S.barber.categories or {}) do
                for _, o in ipairs(cat.options or {}) do fn(o) end
            end
        end
        local function option(id, legacy)
            local found
            each(function(o)
                if (legacy and (o.customizationType or o.id) or o.id) == id then found = o end
            end)
            return found
        end
        local function character() return S.barber.character or {} end
        local function sex() return S.barber.sex or character().sex end
        local function current(o) return (S.barber.selected or {})[o.id] or o.currentChoiceIndex end
        local function changed() return next(S.barber.selected or {}) ~= nil or sex() ~= character().sex end
        local function cost()
            local b = S.barber
            if not changed() then return 0 end
            if b.cost then return b.cost end
            local total = sex() ~= character().sex and b.sexCost or 0
            each(function(o)
                if current(o) ~= o.currentChoiceIndex then total = total + (o.choices[current(o)].cost or 0) end
            end)
            return total
        end
        local function eligible(c) return not c.isLocked and not c.ineligibleChoice end
        local function selectChoice(o, i, preview)
            local b = S.barber
            if not eligible(o.choices[i]) then return end
            if preview then
                b.preview = b.preview or {}
                b.preview[o.id] = i
                return
            end
            if b.preview then b.preview[o.id] = nil end
            b.selected = b.selected or {}
            if i == o.currentChoiceIndex then b.selected[o.id] = nil else b.selected[o.id] = i end
            fire("BARBER_SHOP_COST_UPDATE")
        end
        local function choose(id, choice, preview)
            local o = option(id)
            for i, c in ipairs(o and o.choices or {}) do if c.id == choice then selectChoice(o, i, preview); return end end
        end
        local function cycle(o, step)
            if not o then return end
            local n = #(o.choices or {})
            for k = 1, n do
                local i = ((current(o) or 1) - 1 + step * k) % n + 1
                if eligible(o.choices[i]) then selectChoice(o, i); return end
            end
        end
        api("GetAvailableCustomizations", function()
            local cats = copy(S.barber.categories or {})
            for _, cat in ipairs(cats) do
                for _, o in ipairs(cat.options or {}) do o.currentChoiceIndex = (S.barber.preview or {})[o.id] or current(o) end
            end
            return cats
        end)
        api("GetCurrentCharacterData", function()
            local data = copy(character())
            data.sex = sex()
            return data
        end)
        api("SetSelectedSex", function(v) S.barber.sex = v; fire("BARBER_SHOP_COST_UPDATE") end)
        api("IsViewingNativeSex", function() return sex() == character().sex end)
        api("IsViewingVisibleSex", function(v) return sex() == v end)
        api("IsValidCustomizationType", function(id) return option(id, true) ~= nil end)
        api("GetCustomizationTypeInfo", function(id)
            local o = option(id, true)
            if not o then return end
            local c = (o.choices or {})[current(o)]
            return o.name, c and c.name, current(o) == o.currentChoiceIndex
        end)
        api("CycleCharCustomization", function(id, forward) cycle(option(id, true), forward and 1 or -1) end)
        api("RandomizeCustomizationChoices", function() each(function(o) cycle(o, 1) end) end)
        api("PreviewCustomizationChoice", function(id, choice) choose(id, choice, true) end)
        api("SetCustomizationChoice", function(id, choice) choose(id, choice, false) end)
        api("ClearPreviewChoices", function() S.barber.preview = nil end)
        api("GetCurrentCost", cost)
        api("GetBarbersChoiceCost", function() return S.barber.barbersChoiceCost or cost() end)
        api("HasAnyChanges", changed)
        local function reset()
            local b = S.barber
            b.selected, b.preview, b.sex = nil, nil, nil
            fire("BARBER_SHOP_COST_UPDATE")
        end
        api("ResetCustomizationChoices", reset)
        api("Cancel", function() S.barber.open = false; reset(); fire("BARBER_SHOP_CLOSE") end)
        api("ApplyCustomizationChoices", function()
            local b, c, price = S.barber, C(), cost()
            if b.canApply == false or price < 0 or price > (c.money or 0) then fire("BARBER_SHOP_RESULT", false); return false end
            if not changed() then return false end
            if price > 0 then c.money = c.money - price; fire("PLAYER_MONEY") end
            each(function(o) o.currentChoiceIndex = current(o) end)
            b.character = character()
            b.character.sex = sex()
            reset()
            fire("BARBER_SHOP_APPEARANCE_APPLIED")
            fire("BARBER_SHOP_RESULT", true)
            return true
        end)
        api("HasCustomizationFeature", function(mask) return bit.band(S.barber.features or 0, mask) ~= 0 end)
        api("HasAlteredForm", function() return S.barber.hasAlteredForm == true end)
        api("IsViewingAlteredForm", function() return S.barber.altered == true end)
        api("SetViewingAlteredForm", function(on) S.barber.altered = S.barber.hasAlteredForm and on or false end)
        api("GetViewingChrModel", function() return S.barber.model end)
        api("SetViewingChrModel", function(id, form) S.barber.model, S.barber.form = id, form end)
        api("SetViewingShapeshiftForm", function(form) S.barber.form = form end)
        api("SetModelDressState", function(dressed) S.barber.dressed = dressed end)
        api("SetPortraitTexture", function(texture, race, sexID)
            local portrait = (S.barber.portraits or {})[race]
            if portrait and portrait[sexID] then texture:SetTexture(portrait[sexID]) end
        end)
        local function zoom(v) S.barber.zoom = v; fire("BARBER_SHOP_CAMERA_VALUES_UPDATED") end
        api("GetCurrentCameraZoom", function() return S.barber.zoom or 0 end)
        api("SetCameraZoomLevel", function(v, keep) if not keep or not S.barber.customZoom then S.barber.customZoom = nil; zoom(v) end end)
        api("ZoomCamera", function(delta) S.barber.customZoom = true; zoom((S.barber.zoom or 0) + delta) end)
        api("SetCameraDistanceOffset", function(v) S.barber.distanceOffset = v end)
        api("RotateCamera", function(delta) S.barber.rotation = (S.barber.rotation or 0) + delta end)
        api("ResetCameraRotation", function() S.barber.rotation = 0 end)
        local function mark(id)
            S.barber.seen = S.barber.seen or {}
            S.barber.seen[id] = true
        end
        api("MarkCustomizationChoiceAsSeen", mark)
        api("MarkCustomizationOptionAsSeen", function(id)
            local o = option(id)
            for _, c in ipairs(o and o.choices or {}) do mark(c.id) end
        end)
        api("SaveSeenChoices", function()
            local seen = S.barber.seen or {}
            for _, cat in ipairs(S.barber.categories or {}) do
                cat.hasNewChoices = false
                for _, o in ipairs(cat.options or {}) do
                    o.hasNewChoices = false
                    for _, c in ipairs(o.choices or {}) do
                        if seen[c.id] then c.isNew = false end
                        if c.isNew then o.hasNewChoices, cat.hasNewChoices = true, true end
                    end
                end
            end
            S.barber.seen = nil
        end)
    end

    -- Blizzard_TransmogShared uses separate source IDs for the base item,
    -- applied appearance and pending edit. An empty appearance is NoTransmogID.
    do
        local function source(id) return (S.transmog.sources or {})[id] or {} end
        def("C_Transmog.IsAtTransmogNPC", function() return S.transmog.atNPC == true end)
        def("C_Transmog.GetItemIDForSource", function(id) return source(id).itemID end)
        def("C_Transmog.CanHaveSecondaryAppearanceForSlotID", function(slot)
            return slot == 3 or slot == 16
        end)
        local slots = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 16, 17, 18, 15, 16, [19] = 19, [20] = 5,
            [21] = 16, [22] = 17, [23] = 17, [25] = 18, [26] = 18 }
        def("C_Transmog.GetSlotForInventoryType", function(inv) return slots[inv] end)
        def("C_Transmog.ExtractTransmogIDList", function(input)
            local ids = {}
            for part in (input .. ","):gmatch("([^,]*),") do
                if not part:match("^%s*%-?%d+%s*$") then return {} end
                ids[#ids + 1] = tonumber(part)
            end
            return ids
        end)
        def("C_Transmog.GetSlotVisualInfo", function(loc)
            local item = C().equipment[loc.slotID] or {}
            local t = item.transmog or {}
            local key = loc.type == 1 and "illusionID" or loc.modification == 1 and "secondaryAppearanceID" or "appearanceID"
            local function id(row) return row and (row[key] or key == "appearanceID" and row.sourceID) or 0 end
            local base = id(t.base or t)
            local applied = id(t.applied)
            local pending = id((S.transmog.pending or {})[loc.slotID] or t.pending)
            return { baseSourceID = base, baseVisualID = source(base).visualID or 0,
                appliedSourceID = applied, appliedVisualID = source(applied).visualID or 0,
                pendingSourceID = pending, pendingVisualID = source(pending).visualID or 0,
                hasUndo = t.hasUndo == true, isHideVisual = t.isHideVisual == true, itemSubclass = item.subClassID or item.subclassID }
        end)
        def("C_Transmog.GetAllSetAppearancesByID", function(id)
            local set = (S.transmog.sets or {})[id]
            if not set then return end
            local rows, keys = {}, {}
            for slot in pairs(set.slots or {}) do keys[#keys + 1] = slot end
            table.sort(keys)
            for _, slot in ipairs(keys) do
                for _, sid in ipairs(set.slots[slot]) do
                    local s = source(sid)
                    rows[#rows + 1] = { itemID = s.itemID, itemModifiedAppearanceID = sid, invSlot = slot, invType = s.invType }
                end
            end
            return rows
        end)
    end

    -- UserFeedbackDocumentation. Keep only the request flags, never report text.
    capi.areas.userFeedback = function(v)
        if v == false then S.userFeedback = nil; return end
        assert(type(v) == "table" and (v.bugSuccess == nil or type(v.bugSuccess) == "boolean")
            and (v.suggestionSuccess == nil or type(v.suggestionSuccess) == "boolean"),
            "userFeedback needs boolean results or false")
        S.userFeedback = { bugSuccess = v.bugSuccess, suggestionSuccess = v.suggestionSuccess }
    end
    def("C_UserFeedback.SubmitBug", function(text, suppress)
        local feedback = S.userFeedback
        if not feedback or type(text) ~= "string"
            or (_G.issecretvalue and (_G.issecretvalue(text) or _G.issecretvalue(suppress)))
            or (suppress ~= nil and type(suppress) ~= "boolean") then return false end
        feedback.suppressNotification = suppress == true
        return feedback.bugSuccess == true
    end)
    def("C_UserFeedback.SubmitSuggestion", function(text)
        local feedback = S.userFeedback
        if not feedback or type(text) ~= "string" or (_G.issecretvalue and _G.issecretvalue(text)) then return false end
        feedback.suggestionRequested = true
        return feedback.suggestionSuccess == true
    end)
    if client == "forever" then
        def("C_Browser.CloseFullscreenBrowser", function() S.fullscreenBrowserCloseRequested = true end)
    end

    -- PreferredPlaySettings.lua, AlliedRacesFrameDocumentation and Deprecated_AutoComplete.lua.
    area("account", nil, {})
    do
        -- GameDialogDefs sets this before Logout. HardcoreFrames reads it on the next screen.
        local pending
        def("C_Reincarnation.StartReincarnation", function(guid, name, class, level)
            pending = { guid, name, class, level }
        end)
        def("C_Reincarnation.IsReincarnating", function() return pending ~= nil end)
        def("C_Reincarnation.GetReincarnatingCharacter", function()
            if pending then return unpack(pending, 1, 4) end
        end)
        def("C_Reincarnation.StopReincarnation", function() pending = nil end)
        -- WowSurveyUI accepts the survey invitation by requesting a browser open.
        def("C_WowSurvey.OpenSurvey", function() S.surveyOpenRequested = true end)
        -- Shared menu and chat gates read this before the kiosk panel loads.
        def("Kiosk.IsEnabled", function() return S.account.kioskEnabled == true end)
        local function kioskSession()
            return (S.account.kioskEnabled == true and S.account.kioskSession) or {}
        end
        -- Both AccountLogin files unpack three fields. Only a boolean enters
        -- the fixture. Never read login details from the host or account.
        def("Kiosk.GetKioskLoginInfo", function(...)
            local available = kioskSession().loginAvailable
            if available == nil or select("#", ...) ~= 0 then
                if st.onEmpty then st.onEmpty("Kiosk.GetKioskLoginInfo") end
                return
            end
            if st.onChosen then st.onChosen("Kiosk.GetKioskLoginInfo") end
            if available then return "fixture-account", "fixture-placeholder", "realm.invalid" end
        end)
        -- The kiosk UI requests an action. Only record intent in an opted-in snapshot.
        local function kioskRequest(path, key, value, ...)
            local session = S.account.kioskSession
            if S.account.kioskEnabled == true and type(session) == "table" and value then
                session[key] = value
                if st.onChosen then st.onChosen(path) end
            elseif st.onEmpty then st.onEmpty(path, ...) end
        end
        def("Kiosk.StartSession", function(...)
            local request
            if client == "era" and select("#", ...) == 0 then
                request = {}
            elseif client == "forever" and select("#", ...) == 1 then
                local durationSeconds = ...
                if type(durationSeconds) == "number" and not (_G.issecretvalue and _G.issecretvalue(durationSeconds))
                    and durationSeconds >= 0 and durationSeconds < math.huge then
                    request = { durationSeconds = durationSeconds }
                end
            end
            return kioskRequest("Kiosk.StartSession", "startRequest", request, ...)
        end)
        def("Kiosk.IsExpired", function() return kioskSession().isExpired == true end)
        def("Kiosk.IsCompetitiveModeEnabled", function() return kioskSession().isCompetitive == true end)
        if client == "era" then
            def("Kiosk.IsInLobby", function() return kioskSession().isInLobby == true end)
            -- Housing Glue and CharacterCreate use the optional template index.
            def("Kiosk.GetCharacterTemplateSetIndex", function() return kioskSession().templateSetIndex end)
        elseif client == "forever" then
            -- Gamescom2025 Game.lua reads these flags before updating its splash.
            def("Kiosk.IsInLobby", function() return kioskSession().isInLobby end)
            def("Kiosk.IsHousingResetPending", function() return kioskSession().isHousingResetPending end)
            -- Gamescom2025 Game.lua requests both on world entry.
            def("Kiosk.EnableGodMode", function(...)
                return kioskRequest("Kiosk.EnableGodMode", "godModeRequested", select("#", ...) == 0, ...)
            end)
            def("Kiosk.RequestHousingReset", function(...)
                local allowed = select("#", ...) == 0 and kioskSession().isHousingResetPending == false
                return kioskRequest("Kiosk.RequestHousingReset", "housingResetRequested", allowed, ...)
            end)
            -- ReadinessCheck and BlizzCon2026 Glue use template IDs keyed by experience.
            def("Kiosk.GetCharacterTemplateSetID", function(experience)
                return (kioskSession().templateSetIDs or {})[experience]
            end)
            def("Kiosk.IsSessionActive", function() return kioskSession().isActive == true end)
            def("Kiosk.IsSessionTimed", function() return kioskSession().isTimed == true end)
            def("Kiosk.GetSecondsRemaining", function() return kioskSession().secondsRemaining end)
            def("Kiosk.GetSessionDuration", function(experience)
                return (kioskSession().durations or {})[experience]
            end)
            def("C_BlizzCon2026.IsActive", function() return kioskSession().blizzCon ~= nil end)
            def("C_BlizzCon2026.GetExperience", function()
                return (kioskSession().blizzCon or {}).experience
            end)
            def("C_BlizzCon2026.SetExperience", function(experience)
                local bc = kioskSession().blizzCon
                if not bc or (_G.issecretvalue and _G.issecretvalue(experience)) then return end
                local kinds = Enum.Bc26Experience
                if experience == kinds.Dungeon or experience == kinds.Skyborne then bc.experience = experience end
            end)
            def("C_BlizzCon2026.IsColdSwapFeatureEnabled", function()
                return (kioskSession().blizzCon or {}).coldSwapEnabled == true
            end)
        end
        if client == "forever" then
            -- SubscriptionInterstitialUI sends one response enum. Never open a product or URL.
            def("SendSubscriptionInterstitialResponse", function(response, ...)
                local prompt, kind = S.account.subscriptionInterstitial, Enum.SubscriptionInterstitialResponseType
                if prompt == nil or select("#", ...) ~= 0 or (_G.issecretvalue and _G.issecretvalue(response)) then return end
                if response == kind.Clicked or response == kind.Closed or response == kind.WebRedirect then
                    S.subscriptionResponse = { interstitial = prompt, response = response }
                end
            end)
        end
        -- CharacterSelect and AccountSaveUI read the account flags after each status update.
        local function saveState() return S.account.save or {} end
        local setAccount = capi.areas.account
        local function racialAbility(row)
            return type(row) == "table" and type(row.name) == "string" and type(row.description) == "string" and nonnegativeInteger(row.icon)
        end
        capi.areas.account = function(v)
            if v ~= false and (type(v) ~= "table" or (v.save ~= nil and type(v.save) ~= "table")) then
                error("st.capi.set: account must be a table with an optional save table, or false", 0)
            end
            if client == "era" then
                assert(not v or v.suppressedProducts == nil or nonnegativeInteger(v.suppressedProducts),
                    "account.suppressedProducts needs a nonnegative integer")
            end
            assert(not v or v.kioskEnabled == nil or type(v.kioskEnabled) == "boolean",
                "account.kioskEnabled needs a boolean")
            local kiosk = v and v.kioskSession
            if kiosk ~= nil and kiosk ~= false then
                assert(type(kiosk) == "table", "account.kioskSession needs a table")
                for _, key in ipairs({"isExpired", "isCompetitive", "isInLobby", "isActive", "isTimed", "loginAvailable"}) do
                    assert(kiosk[key] == nil or type(kiosk[key]) == "boolean", "account.kioskSession." .. key .. " needs a boolean")
                end
                if client == "era" then
                    assert(kiosk.templateSetIndex == nil or nonnegativeInteger(kiosk.templateSetIndex),
                        "account.kioskSession.templateSetIndex needs a nonnegative integer")
                elseif client == "forever" then
                    local kinds = Enum.KioskExperience
                    assert(kiosk.isHousingResetPending == nil or type(kiosk.isHousingResetPending) == "boolean",
                        "account.kioskSession.isHousingResetPending needs a boolean")
                    if kiosk.templateSetIDs ~= nil then
                        assert(type(kiosk.templateSetIDs) == "table", "account.kioskSession.templateSetIDs needs a map")
                        for experience, id in pairs(kiosk.templateSetIDs) do
                            assert((experience == kinds.One or experience == kinds.Two) and nonnegativeInteger(id) and id > 0,
                                "account.kioskSession.templateSetIDs needs KioskExperience keys and positive IDs")
                        end
                    end
                    local seconds = kiosk.secondsRemaining
                    assert(seconds == nil or (type(seconds) == "number" and seconds >= 0 and seconds < math.huge),
                        "account.kioskSession.secondsRemaining needs nonnegative seconds")
                    if kiosk.durations ~= nil then
                        assert(type(kiosk.durations) == "table", "account.kioskSession.durations needs a map")
                        for experience, duration in pairs(kiosk.durations) do
                            assert((experience == kinds.One or experience == kinds.Two)
                                and type(duration) == "number" and duration >= 0 and duration < math.huge,
                                "account.kioskSession.durations needs KioskExperience keys and nonnegative seconds")
                        end
                    end
                    local bc = kiosk.blizzCon
                    if bc ~= nil then
                        local kinds = Enum.Bc26Experience
                        assert(type(bc) == "table" and (bc.experience == kinds.Dungeon or bc.experience == kinds.Skyborne)
                            and (bc.coldSwapEnabled == nil or type(bc.coldSwapEnabled) == "boolean"),
                            "account.kioskSession.blizzCon needs a Bc26Experience and optional coldSwapEnabled boolean")
                    end
                end
            end
            local interstitial = v and v.subscriptionInterstitial
            local previousInterstitial = S.account.subscriptionInterstitial
            local previousPreferredPlay = S.account.preferredPlay
            local oldScenes = type(S.account.warbandScenes) == "table" and S.account.warbandScenes.entries
            if client == "forever" and v ~= false and interstitial ~= nil then
                local limits = Enum.SubscriptionInterstitialTypeMeta
                assert(nonnegativeInteger(interstitial) and interstitial <= limits.MaxValue,
                    "account.subscriptionInterstitial needs a SubscriptionInterstitialType")
            end
            if client == "forever" and v ~= false and v.alliedRaceAbilities ~= nil then
                if type(v.alliedRaceAbilities) ~= "table" then error("account.alliedRaceAbilities needs a race ID map", 0) end
                for id, entries in pairs(v.alliedRaceAbilities) do
                    if not nonnegativeInteger(id) or id == 0 then error("account.alliedRaceAbilities needs a race ID map", 0) end
                    checkedList(entries, racialAbility, "allied race abilities need a list of name, description and icon records")
                end
            end
            local before = saveState()
            local save = v and v.save
            if save and save.result ~= nil then
                local limits = Enum.AccountExportResultMeta
                assert(nonnegativeInteger(save.result) and save.result <= limits.MaxValue and not save.inProgress,
                    "account.save needs a completed AccountExportResult")
                if save.result == Enum.AccountExportResult.Success then
                    assert(type(save.outputFolderPath) == "string" and type(save.outputFilePath) == "string",
                        "account.save success needs output paths")
                end
            end
            local events = setAccount(v)
            if client == "forever" and S.account.kioskSession then
                S.account.kioskSession.godModeRequested = nil
            end
            local after = saveState()
            if before.inProgress and after.result ~= nil then
                events[#events + 1] = { "ACCOUNT_SAVE_RESULT", after.result, after.outputFolderPath, after.outputFilePath, n = 4 }
            end
            if (before.enabled == true) ~= (after.enabled == true) then
                events[#events + 1] = { "ACCOUNT_SAVE_ENABLED_UPDATE", n = 1 }
            end
            if (before.locked == true) ~= (after.locked == true) then
                events[#events + 1] = { "ACCOUNT_LOCKED_POST_SAVE_UPDATE", n = 1 }
            end
            if client == "forever" then
                if v ~= false and interstitial ~= nil and interstitial ~= previousInterstitial then
                    events[#events + 1] = { "SHOW_SUBSCRIPTION_INTERSTITIAL", interstitial, n = 2 }
                end
                local scenes = S.account.warbandScenes
                if type(oldScenes) == "table" and type(scenes) == "table" and type(scenes.entries) == "table" then
                    local added = {}
                    for id, row in pairs(scenes.entries) do
                        if nonnegativeInteger(id) and id > 0 and type(row) == "table" and row.owned == true
                            and (type(oldScenes[id]) ~= "table" or oldScenes[id].owned ~= true) then
                            added[#added + 1] = id
                        end
                    end
                    table.sort(added)
                    for _, id in ipairs(added) do events[#events + 1] = { "NEW_WARBAND_SCENE_ADDED", id, n = 2 } end
                end
                local preferredPlay = S.account.preferredPlay
                if type(preferredPlay) == "table" and preferredPlay.loaded == true
                    and not sameValue(previousPreferredPlay, preferredPlay) then
                    events[#events + 1] = { "PREFERRED_PLAY_SETTINGS_UPDATED", n = 1 }
                end
            end
            return events
        end
        def("C_AccountServices.IsAccountSaveEnabled", function() return saveState().enabled == true end)
        def("C_AccountServices.IsAccountLockedPostSave", function() return saveState().locked == true end)
        def("C_AccountServices.IsAccountSaveInProgress", function() return saveState().inProgress == true end)
        def("C_AccountServices.SaveAccountData", function()
            local save = saveState()
            if save.inProgress then return false, Enum.AccountExportResult.AlreadyInProgress end
            if save.enabled ~= true then return false, Enum.AccountExportResult.Unavailable end
            save.inProgress, save.result, save.outputFolderPath, save.outputFilePath = true, nil, nil, nil
            return true
        end)
        def("C_AccountServices.GetPreferredPlaySettings", function()
            local p = S.account.preferredPlay or {}
            return p.loaded == true, p.preferredLocaleID or 0, p.preferredDatacenterLocalityID or 0,
                p.lastPreferredLocaleChangeDate or 0, p.lastPreferredDatacenterLocalityChangeDate or 0, p.changeCooldownDays or 0
        end)
        def("C_AccountServices.GetPreferredPlaySettingsFeatures", function()
            local p = S.account.preferredPlay or {}
            return p.canChangeLocale == true, p.canChangeDatacenterLocality == true
        end)
        if client == "forever" then
            def("C_AccountServices.RequestPreferredPlaySettings", function()
                local p = S.account.preferredPlay
                if not p then return false end
                p.loaded = true
                fire("PREFERRED_PLAY_SETTINGS_UPDATED")
                return true
            end)
            def("C_AccountServices.SetPreferredPlaySettings", function(locale, region)
                local p = S.account.preferredPlay
                if not p or not p.loaded then return end
                local timestamp = _G.GetServerTime()
                local cooldown = (p.changeCooldownDays or 0) * 86400
                local function canApply(id, current, enabled, last, ids)
                    if id == current or not enabled then return false end
                    if last and last > 0 and timestamp < last + cooldown then return false end
                    for _, valid in ipairs(ids or {}) do
                        if valid == id then return true end
                    end
                    return false
                end
                local l = locale ~= 0 and canApply(locale, p.preferredLocaleID, p.canChangeLocale,
                    p.lastPreferredLocaleChangeDate, p.localeIDs)
                local r = region ~= 0 and canApply(region, p.preferredDatacenterLocalityID, p.canChangeDatacenterLocality,
                    p.lastPreferredDatacenterLocalityChangeDate, p.datacenterLocalityIDs)
                if l then p.preferredLocaleID, p.lastPreferredLocaleChangeDate = locale, timestamp end
                if r then p.preferredDatacenterLocalityID, p.lastPreferredDatacenterLocalityChangeDate = region, timestamp end
                if l or r then fire("PREFERRED_PLAY_SETTINGS_UPDATED") end
            end)
            def("C_AccountServices.GetPreferredLocales", function()
                local p = S.account.preferredPlay or {}
                return copy(p.localeIDs), copy(p.localeNames)
            end)
            def("C_AccountServices.GetPreferredDatacenterLocalities", function()
                local p = S.account.preferredPlay or {}
                return copy(p.datacenterLocalityIDs), copy(p.datacenterLocalityNames)
            end)
        elseif client == "era" then
            -- Classic ProductChoice.lua reads ordered choices with ordered product rows.
            local function choices() return S.account.productChoices or {} end
            -- FriendsFrame 8.2.0 reads the suppressed count separately from available choices.
            def("C_ProductChoice.GetNumSuppressed", function()
                if S.account.suppressedProducts ~= nil then return S.account.suppressedProducts end
                if st.onEmpty then st.onEmpty("C_ProductChoice.GetNumSuppressed") end
            end)
            def("C_ProductChoice.GetChoices", function()
                local ids = {}
                for i, choice in ipairs(choices()) do ids[i] = choice.id end
                return ids
            end)
            def("C_ProductChoice.GetProducts", function(id)
                for _, choice in ipairs(choices()) do
                    if choice.id == id then return copy(choice.products or {}) end
                end
                return {}
            end)
            def("C_ProductChoice.MakeSelection", function(choiceID, productID)
                for index, choice in ipairs(choices()) do
                    if choice.id == choiceID then
                        for _, product in ipairs(choice.products or {}) do
                            if product.id == productID and not product.disabled then
                                table.remove(choices(), index)
                                fire("PRODUCT_CHOICE_UPDATE")
                                return true
                            end
                        end
                        break
                    end
                end
                return false
            end)
        end
        def("C_AlliedRaces.GetRaceInfoByID", function(id)
            local row = copy((S.account.alliedRaces or {})[id])
            if row then row.raceID = id; return row end
        end)
        if client == "forever" then
            def("C_AlliedRaces.GetAllRacialAbilitiesFromID", function(id)
                return copy((S.account.alliedRaceAbilities or {})[id])
            end)
        end
        def("C_Heirloom.PlayerHasHeirloom", function(id) return (S.account.heirlooms or {})[id] == true end)
        if client == "forever" then
            -- WarbandSceneInfoDocumentation. Ownership is separate from the returned entry.
            local function scenes() return S.account.warbandScenes or {} end
            local function entries() return scenes().entries or {} end
            local function api(key, fn) def("C_WarbandScene." .. key, fn) end
            api("WarbandScenesAvailable", function() return scenes().available == true end)
            api("GetRandomEntryID", function() return scenes().randomEntryID or 0 end)
            api("GetWarbandSceneEntry", function(id)
                local row = copy(entries()[id])
                if not row then return end
                row.warbandSceneID, row.owned = id, nil
                row.isFavorite, row.hasFanfare, row.sourceType = row.isFavorite == true, row.hasFanfare == true, row.sourceType or 0
                return row
            end)
            api("HasWarbandScene", function(id) return (entries()[id] or {}).owned == true end)
            api("IsFavorite", function(id) return (entries()[id] or {}).isFavorite == true end)
            api("SearchWarbandSceneEntries", function(params)
                local ids = {}
                for id, row in pairs(entries()) do
                    if (not params.ownedOnly or row.owned) and (not params.favoritesOnly or row.isFavorite) then
                        ids[#ids + 1] = id
                    end
                end
                table.sort(ids)
                return ids
            end)
            api("SetFavorite", function(id, favorite)
                local row = entries()[id]
                if not row or not row.owned or id == scenes().randomEntryID or (row.isFavorite == true) == favorite then return end
                row.isFavorite = favorite
                if st.fireEvent then
                    local n, err = st.fireEvent("WARBAND_SCENE_FAVORITES_UPDATED")
                    if not n then error(err, 0) end
                end
            end)
        end
        -- RecentAlliesDocumentation and RecentAlliesSocialView. The original
        -- recentAllies GUID set is still usable without supplying rich rows.
        local function allies() return S.account.allies or {} end
        local function supported() return allies().supported ~= false and (allies().enabled == true or allies().supported == true) end
        local function enabled() return supported() and allies().enabled == true end
        local function ready() return enabled() and allies().ready ~= false end
        local function rows() return ready() and allies().rows or {} end
        local function find(key, byName)
            if type(key) ~= "string" then return end
            for _, row in ipairs(rows()) do
                local c = row.characterData
                if byName and c.fullName and c.fullName:lower() == key:lower() or not byName and c.guid == key then return row end
            end
        end
        local function api(name, fn) def("C_RecentAllies." .. name, fn) end
        api("IsSystemSupported", supported)
        api("IsSystemEnabled", enabled)
        api("IsRecentAllyDataReady", ready)
        api("TryRequestRecentAlliesData", function()
            if enabled() and not ready() then
                allies().ready = true
                fire("RECENT_ALLIES_DATA_READY")
            end
        end)
        api("GetRecentAllies", function() return copy(rows()) end)
        api("IsRecentAllyByGUID", function(guid) return (S.account.recentAllies or {})[guid] == true or find(guid) ~= nil end)
        api("IsRecentAllyByFullName", function(name) return find(name, true) ~= nil end)
        api("GetRecentAllyByGUID", function(guid) return copy(find(guid)) end)
        api("GetRecentAllyByFullName", function(name) return copy(find(name, true)) end)
        api("IsRecentAllyPinned", function(guid)
            local row = find(guid)
            return row ~= nil and (row.stateData or {}).pinExpirationDate ~= nil
        end)
        api("SetRecentAllyPinned", function(guid, pinned)
            local row = find(guid)
            if not row then return end
            row.stateData = row.stateData or {}
            if (row.stateData.pinExpirationDate ~= nil) == pinned then return end
            row.stateData.pinExpirationDate = pinned and (allies().pinExpirationDate or _G.GetServerTime() + (allies().pinSeconds or 2592000)) or nil
            fire("RECENT_ALLY_DATA_UPDATED", guid)
        end)
        local function canSet(guid) return find(guid) ~= nil and (allies().canSetNote or {})[guid] ~= false end
        api("CanSetRecentAllyNote", canSet)
        api("SetRecentAllyNote", function(guid, note)
            if not canSet(guid) then return end
            local row = find(guid)
            row.interactionData = row.interactionData or {}
            if note == "" then note = nil end
            if row.interactionData.note == note then return end
            row.interactionData.note = note
            fire("RECENT_ALLY_DATA_UPDATED", guid)
        end)
        api("IsInteractionCategoryFilterSupportedForCurrentGameType", function(k) return (allies().filters or {})[k] == true end)
        local function matches(row, q)
            local c, state = row.characterData, row.stateData or {}
            if not (c.fullName or c.name or ""):lower():find((q.searchText or ""):lower(), 1, true) then return false end
            if q.isOnline or q.isOffline or q.isAFK or q.isDND then
                local status = not state.isOnline and "isOffline" or state.isDND and "isDND" or state.isAFK and "isAFK" or "isOnline"
                if not q[status] then return false end
            end
            local filters = q.interactionCategoryFilters or {}
            local categories = (allies().categories or {})[c.guid] or {}
            for _, id in ipairs(filters) do if categories[id] then return true end end
            return #filters == 0
        end
        api("SearchRecentAllies", function(q)
            local out = {}
            for _, row in ipairs(rows()) do if matches(row, q) then out[#out + 1] = copy(row) end end
            return out
        end)
    end

    -- RecruitAFriendFrame and RecruitAFriendDocumentation. Character links
    -- use unit GUIDs. Removal addresses an account and activities an acceptance.
    do
        local function api(name, fn) def("C_RecruitAFriend." .. name, fn) end
        local function raf() return S.account.raf or {} end
        local function supported() return raf().supported ~= false and (raf().enabled == true or raf().supported == true) end
        local function enabled() return supported() and raf().enabled == true end
        local function recruiting() return enabled() and raf().recruiting == true end
        local function info()
            local x = enabled() and raf().info or {}
            x.recruits, x.versions = x.recruits or {}, x.versions or {}
            x.claimInProgress = x.claimInProgress == true
            return x
        end
        local function system()
            local x = copy(raf().system or {})
            for _, k in ipairs({ "maxRecruits", "maxRecruitMonths", "maxRecruitmentUses", "daysInCycle" }) do x[k] = x[k] or 0 end
            return x
        end
        local function changed() fire("RAF_INFO_UPDATED", copy(info())); return true end
        api("IsEnabled", enabled)
        api("IsSystemEnabled", enabled)
        api("IsSystemSupported", supported)
        api("IsRecruitingEnabled", recruiting)
        api("GetRAFInfo", function() return copy(info()) end)
        api("GetRAFSystemInfo", system)
        api("GetRecruitInfo", function() return enabled() and raf().active == true, raf().faction or 0 end)
        api("RequestUpdatedRecruitmentInfo", function()
            if not enabled() then return false end
            fire("RAF_SYSTEM_INFO_UPDATED", system())
            return changed()
        end)
        api("GenerateRecruitmentLink", function()
            if not recruiting() or not raf().link then return false end
            raf().info = info()
            raf().info.recruitmentInfo = copy(raf().link)
            return changed()
        end)
        api("GetRecruitActivityRequirementsText", function(id, acceptance)
            return copy(enabled() and ((raf().requirements or {})[acceptance] or {})[id] or {})
        end)
        api("ClaimActivityReward", function(id, acceptance)
            if info().claimInProgress then return false end
            local state = _G.Enum.RafRecruitActivityState
            for _, recruit in ipairs(info().recruits) do
                if recruit.acceptanceID == acceptance then
                    for _, a in ipairs(recruit.activities or {}) do
                        if a.activityID == id and a.state == state.Complete then
                            a.state = state.RewardClaimed
                            return changed()
                        end
                    end
                end
            end
            return false
        end)
        api("ClaimNextReward", function(version)
            local data = info()
            if data.claimInProgress then return false end
            local selected
            for _, v in ipairs(data.versions) do
                if v.rafVersion == version or (not version and (not selected or v.rafVersion > selected.rafVersion)) then selected = v end
            end
            if not selected then return false end
            local reward = selected.nextReward
            for _, row in ipairs(selected.rewards or {}) do
                if reward and reward.rewardID == row.rewardID or not reward and row.canClaim then reward = row; break end
            end
            if not reward or not reward.canClaim or reward.canAfford == false or reward.claimed and not reward.repeatable then return false end
            local months, cost = selected.monthCount, reward.monthCost or 0
            if months and months.availableMonths then
                if months.availableMonths < cost then return false end
                months.availableMonths = months.availableMonths - cost
                months.spentMonths = (months.spentMonths or 0) + cost
            end
            selected.numAffordableRewards = math.max(0, (selected.numAffordableRewards or 1) - 1)
            if reward.repeatable then reward.repeatableClaimCount = (reward.repeatableClaimCount or 0) + 1 end
            reward.claimed, reward.canClaim = true, reward.repeatable == true and selected.numAffordableRewards > 0
            selected.nextReward = reward.canClaim and reward or nil
            for _, row in ipairs(selected.rewards or {}) do
                if not selected.nextReward and row.canClaim then selected.nextReward = row end
            end
            return changed()
        end)
        api("RemoveRAFRecruit", function(guid)
            local data = info()
            for i, recruit in ipairs(data.recruits) do
                if recruit.wowAccountGUID == guid then
                    table.remove(data.recruits, i)
                    for _, v in ipairs(data.versions) do
                        if v.rafVersion == recruit.versionRecruited then v.numRecruits = math.max(0, (v.numRecruits or 1) - 1) end
                    end
                    return changed()
                end
            end
            return false
        end)
        local function linked(guid) return enabled() and (raf().linked or {})[guid] == true end
        local function cooling()
            return raf().summonStart ~= nil and now() < raf().summonStart + (raf().summonDuration or 0)
        end
        local function canSummon(guid)
            local reason = not linked(guid) and 1 or cooling() and 6 or (raf().summonFailures or {})[guid] or 0
            if _G.Enum.RecruitAFriendFailure then return reason == 0, reason end
            return reason == 0
        end
        api("IsRecruitAFriendLinked", linked)
        api("CanSummonFriend", canSummon)
        api("GetSummonFriendCooldown", function()
            if cooling() then return raf().summonStart, raf().summonDuration, true end
            return 0, 0, false
        end)
        api("SummonFriend", function(guid)
            if canSummon(guid) then raf().summonStart = now() end
        end)
    end
    do
        def("GetAllowRecentAlliesSeeLocation", function() return S.account.allowRecentAlliesSeeLocation == true end)
        def("SetAllowRecentAlliesSeeLocation", function(allow)
            local before = S.account.allowRecentAlliesSeeLocation == true
            S.account.allowRecentAlliesSeeLocation = allow == true
            if before ~= S.account.allowRecentAlliesSeeLocation then
                event("LET_RECENT_ALLIES_SEE_LOCATION_SETTING_UPDATED")
            end
        end)
        def("C_AutoComplete.GetAutoCompleteRealms", function() return copy(S.account.realms or {}) end)
        def("GetAutoCompleteRealms", function() return _G.C_AutoComplete.GetAutoCompleteRealms() end)
    end

    -- Classic and Mainline PetitionFrame.lua read the same seven return positions.
    area("petition", nil, nil)
    def("GetNumPetitionNames", function()
        return #(S.petition and S.petition.signatures or {})
    end)
    def("GetPetitionNameInfo", function(index)
        if S.petition and S.petition.signatures then return S.petition.signatures[index] end
    end)
    def("GetPetitionInfo", function()
        local p = S.petition
        if p then return p.petitionType, p.title, p.bodyText, p.maxSignatures, p.originatorName, p.isOriginator == true, p.minSignatures end
    end)
    local function canSignPetition(name)
        local p = S.petition
        if not p or p.isOriginator or p.signed or p.canSign == false or #(p.signatures or {}) >= (p.maxSignatures or 0) then return false end
        if p.petitionType == "guild" then
            if not name or name == "" or _G.IsInGuild() then return false end
            for _, signer in ipairs(p.signatures or {}) do
                if signer == name then return false end
            end
        end
        return true
    end
    def("CanSignPetition", function() return canSignPetition(_G.UnitName("player")) end)
    def("SignPetition", function()
        local p, name = S.petition, _G.UnitName("player")
        if not canSignPetition(name) or p.petitionType ~= "guild" then return end
        p.signatures = p.signatures or {}
        p.signatures[#p.signatures + 1] = name
        p.signed = true
    end)
    def("RenamePetition", function(title)
        local p = S.petition
        if p and p.petitionType == "guild" and p.isOriginator and type(title) == "string" and title:find("%S") then p.title = title end
    end)
    def("ClosePetition", function() S.petition = nil end)
    S.mounts = {}
    capi.areas.mounts = function(v)
        local owned, events = {}, {}
        for _, m in ipairs(S.mounts) do
            if m.mountID and m.isCollected ~= false then owned[m.mountID] = true end
        end
        S.mounts = copy(v or {})
        for _, m in ipairs(S.mounts) do
            if type(m.mountID) == "number" and m.isCollected ~= false and not owned[m.mountID] then
                events[#events + 1] = { "NEW_MOUNT_ADDED", m.mountID, n = 2 }
                owned[m.mountID] = true
            end
        end
        return events
    end
    S.lossOfControl = {}
    area("lootHistory", "LOOT_HISTORY_FULL_UPDATE", {}); area("engravings", "RUNE_UPDATED", {})
    do
        local set = capi.areas.lootHistory
        local function finite(n) return type(n) == "number" and n > -math.huge and n < math.huge end
        local function update(v)
            local old = S.lootHistory
            local out = set(v)
            local new = S.lootHistory
            if client == "era" then
                for i, row in ipairs(new) do
                    local prev = old[i]
                    if prev and prev.rollID == row.rollID and prev.itemLink == row.itemLink then
                        for j, player in ipairs(row.players or {}) do
                            local before = (prev.players or {})[j]
                            if before and before.name == player.name and
                                (before.roll ~= player.roll or before.rollType ~= player.rollType) then
                                out[#out + 1] = { "LOOT_HISTORY_ROLL_CHANGED", i, j, n = 3 }
                            end
                        end
                        if row.isDone and not prev.isDone then
                            out[#out + 1] = { "LOOT_HISTORY_ROLL_COMPLETE", n = 1 }
                        end
                    end
                end
            elseif client == "forever" then
                local before, after = old.encounters or {}, new.encounters or {}
                if not next(after) and not next(new.encounterInfos or {}) and
                    (next(before) or next(old.encounterInfos or {})) then
                    out[#out + 1] = { "LOOT_HISTORY_CLEAR_HISTORY", n = 1 }
                end
                local ids = {}
                for id in pairs(after) do if finite(id) then ids[#ids + 1] = id end end
                table.sort(ids)
                for _, id in ipairs(ids) do
                    local prev, rows = before[id] or {}, after[id]
                    local refresh = #prev ~= #rows
                    for i, drop in ipairs(rows) do
                        if not prev[i] or prev[i].lootListKey ~= drop.lootListKey then refresh = true; break end
                    end
                    if refresh then
                        out[#out + 1] = { "LOOT_HISTORY_UPDATE_ENCOUNTER", id, n = 2 }
                    else
                        for i, drop in ipairs(rows) do
                            if finite(drop.lootListKey) and not tCompare(prev[i], drop, 3) then
                                out[#out + 1] = { "LOOT_HISTORY_UPDATE_DROP", id, drop.lootListKey, n = 3 }
                            end
                        end
                    end
                end
            end
            return out
        end
        capi.areas.lootHistory = function(v)
            if type(v) ~= "table" or v.encounterInfos == nil then return update(v) end
            assert(type(v.encounterInfos) == "table", "lootHistory.encounterInfos needs a list")
            local seen, count = {}, 0
            for i, info in pairs(v.encounterInfos) do
                count = count + 1
                assert(type(i) == "number" and i >= 1 and i % 1 == 0 and type(info) == "table",
                    "lootHistory.encounterInfos needs a list of records")
                assert(finite(info.encounterID) and not seen[info.encounterID] and type(info.encounterName) == "string"
                    and finite(info.startTime) and finite(info.duration) and info.duration >= 0,
                    "lootHistory.encounterInfos needs distinct encounter IDs, names, start times and durations")
                seen[info.encounterID] = true
            end
            for i = 1, count do assert(v.encounterInfos[i], "lootHistory.encounterInfos needs a dense list") end
            return update(v)
        end
    end
    capi.areas.keystone = function(v)
        local k = v ~= false and copy(v) or nil
        local slotted = S.challenge.slotted
        if slotted and (not k or k.mapID ~= slotted.mapID or k.level ~= slotted.level or k.itemID ~= slotted.itemID) then S.challenge.slotted = nil end
        S.keystone = k
        return {}
    end
    area("tooltipData", nil, {})
    if client == "forever" then
        local setData = capi.areas.tooltipData
        capi.areas.tooltipData = function(v)
            local prior, row = S.tooltipData.worldCursor, v and v.worldCursor
            local anchors = _G.Enum.WorldCursorAnchorType
            local anchor = row and row.anchorType
            if row and anchor ~= nil and anchor ~= anchors.Default and anchor ~= anchors.Cursor and anchor ~= anchors.Nameplate then
                error("tooltipData.worldCursor.anchorType needs Default, Cursor or Nameplate", 0)
            end
            setData(v)
            if row and (not prior or prior.id ~= row.id or prior.kind ~= row.kind or prior.name ~= row.name
                or prior.anchorType ~= anchor) then
                return { { "WORLD_CURSOR_TOOLTIP_UPDATE", anchor or anchors.Default, n = 2 } }
            elseif prior and not row then
                return { { "WORLD_CURSOR_TOOLTIP_UPDATE", anchors.None, n = 2 } }
            end
            return {}
        end
    end
    area("challenge", nil, { maps = {}, affixes = {} }); area("azerite", nil, nil)
    -- QuestSession.lua disables the initiator's own vote. A request waits
    -- until the next frame for its simulated party response.
    do
        area("questSession", nil, {})
        local function api(name, fn) def("C_QuestSession." .. name, fn) end
        local cmd = _G.Enum.QuestSessionCommand
        local function q() return S.questSession end
        local function exists() return q().exists == true or q().joined == true end
        local function pending() return q().pending or cmd.None end
        local function busy() return pending() ~= cmd.None end
        local function start() return not busy() and not exists() and q().canStart == true end
        local function stop() return not busy() and exists() and q().canStop == true end
        api("CanStart", start)
        api("CanStop", stop)
        api("Exists", exists)
        api("HasJoined", function() return q().joined == true end)
        api("HasPendingCommand", busy)
        api("GetPendingCommand", pending)
        api("GetAvailableSessionCommand", function()
            if start() then return cmd.Start end
            if stop() then return cmd.Stop end
            return exists() and cmd.SessionActiveNoCommand or cmd.None
        end)
        api("GetProposedMaxLevelForSession", function() return q().maxLevel or 0 end)
        api("GetSessionBeginDetails", function()
            if pending() == cmd.Start then return copy(q().details) end
            return nil
        end)
        api("GetSuperTrackedQuest", function() return q().tracked end)
        api("SetQuestIsSuperTracked", function(id, tracked)
            if not q().joined then return end
            if tracked then q().tracked = id elseif q().tracked == id then q().tracked = nil end
        end)
        api("RequestSessionStart", function()
            if not start() then return end
            local x = q()
            x.pending, x.initiator = cmd.Start, true
            x.details = { name = _G.UnitName("player"), guid = _G.UnitGUID("player") }
            x.response = true
            fire("QUEST_SESSION_MEMBER_CONFIRM")
        end)
        api("RequestSessionStop", function() if stop() then q().pending = cmd.Stop end end)
        api("SendSessionBeginResponse", function(accept)
            local x = q()
            if pending() ~= cmd.Start or x.response ~= nil or not x.details or x.details.guid == _G.UnitGUID("player") then return end
            x.response = accept == true
            fire("QUEST_SESSION_MEMBER_START_RESPONSE", _G.UnitGUID("player"), x.response)
        end)
        local before = st.beforeAdvance
        st.beforeAdvance = function(...)
            local x = q()
            if pending() == cmd.Start and x.response ~= nil and not x.waitForParty then
                if x.response and x.partyAccepted ~= false then
                    x.exists, x.joined, x.canStop = true, true, x.initiator == true
                    fire("QUEST_SESSION_CREATED")
                    fire("QUEST_SESSION_JOINED")
                end
                x.pending, x.initiator, x.details, x.response = nil, nil, nil, nil
            elseif pending() == cmd.Stop and not x.waitForParty then
                if x.joined then fire("QUEST_SESSION_LEFT") end
                if exists() then fire("QUEST_SESSION_DESTROYED") end
                x.exists, x.joined, x.tracked, x.pending = false, false, nil, nil
            end
            return before(...)
        end
    end

    -- LFGInfoDocumentation and GroupFinder use the same dungeon IDs as
    -- GetLFGDungeonInfo. Feature availability and player eligibility differ.
    do
        local function api(name, fn) def("C_LFGInfo." .. name, fn) end
        local function lfg() return (C() or {}).lfg or {} end
        local function dungeon(id) return (lfg().dungeons or {})[id] or {} end
        -- CTProbe 71313/71346. An explicit enabled table still names the complete set.
        local available = { GroupFinder = true, LFD = client == "forever", LFR = client == "forever" }
        for _, kind in ipairs({ "GroupFinder", "LFD", "LFR" }) do
            api("Is" .. kind .. "Enabled", function() return (lfg().enabled or available)[kind] == true end)
        end
        for _, kind in ipairs({ "GroupFinder", "LFR", "PVP", "ScenarioFinder" }) do
            api("CanPlayerUse" .. kind, function()
                local row = (lfg().eligibility or {})[kind] or {}
                return row.canUse == true, row.failureReason or ""
            end)
        end
        api("IsPremadeGroupEnabled", function() return _G.C_LFGList.IsPremadeGroupFinderEnabled() end)
        local function entries(predicate)
            local out = {}
            for id, r in pairs(lfg().dungeons or {}) do
                if predicate(r) then out[#out + 1] = id end
            end
            table.sort(out)
            return out
        end
        api("GetAllEntriesForCategory", function(category)
            return entries(function(r) return r.category == category end)
        end)
        api("GetLevelUpInstances", function(level, raid)
            return entries(function(r) return r.minLevel == level and (r.isRaid == true) == raid end)
        end)
        api("GetLFDLockStates", function() return copy(lfg().locks or {}) end)
        api("GetRoleCheckDifficultyDetails", function()
            local check = lfg().roleCheck or {}
            return check.maxLevel, check.reduced == true
        end)
        api("GetActiveLFGDungeonName", function() return dungeon(lfg().activeDungeonID).name or "" end)
        api("IsInMatchmadeRaidWithoutRoleRequirements", function() return lfg().matchmadeRaidWithoutRoles == true end)
        api("IsLFGFollowerDungeon", function(id) return dungeon(id).followerDungeon == true end)
        api("HideNameFromUI", function(id) return dungeon(id).hideName == true end)
        api("AreCrossFactionGroupQueuesAllowed", function(id) return dungeon(id).crossFaction == true end)
        api("DoesCrossFactionQueueRequireFullPremade", function(id) return dungeon(id).fullPremade == true end)
        api("DoesActivePartyMeetPremadeLaunchCount", function(id)
            local row = dungeon(id)
            local needed = row.launchCount or row.maxPlayers
            return needed ~= nil and math.max(1, _G.GetNumGroupMembers()) >= needed
        end)
        api("ConfirmLfgExpandSearch", function()
            local queue = lfg().queue
            if not queue or not queue.expandPrompt then return end
            queue.expandPrompt, queue.expanded = false, true
            fire("LFG_QUEUE_STATUS_UPDATE")
        end)
    end

    -- Blizzard_QuestChoice uses zero-based option and reward indices, but
    -- sends a response ID rather than the displayed button's index.
    do
        capi.areas.questChoice = function(v)
            S.questChoice, S.questChoiceResponse = v and copy(v) or nil, nil
            return { { v and "QUEST_CHOICE_UPDATE" or "QUEST_CHOICE_CLOSE", n = 1 } }
        end
        local function options() return (S.questChoice or {}).options or {} end
        local function reward(index)
            local opt = options()[index + 1]
            if opt then return opt.reward or {} end
        end
        local function entry(index, which, n)
            local r = reward(index)
            return r and (r[which] or {})[n + 1]
        end
        def("C_QuestChoice.GetQuestChoiceInfo", function()
            local q = S.questChoice or {}
            return q.choiceID or 0, q.questionText or "", #options()
        end)
        def("C_QuestChoice.GetQuestChoiceOptionInfo", function(index)
            local o = options()[index + 1]
            if o then return o.responseID, o.answer, o.description, o.iconID end
        end)
        def("C_QuestChoice.GetQuestChoiceRewardInfo", function(index)
            local r = reward(index)
            if r then
                return r.title, r.skillLineID or 0, r.skillPointCount or 0, r.money or 0, r.xp or 0,
                    #(r.items or {}), #(r.currencies or {}), #(r.itemChoices or {}), #(r.factions or {})
            end
        end)
        def("C_QuestChoice.GetQuestChoiceRewardItem", function(index, n)
            local r = entry(index, "items", n)
            if r then return r.itemID, r.name, r.iconID, r.quantity end
        end)
        def("C_QuestChoice.GetQuestChoiceRewardFaction", function(index, n)
            local r = entry(index, "factions", n)
            if r then return r.factionID, r.quantity end
        end)
        def("C_QuestChoice.GetQuestChoiceRewardCurrency", function(index, n)
            local r = entry(index, "currencies", n)
            if r then return r.currencyID, r.iconID, r.quantity end
        end)
        local function close()
            if not S.questChoice then return end
            S.questChoice = nil
            if st.fireEvent then st.fireEvent("QUEST_CHOICE_CLOSE") end
        end
        def("C_QuestChoice.CloseQuestChoice", close)
        def("C_QuestChoice.SendQuestChoiceResponse", function(id)
            for _, o in ipairs(options()) do
                if id and o.responseID == id then S.questChoiceResponse = id; close(); return end
            end
        end)
    end
    area("scenario", "SCENARIO_UPDATE", nil); area("areas", nil, {}); area("mapGroups", nil, {})
    area("contentTracking", "CONTENT_TRACKING_LIST_UPDATE", {})
    if client == "forever" then
        local setContentTracking = capi.areas.contentTracking
        local function achievements(catalog)
            local tracked = type(catalog.tracked) == "table" and catalog.tracked
            local rows = tracked and tracked[_G.Enum.ContentTrackingType.Achievement]
            return type(rows) == "table" and rows or {}
        end
        local function achievementMembershipChanged(before, after)
            local old, new = achievements(before), achievements(after)
            for id, on in pairs(old) do
                if on and not new[id] then return true end
            end
            for id, on in pairs(new) do
                if on and not old[id] then return true end
            end
            return false
        end
        local function collectUpdates(events, name, before, after)
            local updates = {}
            -- Existing catalogs get notifications for rows that arrive, change or go away.
            if type(before) ~= "table" then return end
            after = type(after) == "table" and after or {}
            for kind, rows in pairs(after) do
                if type(kind) == "number" and type(rows) == "table" then
                    local old = type(before[kind]) == "table" and before[kind] or {}
                    for id, row in pairs(rows) do
                        if type(id) == "number" and not sameValue(row, old[id]) then
                            updates[#updates + 1] = { name, kind, id, n = 3 }
                        end
                    end
                end
            end
            for kind, rows in pairs(before) do
                if type(kind) == "number" and type(rows) == "table" then
                    local new = type(after[kind]) == "table" and after[kind] or {}
                    for id in pairs(rows) do
                        if type(id) == "number" and new[id] == nil then
                            updates[#updates + 1] = { name, kind, id, n = 3 }
                        end
                    end
                end
            end
            table.sort(updates, function(a, b) return a[2] < b[2] or a[2] == b[2] and a[3] < b[3] end)
            for _, update in ipairs(updates) do events[#events + 1] = update end
        end
        capi.areas.contentTracking = function(v)
            local before = S.contentTracking
            local events = setContentTracking(v)
            local after = S.contentTracking
            if type(before) ~= "table" or type(after) ~= "table" then return events end
            local enabled = after.enabled ~= false
            if (before.enabled ~= false) ~= enabled then
                events[#events + 1] = { "CONTENT_TRACKING_IS_ENABLED_UPDATE", enabled, n = 2 }
            end
            collectUpdates(events, "TRACKABLE_INFO_UPDATE", before.entries, after.entries)
            collectUpdates(events, "TRACKING_TARGET_INFO_UPDATE", before.targets, after.targets)
            if achievementMembershipChanged(before, after) then
                events[#events + 1] = { "TRACKED_ACHIEVEMENT_LIST_CHANGED", n = 1 }
            end
            return events
        end
    end
    area("tracking", "MINIMAP_UPDATE_TRACKING", {}); area("toyBox", "TOYS_UPDATED", {}); S.restrictions = {}
    area("flags", nil, {}); S.overlays, S.summons = {}, {}; area("petSpells", nil, nil)
    area("zonePvP", "ZONE_CHANGED", nil)
    S.editMode = {}
    capi.areas.editMode = function(v)
        if v == false then S.editMode = {}; return end
        if type(v) ~= "table" then error("editMode needs a table", 0) end
        for _, key in ipairs({ "layoutStrings", "rejectedNames" }) do
            if v[key] ~= nil then
                if type(v[key]) ~= "table" then error("editMode." .. key .. " needs a table", 0) end
                for text, value in pairs(v[key]) do
                    if type(text) ~= "string" or text == "" then error("editMode." .. key .. " needs nonempty string keys", 0) end
                    if key == "layoutStrings" then
                        if type(value) ~= "table" or type(value.systems) ~= "table" or type(value.layoutName) ~= "string"
                            or type(value.layoutType) ~= "number" then error("editMode.layoutStrings needs EditModeLayoutInfo records", 0) end
                    elseif type(value) ~= "boolean" then error("editMode.rejectedNames needs boolean values", 0) end
                end
            end
        end
        S.editMode = copy(v)
    end
    -- Blizzard_GarrisonLandingPage uses site types for buildings and research. Followers can
    -- be referenced by their database ID (QuestInfo) or their recruited ID (mission UI).
    area("garrison", nil, {})
    do
        local function site(kind) return (S.garrison.sites or {})[kind] end
        def("C_Garrison.GetLandingPageGarrisonType", function() return S.garrison.landingPageType or 0 end)
        def("C_Garrison.HasGarrison", function(kind) return not not site(kind) end)
        def("C_Garrison.GetBuildings", function(kind)
            local g = site(kind)
            return copy(g and g.buildings or {})
        end)
        -- Blizzard_GarrisonSharedTemplates reads both the catalog (garrFollowerID) and
        -- the player's roster (followerID). Only owned rows can change.
        do
            local function follower(id)
                if id == nil then return end
                for i, f in ipairs(S.garrison.followers or {}) do
                    if f.followerID == id or f.garrFollowerID == id then return f, i end
                end
            end
            local function owned(f) return f and f.isCollected ~= false and f.followerID ~= nil end
            local function options(kind) return (S.garrison.followerTypes or {})[kind] or {} end
            local function inactive(f)
                return f.isInactive or (f.status and f.status == _G.GARRISON_FOLLOWER_INACTIVE)
            end
            local function status(f)
                if inactive(f) then return _G.GARRISON_FOLLOWER_INACTIVE or "Inactive" end
                if f.missionID then return _G.GARRISON_FOLLOWER_ON_MISSION or "On Mission" end
                if f.plotID then return _G.GARRISON_FOLLOWER_WORKING or "Working" end
                return f.status
            end
            local function info(f)
                if f then
                    local row = copy(f)
                    row.status, row.isCollected = status(f), owned(f)
                    return row
                end
            end
            local function notify(f) fire("GARRISON_FOLLOWER_LIST_UPDATE", f.followerTypeID) end
            local function reserved(f)
                if f.plotID or f.missionID then return true end
                for _, m in ipairs(S.garrison.missions or {}) do
                    for _, id in ipairs(m.followers or {}) do if id == f.followerID then return true end end
                end
                return false
            end
            def("C_Garrison.GetFollowerInfo", function(id) return info(follower(id)) end)
            def("C_Garrison.IsFollowerCollected", function(id) return not not owned(follower(id)) end)
            local function roster(kind, troops)
                local out = {}
                for _, f in ipairs(S.garrison.followers or {}) do
                    if f.followerTypeID == kind and (not not f.isAutoTroop) == troops then out[#out + 1] = info(f) end
                end
                return out
            end
            def("C_Garrison.GetFollowers", function(kind) return roster(kind, false) end)
            def("C_Garrison.GetAutoTroops", function(kind) return roster(kind, true) end)
            local function count(kind, active)
                local n = 0
                for _, f in ipairs(S.garrison.followers or {}) do
                    if f.followerTypeID == kind and owned(f) and not f.isAutoTroop and (not active or not inactive(f)) then n = n + 1 end
                end
                return n
            end
            def("C_Garrison.GetNumFollowers", function(kind) return count(kind, false) end)
            def("C_Garrison.GetNumActiveFollowers", function(kind) return count(kind, true) end)
            def("C_Garrison.GetFollowerSoftCap", function(kind) return options(kind).softCap or 0 end)
            def("C_Garrison.IsAboveFollowerSoftCap", function(kind)
                local cap = options(kind).softCap
                return cap ~= nil and count(kind, true) > cap
            end)
            def("C_Garrison.GetFollowerActivationCost", function() return S.garrison.activationCost or 0 end)
            def("C_Garrison.GetNumFollowerDailyActivations", function() return S.garrison.dailyActivations or 0 end)
            local function remaining(kind) return (S.garrison.activationsRemaining or {})[kind] or S.garrison.dailyActivations or 0 end
            def("C_Garrison.GetNumFollowerActivationsRemaining", remaining)
            def("C_Garrison.SetFollowerInactive", function(id, flag)
                local f = follower(id)
                if not owned(f) or reserved(f) or (not not inactive(f)) == flag then return end
                if not flag then
                    local kind = options(f.followerTypeID).garrisonType or f.garrisonType or f.followerTypeID
                    if remaining(kind) <= 0 then return end
                    S.garrison.activationsRemaining = S.garrison.activationsRemaining or {}
                    S.garrison.activationsRemaining[kind] = remaining(kind) - 1
                    if inactive(f) then f.status = nil end
                end
                f.isInactive = flag
                notify(f)
            end)
            def("C_Garrison.SetFollowerFavorite", function(id, flag)
                local f = follower(id)
                if owned(f) then f.isFavorite = not not flag; notify(f) end
            end)
            def("C_Garrison.RenameFollower", function(id, name)
                local f = follower(id)
                if owned(f) and type(name) == "string" and name:find("%S") then f.name = name; notify(f) end
            end)
            def("C_Garrison.RemoveFollower", function(id)
                local f, i = follower(id)
                if not owned(f) or reserved(f) then return end
                table.remove(S.garrison.followers, i)
                if S.garrison.items then S.garrison.items[f.followerID] = nil end
                fire("GARRISON_FOLLOWER_REMOVED", f.followerTypeID)
                notify(f)
            end)
            local function heal(f)
                if not owned(f) or f.missionID then return end
                local stats = f.autoCombatStats or {}
                local maximum = stats.maxHealth or f.maxHealth
                if maximum and (stats.currentHealth or f.health or 0) < maximum then
                    f.health, stats.currentHealth = maximum, maximum
                    fire("GARRISON_FOLLOWER_HEALED", f.followerID)
                end
            end
            def("C_Garrison.RushHealFollower", function(id) heal(follower(id)) end)
            def("C_Garrison.RushHealAllFollowers", function(kind)
                for _, f in ipairs(S.garrison.followers or {}) do if f.followerTypeID == kind then heal(f) end end
            end)
            for method, key in pairs({
                Name = "name", NameByID = "name", ClassSpec = "classSpec", ClassSpecByID = "classSpec",
                DisplayID = "displayID", PortraitIconID = "portraitIconID", PortraitIconIDByID = "portraitIconID",
                Level = "level", LevelXP = "levelXP", XP = "xp", Quality = "quality", ModelItems = "modelItems",
                TypeByID = "followerTypeID", SourceTextByID = "sourceText", Link = "link", LinkByID = "link",
            }) do
                def("C_Garrison.GetFollower" .. method, function(id)
                    local f = follower(id)
                    if f then return copy(f[key]) end
                end)
            end
            def("C_Garrison.GetFollowerIsTroop", function(id)
                local f = follower(id)
                return not not (f and (f.isTroop or f.isAutoTroop))
            end)
            def("C_Garrison.GetFollowerStatus", function(id)
                local f = follower(id)
                if f then return status(f) end
            end)
            def("C_Garrison.GetFollowerClassSpecName", function(id)
                local f = follower(id)
                if f then return f.classSpecName or f.className end
            end)
            def("C_Garrison.GetFollowerClassSpecAtlas", function(spec)
                for _, f in ipairs(S.garrison.followers or {}) do if f.classSpec == spec then return f.classAtlas end end
            end)
            def("C_Garrison.GetFollowerItemLevelAverage", function(id)
                local f = follower(id)
                if f and f.iLevel then return f.iLevel end
                local items = (S.garrison.items or {})[f and f.followerID or id]
                if items and items.weaponItemLevel and items.armorItemLevel then
                    return math.floor((items.weaponItemLevel + items.armorItemLevel) / 2)
                end
            end)
            def("C_Garrison.GetFollowerQualityTable", function(kind) return copy(options(kind).qualityTable or {}) end)
            def("C_Garrison.GetFollowerXPTable", function(kind) return copy(options(kind).xpTable or {}) end)
            def("C_Garrison.GetClassSpecCategoryInfo", function() return copy(S.garrison.classSpecCategories or {}) end)
            def("C_Garrison.RequestClassSpecCategoryInfo", function() fire("GARRISON_FOLLOWER_CATEGORIES_UPDATED") end)
            def("C_Garrison.GetShipDeathAnimInfo", function() return unpack(S.garrison.shipDeath or {}, 1, 6) end)
            def("C_Garrison.GetFollowerUnderBiasReason", function(missionID, id)
                local f = follower(id)
                if f then return (f.underBiasReasons or {})[missionID] end
            end)
            def("C_Garrison.ShowFollowerNameInErrorMessage", function(missionID)
                for _, m in ipairs(S.garrison.missions or {}) do
                    if m.missionID == missionID then return m.requiredFollowerID ~= nil, m.requiredFollowerID end
                end
                return false
            end)
            -- The building UI passes plot IDs, not building template IDs.
            local function building(plot)
                for _, siteInfo in pairs(S.garrison.sites or {}) do
                    for _, b in ipairs(siteInfo.buildings or {}) do if b.plotID == plot and b.buildingID then return b end end
                end
            end
            local function worker(plot)
                for _, f in ipairs(S.garrison.followers or {}) do if plot and f.plotID == plot then return f end end
                local b = building(plot)
                if b then return follower(b.followerID) end
            end
            local function eligible(f, b)
                return b and b.hasFollowerSlot ~= false and owned(f) and not status(f) and not reserved(f)
                    and (not b.followerTypeID or b.followerTypeID == f.followerTypeID)
                    and (not f.buildingIDs or f.buildingIDs[b.buildingID])
            end
            def("C_Garrison.GetPossibleFollowersForBuilding", function(kind, plot)
                local out, b = {}, building(plot)
                for _, f in ipairs(S.garrison.followers or {}) do
                    if f.followerTypeID == kind and eligible(f, b) then out[#out + 1] = info(f) end
                end
                return out
            end)
            def("C_Garrison.GetFollowerInfoForBuilding", function(plot)
                local f = worker(plot)
                if f then return f.name, f.level, f.quality, f.followerID, f.garrFollowerID, status(f), f.portraitIconID end
            end)
            def("C_Garrison.AssignFollowerToBuilding", function(plot, id)
                local f, b = follower(id), building(plot)
                if b and not b.followerID and not worker(plot) and eligible(f, b) then f.plotID, b.followerID = plot, f.followerID; notify(f) end
            end)
            def("C_Garrison.RemoveFollowerFromBuilding", function(plot)
                local f, b = worker(plot), building(plot)
                if f then f.plotID = nil; notify(f) end
                if b then b.followerID = nil end
            end)

            -- Indexed selectors return IDs. The detail pane uses full records, including
            -- separate unlockable abilities. Resolve either inline rows or catalog IDs.
            local function ability(value)
                local inline = type(value) == "table" and value
                local id = inline and inline.id or value
                local row = (S.garrison.abilities or {})[id]
                if not row and not inline then return end
                local a = copy(row or {})
                if inline then for k, v in pairs(inline) do a[k] = copy(v) end end
                a.id = id
                return a
            end
            local function abilities(list)
                local out = {}
                for _, value in ipairs(list or {}) do
                    local a = ability(value)
                    if a then out[#out + 1] = a end
                end
                return out
            end
            def("C_Garrison.GetFollowerAbilityInfo", ability)
            def("C_Garrison.GetFollowerAbilities", function(id)
                local f = follower(id)
                if f then return abilities(f.abilities), abilities(f.unlockables) end
            end)
            for name, key in pairs({ Name = "name", Description = "description", Icon = "icon", Link = "link", IsTrait = "isTrait" }) do
                def("C_Garrison.GetFollowerAbility" .. name, function(id)
                    local a = ability(id)
                    if a then
                        if key == "isTrait" then return not not a.isTrait end
                        return a[key]
                    end
                end)
            end
            for _, kind in ipairs({ "Ability", "Trait", "Specialization" }) do
                local function at(id, index)
                    local f = follower(id)
                    if not f then return end
                    for _, a in ipairs(abilities(f.abilities)) do
                        local category = a.isSpecialization and "Specialization" or a.isTrait and "Trait" or "Ability"
                        if category == kind then
                            if index == 1 then return a.id end
                            index = index - 1
                        end
                    end
                end
                def("C_Garrison.GetFollower" .. kind .. "AtIndex", at)
                if kind ~= "Specialization" then def("C_Garrison.GetFollower" .. kind .. "AtIndexByID", at) end
            end
            for name, key in pairs({ RecentlyGainedAbilityIDs = "recentAbilities", RecentlyGainedTraitIDs = "recentTraits",
                ZoneSupportAbilities = "zoneSupportAbilities" }) do
                def("C_Garrison.GetFollower" .. name, function(id)
                    local f = follower(id)
                    if f then return unpack(f[key] or {}) end
                end)
            end
            def("C_Garrison.GetAllBonusAbilityEffects", function(kind) return copy(options(kind).bonusEffects or {}) end)
            def("C_Garrison.GetFollowerAbilityCounterMechanicInfo", function(id)
                local a = ability(id)
                local c = a and a.counter
                if c then return c.id, c.name, c.icon, c.factor end
            end)
            local function counters(kind, mechanic)
                local byID, n = {}, 0
                for _, f in ipairs(S.garrison.followers or {}) do
                    if f.followerTypeID == kind and owned(f) and not inactive(f) then
                        local matched = false
                        for _, a in ipairs(abilities(f.abilities)) do
                            if a.counter then
                                byID[a.counter.id] = a
                                if a.counter.id == mechanic then matched = true end
                            end
                        end
                        if matched then n = n + 1 end
                    end
                end
                return byID, n
            end
            def("C_Garrison.GetFollowerAbilityCountersForMechanicTypes", function(kind) return (counters(kind)) end)
            def("C_Garrison.GetNumFollowersForMechanic", function(kind, id) return select(2, counters(kind, id)) end)
            def("C_Garrison.SearchForFollower", function(id, text)
                local f = follower(id)
                if not f then return false end
                local query = text:lower()
                local function matches(s) return s and s:lower():find(query, 1, true) end
                if matches(f.name) or matches(f.className) or matches(f.classSpecName) then return true end
                for _, a in ipairs(abilities(f.abilities)) do
                    if matches(a.name) or matches(a.description) or matches(a.counter and a.counter.name) then return true end
                end
                return false
            end)

            -- A fixture supplies the spell outcome, including any random reroll.
            local function spell() return S.garrison.followerSpell or {} end
            def("C_Garrison.TargetSpellHasFollowerItemLevelUpgrade", function() return (spell().itemLevelUpgrade or 0) > 0 end)
            def("C_Garrison.TargetSpellHasFollowerTemporaryAbility", function() return not not spell().temporary end)
            def("C_Garrison.TargetSpellHasFollowerReroll", function()
                local a, t = spell().rerollAbilities, spell().rerollTraits
                return not not (a or t), not not a, not not t
            end)
            local function target(id)
                local f, s = follower(id), spell()
                if not owned(f) or f.missionID or (s.followerTypeID and f.followerTypeID ~= s.followerTypeID) then return end
                if s.abilityID then
                    if not ability(s.abilityID) then return end
                    for _, a in ipairs(abilities(f.abilities)) do if a.id == s.abilityID then return end end
                end
                return f
            end
            def("C_Garrison.CanSpellTargetFollowerIDWithAddAbility", function(id) return spell().abilityID ~= nil and target(id) ~= nil end)
            local function cast(id, replace)
                local f, s = target(id), spell()
                if not f then return end
                if s.abilityID then
                    f.abilities = f.abilities or {}
                    local index = #f.abilities + 1
                    if replace then
                        index = nil
                        for i, value in ipairs(f.abilities) do
                            if (ability(value) or {}).id == replace then index = i; break end
                        end
                        if not index then return end
                    end
                    f.abilities[index] = s.temporary and { id = s.abilityID, temporary = true } or s.abilityID
                elseif s.abilities then f.abilities = copy(s.abilities)
                elseif (s.itemLevelUpgrade or 0) > 0 and f.iLevel then f.iLevel = f.iLevel + s.itemLevelUpgrade
                else return end
                S.garrison.followerSpell = nil
                fire("GARRISON_FOLLOWER_UPGRADED", f.followerID)
                notify(f)
            end
            def("C_Garrison.CastSpellOnFollower", cast)
            def("C_Garrison.CastSpellOnFollowerAbility", cast)
            def("C_Garrison.CastItemSpellOnFollowerAbility", cast)

            -- Blizzard_GarrisonRecruiterUI stores a preference per recruiter and
            -- hires by the one-based index in the generated shortlist.
            local function recruiter() return S.garrison.recruiter or {} end
            local function canGenerate()
                local r = recruiter()
                return r.open ~= false and r.canGenerate ~= false and #(r.candidates or {}) > 0 and #(r.available or {}) == 0
            end
            local function canChoose() return canGenerate() and recruiter().canChoose ~= false end
            def("C_Garrison.CanGenerateRecruits", canGenerate)
            def("C_Garrison.CanSetRecruitmentPreference", canChoose)
            def("C_Garrison.GetRecruiterAbilityCategories", function() return copy(recruiter().categories or {}) end)
            local function choices(trait) return abilities(trait and recruiter().traits or recruiter().abilities) end
            def("C_Garrison.GetRecruiterAbilityList", function(trait, out)
                out = out or {}
                for i = #out, 1, -1 do out[i] = nil end
                for i, a in ipairs(choices(trait)) do out[i] = a end
                return out
            end)
            local function preference(id, trait)
                local r = recruiter()
                if not canChoose() then return end
                local isTrait = trait and trait ~= 0
                local selected = isTrait and trait or id
                if not selected or selected == 0 then r.preference = nil; return end
                for _, a in ipairs(choices(isTrait)) do
                    if a.id == selected then r.preference = { isAbility = not isTrait, id = selected }; return end
                end
            end
            def("C_Garrison.SetRecruitmentPreferences", preference)
            def("C_Garrison.GetRecruitmentPreferences", function()
                local pref = recruiter().preference
                if not pref then return end
                for _, a in ipairs(choices(not pref.isAbility)) do
                    if a.id == pref.id then return pref.isAbility, a.name, a.description, a.icon, a.id end
                end
            end)
            def("C_Garrison.GenerateRecruits", function(id, trait)
                if not canGenerate() then return end
                if id or trait then preference(id, trait) end
                local r = recruiter()
                r.available, r.candidates = r.candidates, nil
                fire("GARRISON_RECRUITMENT_FOLLOWERS_GENERATED")
            end)
            def("C_Garrison.GetAvailableRecruits", function() return copy(recruiter().available or {}) end)
            def("C_Garrison.GetRecruitAbilities", function(i)
                local f = (recruiter().available or {})[i]
                if f then return abilities(f.abilities) end
            end)
            def("C_Garrison.RecruitFollower", function(i)
                local r = recruiter()
                local f = (r.available or {})[i]
                if r.open == false or not f or not f.followerID or follower(f.followerID) then return end
                local existing, index = follower(f.garrFollowerID)
                if owned(existing) then return end
                f.isCollected = true
                local rows = S.garrison.followers or {}
                rows[index or (#rows + 1)] = f
                S.garrison.followers, r.available = rows, nil
                fire("GARRISON_RECRUIT_FOLLOWER_RESULT")
                fire("GARRISON_FOLLOWER_ADDED", f.followerID, f.name, f.className, f.level, f.quality, false, f.textureKit, f.followerTypeID)
                notify(f)
            end)
            def("C_Garrison.CloseRecruitmentNPC", function()
                local r = S.garrison.recruiter
                if r and r.open ~= false then r.open = false; fire("GARRISON_RECRUITMENT_NPC_CLOSED") end
            end)
        end
        def("C_Garrison.GetFollowerItems", function(id)
            local i = (S.garrison.items or {})[id]
            if i then return i.weaponItemID, i.weaponItemLevel, i.armorItemID, i.armorItemLevel end
        end)

        -- Blizzard_CovenantMissionTemplates merges overlapping lists. Blizzard_GarrisonMissionUI
        -- reuses the same output table on each update, and the adventure map requests a new list.
        local function available(m)
            return not (m.inProgress or m.canBeCompleted or m.completed or m.isCombatAlly) and m.available ~= false
        end
        if client == "forever" then
            -- The excluded GarrisonMonumentUI supplies caller shapes only. No
            -- panel or service is started. Replies require explicit outcomes.
            local function checkMonument(m)
                assert(type(m) == "table", "garrison.monument needs a record")
                local ids = {}
                checkedList(m.trophies, function(row)
                    if type(row) ~= "table" or not nonnegativeInteger(row.id) or row.id == 0 or ids[row.id] then return false end
                    ids[row.id] = true
                    return nonnegativeInteger(row.lockCode) and type(row.name) == "string"
                        and (row.lockReason == nil or nonnegativeInteger(row.lockReason))
                end, "garrison.monument needs ordered trophies with distinct IDs, lock codes and names")
                for _, key in ipairs({ "selectedID", "previewID" }) do
                    assert(m[key] == nil or ids[m[key]], "garrison.monument needs a known " .. key)
                end
                for _, key in ipairs({ "listResult", "selectionResult", "saveResult" }) do
                    assert(m[key] == nil or type(m[key]) == "boolean", "garrison.monument needs a boolean " .. key)
                end
            end
            local function trophy(name, fn, result)
                local path = "C_Trophy.Monument" .. name
                def(path, function(...)
                    local m = S.garrison.monument
                    if m and (not result or m[result] ~= nil) then return fn(m, ...) end
                    if st.onDefault then st.onDefault(path, ...) end
                end)
            end
            local function byID(m, id)
                for _, row in ipairs(m.trophies) do if row.id == id then return row end end
            end
            trophy("GetCount", function(m) return #m.trophies end)
            trophy("GetSelectedTrophyID", function(m) return m.selectedID end)
            trophy("GetTrophyInfoByIndex", function(m, index)
                local r = m.trophies[index]
                if r then return r.id, r.lockCode, r.lockReason, r.name end
            end)
            trophy("LoadList", function(m)
                event("GARRISON_MONUMENT_LIST_LOADED", m.listResult)
            end, "listResult")
            trophy("LoadSelectedTrophyID", function(m)
                event("GARRISON_MONUMENT_SELECTED_TROPHY_ID_LOADED", m.selectionResult)
            end, "selectionResult")
            trophy("ChangeAppearanceToTrophyID", function(m, id)
                if byID(m, id) then m.previewID = id end
            end)
            trophy("RevertAppearanceToSaved", function(m) m.previewID = m.selectedID end)
            trophy("SaveSelection", function(m, id)
                local row = byID(m, id)
                if not row or row.lockCode ~= global("MATCH_CONDITION_SUCCESS") then return end
                if m.saveResult then m.selectedID, m.previewID = id, id end
                event("GARRISON_MONUMENT_REPLACED", m.saveResult)
            end, "saveResult")
            local setGarrison = capi.areas.garrison
            capi.areas.garrison = function(value)
                local before, nextState = S.garrison, value or {}
                assert(type(nextState) == "table", "garrison needs a table or false")
                if nextState.monument ~= nil then checkMonument(nextState.monument) end
                local kind, received = nextState.missionNPCFollowerTypeID, nextState.shipmentsReceived
                assert(kind == nil or nonnegativeInteger(kind), "garrison needs a numeric missionNPCFollowerTypeID")
                assert(received == nil or nonnegativeInteger(received), "garrison needs a nonnegative shipmentsReceived count")
                local shown = nextState.landingPageShown
                assert(shown == nil or type(shown) == "boolean", "garrison needs a boolean landingPageShown")
                local events = {}
                if (shown == true) ~= (before.landingPageShown == true) then
                    events[#events+1] = { shown and "GARRISON_SHOW_LANDING_PAGE" or "GARRISON_HIDE_LANDING_PAGE", n = 1 }
                end
                if nextState.atMissionNPC and kind and (not before.atMissionNPC or kind ~= before.missionNPCFollowerTypeID) then
                    events[#events+1] = { "GARRISON_MISSION_NPC_OPENED", kind, n = 2 }
                elseif before.atMissionNPC and not nextState.atMissionNPC then
                    events[#events+1] = { "GARRISON_MISSION_NPC_CLOSED", n = 1 }
                end
                if received and before.shipmentsReceived and received > before.shipmentsReceived then
                    events[#events+1] = { "GARRISON_SHIPMENT_RECEIVED", n = 1 }
                end
                local seen = {}
                for _, m in ipairs(before.missions or {}) do
                    if m.missionID then seen[m.missionID] = true end
                end
                for _, m in ipairs(nextState.missions or {}) do
                    if m.isRandom then
                        assert(nonnegativeInteger(m.missionID) and nonnegativeInteger(m.followerTypeID),
                            "garrison random missions need missionID and followerTypeID")
                        if before.missions and not seen[m.missionID] and available(m) then
                            events[#events+1] = { "GARRISON_RANDOM_MISSION_ADDED", m.followerTypeID, m.missionID, n = 3 }
                            seen[m.missionID] = true
                        end
                    end
                end
                setGarrison(value)
                return events
            end
        end
        local function missions(kind, flag, out)
            out = out or {}
            for i = #out, 1, -1 do out[i] = nil end
            for _, m in ipairs(S.garrison.missions or {}) do
                if m.followerTypeID == kind and (flag == "available" and available(m) or flag ~= "available" and m[flag]) then out[#out + 1] = copy(m) end
            end
            return out
        end
        def("C_Garrison.GetInProgressMissions", function(first, kind)
            if type(first) == "table" then return missions(kind, "inProgress", first) end
            return missions(first, "inProgress")
        end)
        def("C_Garrison.GetCompleteMissions", function(kind) return missions(kind, "canBeCompleted") end)

        -- GarrisonInfoDocumentation, GarrisonMissionTemplates and CovenantMissionUI.
        -- A drafted party reserves its members. Dispatch starts the clock, and
        -- the completion response precedes reward collection. Outcomes are seeded.
        local function installMissions()
            local function api(name, fn) def("C_Garrison." .. name, fn) end
            local function mission(id)
                for _, m in ipairs(S.garrison.missions or {}) do if m.missionID == id then return m end end
                return nil
            end
            local function follower(id)
                for _, f in ipairs(S.garrison.followers or {}) do
                    if id and (f.followerID == id or f.garrFollowerID == id) then return f end
                end
                return nil
            end
            local function assigned(id)
                for _, m in ipairs(S.garrison.missions or {}) do
                    if not m.completed then
                        for i, fid in ipairs(m.followers or {}) do if id == fid then return m, i end end
                    end
                end
            end
            local function duration(m) return m.partyDurationSeconds or m.durationSeconds or 0 end
            local function remaining(m)
                if m.canBeCompleted or m.completed then return 0 end
                if m.endsAt then return math.max(0, math.ceil(m.endsAt - now())) end
                return m.timeLeftSeconds or duration(m)
            end
            api("GetAvailableMissions", function(first, kind)
                if type(first) == "table" then return missions(kind, "available", first) end
                return missions(first, "available")
            end)
            api("GetBasicMissionInfo", function(id) return copy(mission(id)) end)
            api("GetCombatAllyMission", function(kind)
                for _, m in ipairs(S.garrison.missions or {}) do
                    if m.followerTypeID == kind and m.isCombatAlly then return copy(m) end
                end
            end)
            api("HasAdventures", function()
                if S.garrison.hasAdventures ~= nil then return S.garrison.hasAdventures end
                for _, m in ipairs(S.garrison.missions or {}) do if m.followerTypeID == 123 then return true end end
                return false
            end)
            api("IsAtGarrisonMissionNPC", function() return S.garrison.atMissionNPC == true end)
            api("CloseMissionNPC", function()
                if not S.garrison.atMissionNPC then return end
                S.garrison.atMissionNPC = false
                fire("GARRISON_MISSION_NPC_CLOSED")
            end)
            api("AllowMissionStartAboveSoftCap", function(kind)
                return ((S.garrison.followerTypes or {})[kind] or {}).allowMissionStartAboveSoftCap == true
            end)
            api("GetNumFollowersOnMission", function(id) return #((mission(id) or {}).followers or {}) end)
            api("GetMissionMaxFollowers", function(id)
                local m = mission(id)
                if m then return m.numFollowers or m.maxFollowers or 1 end
            end)
            api("AreMissionFollowerRequirementsMet", function(id)
                local m = mission(id)
                return m ~= nil and m.requirementsMet ~= false and #(m.followers or {}) >= (m.minFollowers or m.numFollowers or 1)
            end)
            api("AddFollowerToMission", function(id, fid, slot)
                local m, f = mission(id), follower(fid)
                if not m or not available(m) or not f or f.isInactive or f.isCollected == false or f.plotID or f.missionID then return false end
                if f.followerTypeID and f.followerTypeID ~= m.followerTypeID then return false end
                fid = f.followerID or fid
                if assigned(fid) or #(m.followers or {}) >= d["C_Garrison.GetMissionMaxFollowers"](id) then return false end
                m.followers, m.boardSlots = m.followers or {}, m.boardSlots or {}
                if slot ~= nil then
                    if type(slot) ~= "number" or slot < 0 or slot % 1 ~= 0 or m.boardSlots[slot] then return false end
                    m.boardSlots[slot] = fid
                end
                m.followers[#m.followers + 1] = fid
                return true
            end)
            api("RemoveFollowerFromMission", function(id, fid, slot)
                local m, i = assigned(fid)
                if not m or m.missionID ~= id or not available(m) then return end
                if slot ~= nil and (m.boardSlots or {})[slot] ~= fid then return end
                for n, member in pairs(m.boardSlots or {}) do if member == fid then m.boardSlots[n] = nil end end
                table.remove(m.followers, i)
            end)
            api("StartMission", function(id)
                local m = mission(id)
                if not m or not available(m) or not d["C_Garrison.AreMissionFollowerRequirementsMet"](id) then return end
                local kind = m.followerTypeID
                local above = d["C_Garrison.IsAboveFollowerSoftCap"]
                if above and above(kind) and not d["C_Garrison.AllowMissionStartAboveSoftCap"](kind) then return end
                for _, fid in ipairs(m.followers or {}) do
                    local f = follower(fid)
                    if f then f.missionID = id end
                end
                m.inProgress, m.available, m.startedAt, m.endsAt = true, false, now(), now() + duration(m)
                fire("GARRISON_MISSION_STARTED", kind, id)
                fire("GARRISON_MISSION_LIST_UPDATE", kind)
                _G.C_Timer.After(duration(m), function()
                    if mission(id) ~= m or not m.inProgress or m.canBeCompleted then return end
                    m.canBeCompleted = true
                    fire("GARRISON_MISSION_FINISHED", kind, id)
                    fire("GARRISON_MISSION_LIST_UPDATE", kind)
                end)
            end)
            api("GetFollowerMissionTimeLeftSeconds", function(fid)
                local m = assigned(fid)
                if m and (m.inProgress or m.canBeCompleted) then return remaining(m) end
            end)
            api("GetFollowerMissionTimeLeft", function(fid)
                local seconds = d["C_Garrison.GetFollowerMissionTimeLeftSeconds"](fid)
                if seconds then return _G.SecondsToTime(seconds) end
            end)
            api("IsFollowerOnCompletedMission", function(fid)
                local m = assigned(fid)
                return m ~= nil and m.canBeCompleted == true
            end)
            api("GetMissionTimes", function(id)
                local m = mission(id)
                if m then return duration(m), remaining(m) end
            end)
            api("CastSpellOnMission", function(id)
                local m = mission(id)
                if not m or not available(m) then return end
                m.spellCasts = (m.spellCasts or 0) + 1
                fire("GARRISON_MISSION_LIST_UPDATE", m.followerTypeID)
            end)
            api("CanOpenMissionChest", function(id)
                local m = mission(id)
                return m ~= nil and m.canBeCompleted == true and m.chestReady == true
            end)
            local function collect(m)
                m.inProgress, m.canBeCompleted, m.chestReady, m.completed = false, false, false, true
                for _, fid in ipairs(m.followers or {}) do
                    local f = follower(fid)
                    if f and f.missionID == m.missionID then f.missionID = nil end
                end
                fire("GARRISON_MISSION_LIST_UPDATE", m.followerTypeID)
            end
            api("MarkMissionComplete", function(id)
                local m = mission(id)
                local ready = m ~= nil and m.canBeCompleted == true
                local won = ready and (m.success == true or m.success == nil and (m.autoCombatResult or {}).winner == true)
                fire("GARRISON_MISSION_COMPLETE_RESPONSE", id, ready, won, won and m.bonusRollSuccess == true,
                    copy(ready and m.followerDeaths or {}), copy(ready and m.autoCombatResult or nil))
                if ready then
                    if won then m.chestReady = true else collect(m) end
                end
            end)
            api("MissionBonusRoll", function(id)
                if not d["C_Garrison.CanOpenMissionChest"](id) then return end
                local m = mission(id)
                fire("GARRISON_MISSION_BONUS_ROLL_COMPLETE", id, m.bonusRollSuccess == true)
                collect(m)
            end)
            for name, key in pairs({ GetMissionName = "name", GetMissionLink = "link", GetFollowerTypeByMissionID = "followerTypeID",
                GetMissionSuccessChance = "successChance", GetMissionDeploymentInfo = "deployment", GetMissionEncounterIconInfo = "encounterIconInfo",
                GetAutoMissionEnvironmentEffect = "environmentEffect" }) do
                api(name, function(id) return copy((mission(id) or {})[key]) end)
            end
            for name, key in pairs({ GetPartyBuffs = "partyBuffs", GetFollowersSpellsForMission = "followerSpells",
                GetFollowersTraitsForMission = "followerTraits", GetMissionBonusAbilityEffects = "bonusEffects", GetAutoMissionBoardState = "boardState" }) do
                api(name, function(id) return copy((mission(id) or {})[key] or {}) end)
            end
            api("GetBuffedFollowersForMission", function(id, displayAbilities)
                local m = mission(id) or {}
                return copy(displayAbilities and m.counterAbilities or m.followerCounters or {})
            end)
            api("GetMissionRewardInfo", function(id, dbID)
                local m = mission(id) or {}
                return copy((m.rewardsByID or {})[dbID] or m.rewards or {})
            end)
            api("GetMissionTexture", function(textureID)
                local r = (S.garrison.missionTextures or {})[textureID]
                if r then return r.textureKit, r.posX, r.posY end
            end)
            api("GetMissionCost", function(id)
                local m = mission(id)
                if m then return m.baseCost or m.cost or 0, m.cost or m.baseCost or 0 end
            end)
            api("GetFollowerBiasForMission", function(id, fid) return ((mission(id) or {}).followerBias or {})[fid] or 0 end)
            api("GetPartyMentorLevels", function(id)
                local m = mission(id)
                if m then return m.mentorLevel, m.mentorItemLevel end
            end)
            api("GetPartyMissionInfo", function(id)
                local m = mission(id)
                if not m then return end
                local t = duration(m)
                return m.partyDuration or _G.SecondsToTime(t), t, t < (m.durationSeconds or t), m.successChance or 0,
                    copy(m.partyBuffs or {}), copy(m.missionEffects or {}), m.xpBonus or 0, copy(m.currencyMultipliers or {}), m.goldMultiplier or 1
            end)
            local function enemies(m) return m.encounters or (m.deployment or {}).enemies or {} end
            api("GetMissionCompleteEncounters", function(id) return copy(enemies(mission(id) or {})) end)
            api("GetMissionDisplayIDs", function(id)
                local m = mission(id) or {}
                local allies, foes = {}, {}
                for i, fid in ipairs(m.followers or {}) do allies[i] = copy((follower(fid) or {}).displayIDs or {}) end
                for i, enemy in ipairs(enemies(m)) do foes[i] = enemy.displayID end
                return allies, foes
            end)
            api("IsEnvironmentCountered", function(id) return (mission(id) or {}).environmentCountered == true end)
            local function counter(m, fid, mechanic)
                return ((m.counters or {})[fid] or {})[mechanic]
            end
            api("IsMechanicFullyCountered", function(id, fid, mechanic, ability)
                local a = counter(mission(id) or {}, fid, mechanic)
                return a == true or a ~= nil and a == ability
            end)
            api("GetMissionUncounteredMechanics", function(id)
                local m, out = mission(id) or {}, {}
                for i, e in ipairs(enemies(m)) do
                    local missing = {}
                    for _, r in pairs(e.mechanics or {}) do
                        local key, covered = r.mechanicID or r.id, false
                        for _, fid in ipairs(m.followers or {}) do if counter(m, fid, key) then covered = true; break end end
                        if not covered then missing[#missing + 1] = key end
                    end
                    out[i] = missing
                end
                return out
            end)
            api("GetAllEncounterThreats", function(kind)
                local out, seen = {}, {}
                for _, m in ipairs(S.garrison.missions or {}) do
                    if m.followerTypeID == kind then
                        for _, e in ipairs(enemies(m)) do
                            for _, r in ipairs(e.mechanics or {}) do
                                local key = r.mechanicID or r.id
                                if key and not seen[key] then seen[key], out[#out + 1] = true, copy(r) end
                            end
                        end
                    end
                end
                return out
            end)
            api("GetFollowerMissionCompleteInfo", function(fid)
                local f = follower(fid)
                if f then return copy(f.completeInfo or f) end
            end)
            api("GetFollowerAutoCombatStats", function(id) return copy((follower(id) or {}).autoCombatStats) end)
            api("GetFollowerAutoCombatSpells", function(id, level)
                local f = follower(id)
                if not f then return end
                local r = (f.autoCombatByLevel or {})[level] or f
                return copy(r.autoCombatSpells or {}), copy(r.autoCombatAutoAttack)
            end)
            api("GetCombatLogSpellInfo", function(id)
                local spell = (S.garrison.combatSpells or {})[id]
                if spell then return copy(spell) end
                for _, f in ipairs(S.garrison.followers or {}) do
                    if (f.autoCombatAutoAttack or {}).autoCombatSpellID == id then return copy(f.autoCombatAutoAttack) end
                    for _, r in ipairs(f.autoCombatSpells or {}) do if r.autoCombatSpellID == id then return copy(r) end end
                end
            end)
            api("GetAutoCombatDamageClassValues", function() return copy(S.garrison.damageClasses or {}) end)
            for name, key in pairs({ GetAutoMissionTargetingInfo = "targeting", GetAutoMissionTargetingInfoForSpell = "spellTargeting" }) do
                api(name, function(id, source, slot) return copy((((mission(id) or {})[key] or {})[source] or {})[slot] or {}) end)
            end
            api("RegenerateCombatLog", function(id)
                local m = mission(id)
                if not m or not m.autoCombatResult then return false end
                m.combatLog = copy(m.autoCombatResult.combatLog or {})
                return true
            end)
            api("SetAutoCombatSpellFastForward", function(state) S.garrison.fastForward = state end)
        end
        installMissions()

        local function api(name, fn) def("C_Garrison." .. name, fn) end
        local function find(rows, key, id)
            for i, r in ipairs(rows or {}) do if id and r[key] == id then return r, i end end
            return nil
        end
        -- GarrisonFollowerOptions maps follower types to sites. The architect
        -- uses the original garrison for calls with no site argument.
        local siteTypes = { [1] = 2, [2] = 2, [4] = 3, [22] = 9, [123] = 111 }
        local function installSites()
            local function here(kind, key)
                local loc = (C() or {}).location
                local g = site(kind)
                return g ~= nil and loc ~= nil and loc.mapID ~= nil and loc.mapID == g[key]
            end
            api("GetGarrisonInfo", function(kind)
                local g = site(kind)
                if g then return g.level, g.mapTextureKit, g.townHallX, g.townHallY end
            end)
            api("GetCurrencyTypes", function(kind)
                local g = site(kind)
                if g then return g.currencyID, g.secondaryCurrencyID end
            end)
            api("IsOnGarrisonMap", function() return here(2, "mapID") end)
            api("IsOnShipyardMap", function() return here(2, "shipyardMapID") end)
            api("IsPlayerInGarrison", function(kind) return here(kind, "mapID") or here(kind, "shipyardMapID") end)
            api("HasShipyard", function() return (site(2) or {}).hasShipyard == true end)
            api("IsInvasionAvailable", function() return (site(2) or {}).invasionAvailable == true end)
            api("IsVisitGarrisonAvailable", function() return S.garrison.visitAvailable == true end)
            api("IsUsingPartyGarrison", function() return S.garrison.usingParty == true end)
            api("SetUsingPartyGarrison", function(on)
                if not on or S.garrison.visitAvailable then S.garrison.usingParty = on end
            end)
            api("ShouldShowMapTab", function(kind) return (site(kind) or {}).showMapTab == true end)
            api("IsLandingPageMinimapButtonVisible", function(kind)
                local g = site(kind)
                return g ~= nil and g.minimapVisible ~= false
            end)
            api("GetLandingPageItems", function(kind)
                local out = copy((site(kind) or {}).landingItems or {})
                for _, m in ipairs(S.garrison.missions or {}) do
                    if (m.garrisonType or siteTypes[m.followerTypeID]) == kind and (m.inProgress or m.canBeCompleted) then
                        out[#out + 1] = copy(m)
                    end
                end
                return out
            end)
            api("GetGarrisonUpgradeCost", function(kind)
                local g = site(siteTypes[kind])
                if g then return g.upgradeCost or 0, g.upgradeGold or 0 end
            end)
            api("CanUpgradeGarrison", function() return (site(2) or {}).canUpgrade == true end)
            api("RequestGarrisonUpgradeable", function(kind)
                fire("GARRISON_UPGRADEABLE_RESULT", (site(siteTypes[kind]) or {}).canUpgrade == true)
            end)
            api("UpgradeGarrison", function(kind)
                local g = site(siteTypes[kind])
                if g and g.canUpgrade then g.level, g.canUpgrade = (g.level or 0) + 1, false end
            end)
            for name, info in pairs({ CloseArchitect = { "architectOpen", "GARRISON_ARCHITECT_CLOSED" },
                CloseGarrisonTradeskillNPC = { "tradeskillOpen", "GARRISON_TRADESKILL_NPC_CLOSED" },
                CloseTalentNPC = { "currentTreeID", "GARRISON_TALENT_NPC_CLOSED" },
                CloseTradeskillCrafter = { "shipmentContainerID", "SHIPMENT_CRAFTER_CLOSED" } }) do
                api(name, function()
                    if S.garrison[info[1]] then S.garrison[info[1]] = nil; fire(info[2]) end
                end)
            end

            -- Blizzard_GarrisonBuildingUI reads the same first 17 fields for
            -- a blueprint and an owned building. Empty plots have no owner.
            local function architect() return site(2) or {} end
            local function plot(id) return find(architect().plots, "id", id) end
            local function owned(id) return find(architect().buildings, "plotID", id) end
            local function blueprint(id) return find(architect().blueprints, "buildingID", id) end
            local function fits(p, b) return p and b and p.size == b.size and not p.locked end
            local function upgrade(b) return (b.upgrades or {})[(b.rank or 1) + 1] end
            local function left(o) return o.endsAt and math.max(0, math.ceil(o.endsAt - now())) or o.timeRemaining or 0 end
            api("GetPlots", function(kind) return copy((site(siteTypes[kind]) or {}).plots or {}) end)
            api("GetGarrisonPlotsInstancesForMap", function(id)
                local rows = {}
                for _, g in pairs(S.garrison.sites or {}) do
                    if g.mapID == id then
                        for _, p in ipairs(g.plots or {}) do
                            rows[#rows + 1] = { buildingPlotInstanceID = p.id, name = p.name, atlasName = p.atlasName,
                                position = _G.CreateVector2D(p.x or 0, p.y or 0) }
                        end
                    end
                end
                return rows
            end)
            api("GetBuildingSizes", function() return copy(architect().buildingSizes or {}) end)
            api("GetBuildingsForSize", function(kind, size)
                local out = {}
                for _, b in ipairs((site(kind) or {}).blueprints or {}) do
                    if (b.uiTab or b.size) == size then out[#out + 1] = copy(b) end
                end
                return out
            end)
            api("GetTabForPlot", function(id) local p = plot(id); if p then return p.uiTab or p.size end end)
            api("GetBuildingsForPlot", function(id)
                local out, p = {}, plot(id)
                for _, b in ipairs(architect().blueprints or {}) do if fits(p, b) then out[#out + 1] = b.buildingID end end
                return out
            end)
            api("GetPlotsForBuilding", function(id)
                local out, b = {}, blueprint(id)
                for _, p in ipairs(architect().plots or {}) do if fits(p, b) then out[#out + 1] = p.id end end
                return out
            end)
            local function info(b, o)
                if not b then return end
                local rank = b.rank or 1
                local can = b.canUpgrade ~= false and upgrade(b) ~= nil
                local fields = { b.buildingID, b.name, b.textureKit, b.icon, b.description, rank, b.currencyID,
                    b.currencyQty, b.goldQty, b.buildTime, b.needsPlan == true, b.isPrebuilt == true, copy(b.possSpecs or {}),
                    copy(b.upgrades or {}), can, not upgrade(b), b.hasFollowerSlot == true }
                if not o then return unpack(fields, 1, 17) end
                fields[18], fields[19], fields[20] = copy(o.knownSpecs or {}), o.currSpec, o.specCooldown
                fields[21], fields[22], fields[23] = o.isBuilding == true, o.startTime, o.buildDuration
                fields[24], fields[25] = _G.SecondsToTime(left(o)), o.canActivate == true
                return unpack(fields, 1, 25)
            end
            api("GetBuildingInfo", function(id) return info((blueprint(id))) end)
            api("GetOwnedBuildingInfo", function(id)
                local o = owned(id)
                if o then return info(blueprint(o.buildingID) or o, o) end
            end)
            api("GetOwnedBuildingInfoAbbrev", function(id)
                local o = owned(id)
                if not o then return end
                local b = blueprint(o.buildingID) or o
                return o.buildingID, b.name, b.textureKit, b.icon, b.rank or 1, o.isBuilding == true, o.startTime,
                    o.buildDuration, o.canActivate == true, b.canUpgrade ~= false and upgrade(b) ~= nil, b.isPrebuilt == true
            end)
            api("GetBuildingTooltip", function(id)
                local b = blueprint(id)
                if b then return b.tooltip, b.currencyQty, b.goldQty, b.currencyID, b.buildTime, b.needsPlan == true end
            end)
            api("GetBuildingLockInfo", function(id)
                local b = blueprint(id)
                if b then return b.locked == true, b.lockReason end
            end)
            api("GetBuildingUpgradeInfo", function(id)
                local b = blueprint(upgrade(blueprint(id) or {}))
                if b then return b.buildingID, b.name, b.textureKit, b.icon, b.rank, b.currencyID, b.currencyQty, b.goldQty, b.buildTime, b.tooltip end
            end)
            api("GetBuildingSpecInfo", function(id)
                local r = (architect().specs or {})[id]
                if r then return r.name, r.tooltip, r.iconID end
            end)
            api("GetSpecChangeCost", function() return architect().specCurrencyID, architect().specCost end)
            api("SetBuildingSpecialization", function(id, spec)
                local o = owned(id)
                if o and not o.isBuilding and (architect().specs or {})[spec] then
                    o.currSpec = spec
                    fire("GARRISON_BUILDING_UPDATE", o.buildingID, id)
                end
            end)
            api("GetBuildingTimeRemaining", function(id)
                local o = owned(id)
                if o then local t = left(o); return t, _G.SecondsToTime(t) end
            end)
            local function construct(id, bid, previous)
                local g, p, b = architect(), plot(id), blueprint(bid)
                if not fits(p, b) or b.locked or b.needsPlan then return end
                local old, index = owned(id)
                if old and (old.isBuilding or old.buildingID and not previous) then return end
                g.buildings = g.buildings or {}
                local o = { plotID = id, buildingID = bid, uiTab = b.uiTab or p.size, isBuilding = true,
                    previous = old, startTime = now(), buildDuration = b.buildTime or 0, followerID = old and old.followerID }
                g.buildings[index or #g.buildings + 1] = o
                o.endsAt = now() + o.buildDuration
                fire("GARRISON_BUILDING_PLACED", id, not previous)
                _G.C_Timer.After(o.buildDuration, function()
                    if owned(id) ~= o or not o.isBuilding then return end
                    o.canActivate = true
                    fire("GARRISON_BUILDING_ACTIVATABLE", b.name, 2)
                end)
            end
            api("PlaceBuilding", function(id, bid) construct(id, bid, false) end)
            api("UpgradeBuilding", function(id)
                local o = owned(id)
                local b = o and blueprint(o.buildingID)
                if b and b.canUpgrade ~= false then construct(id, upgrade(b), true) end
            end)
            api("CancelConstruction", function(id)
                local o, index = owned(id)
                if not o or not o.isBuilding then return end
                if o.previous then architect().buildings[index] = o.previous else table.remove(architect().buildings, index) end
                fire("GARRISON_BUILDING_REMOVED", id, o.buildingID)
            end)
            api("SetBuildingActive", function(id)
                local o = owned(id)
                if not o or not o.canActivate then return end
                o.isBuilding, o.canActivate, o.previous = false, false, nil
                fire("GARRISON_BUILDING_ACTIVATED", id, o.buildingID)
            end)
            api("SwapBuildings", function(a, b)
                local first, second = owned(a), owned(b)
                if not first or first.isBuilding or second and second.isBuilding or not fits(plot(a), plot(b)) or plot(b).locked then return end
                local function move(o, id)
                    o.plotID = id
                    local f = find(S.garrison.followers, "followerID", o.followerID)
                    if f then f.plotID = id end
                    if o.buildingID then fire("GARRISON_BUILDING_UPDATE", o.buildingID, id) end
                end
                move(first, b)
                if second then move(second, a) end
            end)
        end
        installSites()

        -- Blizzard_GarrisonLandingPage lists building shipments by building ID, then follower
        -- and loose shipments by container ID. Both lookup paths use the same positional tuple.
        local function containers(kind, follower)
            local ids = {}
            for _, s in ipairs(S.garrison.shipments or {}) do
                if s.garrisonType == kind and not s.buildingID and (s.followerID ~= nil) == follower then ids[#ids + 1] = s.containerID end
            end
            return ids
        end
        local function shipment(key, id)
            if id == nil then return end
            for _, s in ipairs(S.garrison.shipments or {}) do
                if s[key] == id then
                    return s.name, s.texture, s.shipmentCapacity, s.shipmentsReady, s.shipmentsTotal, s.creationTime,
                        s.duration, s.timeleftString, s.itemName, s.itemIcon, s.itemQuality, s.itemID, s.followerID
                end
            end
        end
        def("C_Garrison.GetFollowerShipments", function(kind) return containers(kind, true) end)
        def("C_Garrison.GetLooseShipments", function(kind) return containers(kind, false) end)
        def("C_Garrison.GetLandingPageShipmentInfo", function(id) return shipment("buildingID", id) end)
        def("C_Garrison.GetLandingPageShipmentInfoByContainerID", function(id) return shipment("containerID", id) end)
        def("C_Garrison.RequestLandingPageShipmentInfo", function()
            -- GarrisonInfoDocumentation marks this payload-free event unique.
            for _, e in ipairs(S.queue) do if e[1] == "GARRISON_LANDINGPAGE_SHIPMENTS" then return end end
            fire("GARRISON_LANDINGPAGE_SHIPMENTS")
        end)

        -- GarrisonCapacitiveDisplay uses the seventh result for both the next
        -- order and the entire queue. A finished order still occupies capacity.
        local function installShipments()
            local function container() return find(S.garrison.shipments, "containerID", S.garrison.shipmentContainerID) end
            local function rows(key) return (container() or {})[key] or {} end
            api("GetLandingPageShipmentCount", function(kind)
                local count = 0
                for _, r in ipairs(S.garrison.shipments or {}) do
                    if r.garrisonType == kind then count = count + (r.shipmentsTotal or 0) end
                end
                return count
            end)
            api("IsOnShipmentQuestForNPC", function() return (container() or {}).onQuest == true end)
            api("GetShipmentContainerInfo", function()
                local r = container()
                if r then return r.pendingText, r.description end
            end)
            api("GetShipmentItemInfo", function()
                local r = container()
                if r then return r.itemName, r.itemIcon, r.itemQuality, r.itemID, r.followerID, r.duration end
            end)
            api("GetNumShipmentReagents", function() return #rows("reagents") end)
            api("GetNumShipmentCurrencies", function() return #rows("currencies") end)
            api("GetShipmentReagentInfo", function(i)
                local r = rows("reagents")[i]
                if r then return r.name, r.texture, r.quality, r.needed, r.quantity, r.itemID end
            end)
            api("GetShipmentReagentItemLink", function(i) return (rows("reagents")[i] or {}).link end)
            api("GetShipmentReagentCurrencyInfo", function(i)
                local r = rows("currencies")[i]
                if r then return r.currencyID, r.needed end
            end)
            api("GetNumPendingShipments", function() return #rows("pending") end)
            api("GetPendingShipmentInfo", function(i)
                local r, order = container(), rows("pending")[i]
                if order then
                    local left = order.endsAt and math.max(0, math.ceil(order.endsAt - now())) or order.remaining
                    return r.itemName, r.itemIcon, r.itemQuality, r.itemID, r.followerID, r.duration, left
                end
            end)
            api("RequestShipmentInfo", function()
                local r = container() or {}
                fire("SHIPMENT_CRAFTER_INFO", r.containerID and 1 or 0, #(r.pending or {}),
                    r.shipmentCapacity or 0, r.shipmentsTotal or 0, r.plotID or 0)
            end)
            api("RequestShipmentCreation", function(n)
                local r = container()
                if not r or type(n) ~= "number" or n <= 0 or n % 1 ~= 0 then return end
                local pending = r.pending or {}
                local total = r.shipmentsTotal or #pending
                if total + n > (r.shipmentCapacity or 0) then return end
                local costs = {}
                for _, key in ipairs({ "reagents", "currencies" }) do
                    for _, c in ipairs(rows(key)) do
                        if c.quantity ~= nil then
                            local cost = (c.needed or 0) * n
                            if c.quantity < cost then return end
                            costs[c] = cost
                        end
                    end
                end
                for c, cost in pairs(costs) do c.quantity = c.quantity - cost end
                local last = pending[#pending] or {}
                local start = math.max(now(), last.endsAt or now() + (last.remaining or 0))
                r.pending, r.shipmentsTotal, r.shipmentsReady = pending, total + n, r.shipmentsReady or 0
                if total == 0 then r.creationTime = _G.GetServerTime() end
                for i = 1, n do
                    local order = { endsAt = start + i * (r.duration or 0) }
                    pending[#pending + 1] = order
                    _G.C_Timer.After(order.endsAt - now(), function()
                        if find(S.garrison.shipments, "containerID", r.containerID) ~= r then return end
                        r.shipmentsReady = r.shipmentsReady + 1
                        fire("SHIPMENT_UPDATE", false, r.followerID ~= nil)
                    end)
                end
                fire("SHIPMENT_UPDATE", true, r.followerID ~= nil)
                fire("SHIPMENT_CRAFTER_REAGENT_UPDATE")
            end)
        end
        installShipments()

        -- OrderHallTalents sorts the returned talents in place. A completed, unseen talent
        -- belongs to the site and is distinct from a talent still being researched.
        def("C_Garrison.GetTalentTreeIDsByClassID", function(kind, classID)
            local ids = {}
            for _, t in ipairs(S.garrison.trees or {}) do
                if t.garrisonType == kind and (t.isClassAgnostic or t.classID == classID) then ids[#ids + 1] = t.treeID end
            end
            if #ids > 0 then return ids end
        end)
        local function installResearch()
            local function tree(id) return find(S.garrison.trees, "treeID", id) end
            local function talent(id)
                for _, t in ipairs(S.garrison.trees or {}) do
                    local r = find(t.talents, "id", id)
                    if r then return r, t end
                end
                return nil
            end
            local function refresh(r)
                if r and r.endsAt then r.timeRemaining = math.max(0, math.ceil(r.endsAt - now())) end
                return r
            end
            api("GetTalentTreeInfo", function(id)
                local t = copy(tree(id))
                if t then for _, r in ipairs(t.talents or {}) do refresh(r) end end
                return t
            end)
            api("GetTalentInfo", function(id) return refresh(copy(talent(id))) end)
            api("GetCurrentGarrTalentTreeID", function() return S.garrison.currentTreeID end)
            api("GetCurrentGarrTalentTreeFriendshipFactionID", function() return (tree(S.garrison.currentTreeID) or {}).friendshipFactionID end)
            api("GetGarrisonTalentTreeCurrencyTypes", function(id) return (tree(id) or {}).currencyType end)
            api("GetGarrisonTalentTreeType", function(id) return (tree(id) or {}).treeType end)
            api("GetTalentUnlockWorldQuest", function(id) return (talent(id) or {}).worldQuestID end)
            api("GetCurrentCypherEquipmentLevel", function() return S.garrison.cypherLevel or 0 end)
            api("GetMaxCypherEquipmentLevel", function() return S.garrison.maxCypherLevel or 0 end)
            api("GetCyphersToNextEquipmentLevel", function() return S.garrison.cyphersToNext or 0 end)
            api("GetTalentPointsSpentInTalentTree", function(id)
                local points = 0
                for _, r in ipairs((tree(id) or {}).talents or {}) do points = points + (r.talentRank or 0) end
                return points
            end)
            api("GetTalentTreeResetInfo", function(id)
                local t = tree(id) or {}
                return t.resetGoldCost or 0, copy(t.resetCurrencyCosts or {})
            end)
            api("GetTalentTreeTalentPointResearchInfo", function(id, rank, tid, point, respec)
                local r, t = talent(id)
                if not r or t.treeID ~= tid then return 0, {}, 0 end
                local cost = respec and (t.respecCosts or {})[point] or (t.pointCosts or {})[point] or (r.rankCosts or {})[rank] or r
                return cost.researchGoldCost or 0, copy(cost.researchCurrencyCosts or {}), cost.researchDuration or 0
            end)
            api("IsTalentConditionMet", function(id)
                local r = talent(id)
                if not r then return false end
                local pre = r.prerequisiteTalentID or 0
                local parent = talent(pre) or {}
                if r.conditionMet == false or pre > 0 and not parent.researched and (parent.talentRank or 0) == 0 then
                    return false, r.playerConditionReason
                end
                return true
            end)
            api("ResearchTalent", function(id, rank)
                local r, t = talent(id)
                if not r or r.isBeingResearched or rank ~= (r.talentRank or 0) + 1 or rank > (r.talentMaxRank or 1) then return end
                if not d["C_Garrison.IsTalentConditionMet"](id) then return end
                local kind = t.garrisonType
                local point = d["C_Garrison.GetTalentPointsSpentInTalentTree"](t.treeID) + 1
                local _, _, delay = d["C_Garrison.GetTalentTreeTalentPointResearchInfo"](id, rank, t.treeID, point, false)
                r.isBeingResearched, r.startTime, r.endsAt = true, _G.GetServerTime(), now() + delay
                fire("GARRISON_TALENT_RESEARCH_STARTED", kind, t.treeID, id)
                local function complete()
                    if talent(id) ~= r or not r.isBeingResearched then return end
                    r.isBeingResearched, r.talentRank, r.researched, r.selected = false, rank, true, true
                    r.timeRemaining, r.endsAt = 0, nil
                    local g = site(kind)
                    if g then g.completeTalentID = id end
                    fire("GARRISON_TALENT_COMPLETE", kind, true)
                    fire("GARRISON_TALENT_UPDATE", kind)
                end
                if delay > 0 then _G.C_Timer.After(delay, complete) else complete() end
            end)
            api("ClearCompleteTalent", function(kind)
                local g = site(kind)
                if g then g.completeTalentID = nil end
            end)
        end
        installResearch()
        def("C_Garrison.GetCompleteTalent", function(kind)
            local g = site(kind)
            return g and g.completeTalentID
        end)
    end

    if client == "forever" then
        -- CTProbe 71346 and ChatFrameUtilOverrides: visibility and explicit enrollment are separate.
        local status = (_G.Enum or {}).PlayerMentorshipStatus or { None = 0, Mentor = 2 }
        S.mentorship = {}
        capi.areas.mentorship = function(v)
            local x = v == false and {} or copy(v)
            if type(x) ~= "table" then error("st.capi.set: mentorship must be a table or false", 0) end
            local previous = S.mentorship.status or status.None
            S.mentorship = x
            if previous ~= (x.status or status.None) then return { { "MENTORSHIP_STATUS_CHANGED", n = 1 } } end
            return {}
        end
        def("C_PlayerMentorship.IsActivePlayerConsideredNewcomer", function()
            local x = S.mentorship
            if x.consideredNewcomer ~= nil then return x.consideredNewcomer == true end
            return x.status ~= status.Mentor
        end)
        def("C_PlayerMentorship.IsMentorRestricted", function() return S.mentorship.restricted == true end)
        def("C_PlayerMentorship.GetMentorLevelRequirement", function() return S.mentorship.level end)
        def("C_PlayerMentorship.GetMentorRequirements", function()
            local x = S.mentorship
            return copy(x.achievementIDs or {}), copy(x.optionalAchievementIDs or {}), x.optionalCompleteAtLeastCount or 0
        end)
        def("C_PlayerMentorship.GetMentorshipStatus", function(loc)
            local guid = loc.guid or loc.communityClubInviterGUID or (loc.unit and _G.UnitGUID(loc.unit))
            if loc.unit == "player" or (guid and guid == _G.UnitGUID("player")) then return S.mentorship.status or status.None end
            return (S.mentorship.byGUID or {})[guid] or status.None
        end)

        -- The LFG leaver flag belongs to the player, independently of an active keystone's warning clock.
        S.instanceLeaver = false
        capi.areas.instanceLeaver = function(v)
            if type(v) ~= "boolean" then error("st.capi.set: instanceLeaver must be boolean", 0) end
            if S.instanceLeaver == v then return {} end
            S.instanceLeaver = v
            return { { "INSTANCE_LEAVER_STATUS_CHANGED", v, n = 2 } }
        end
        def("C_InstanceLeaver.IsPlayerLeaver", function() return S.instanceLeaver end)
    end

    -- ONE challenge mode store (ctx.state and ctx.character both name it): maps keyed by id or a list of { id = }, active a map id or
    -- { mapID, level, affixes, wasEnergized }, affixes, score, rating = { currentSeasonScore, runs }.
    capi.areas.challenge = function(v)
        local x = v == false and {} or copy(v)
        if type(x) ~= "table" then error("st.capi.set: challenge is { active = mapID, maps = { [id] = { name =, timeLimit = } }, affixes =, score = }", 0) end
        local maps = {}
        for k, m in pairs(x.maps or {}) do if type(m) == "table" and m.id ~= nil then maps[m.id] = m else maps[k] = m end end
        x.maps, x.affixes = maps, x.affixes or {}
        if type(x.active) == "number" then x.active = { mapID = x.active } end
        if x.active and x.active.leaverWarningSeconds then x.active.warningEndsAt = now() + x.active.leaverWarningSeconds end
        local events = {}
        if client == "forever" then
            local prior, active = S.challenge.active, x.active
            if x.frameOpen == true and S.challenge.frameOpen ~= true then
                events[#events+1] = { "CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN", n = 1 }
            end
            if prior and active and prior.mapID == active.mapID and (prior.deaths or 0) ~= (active.deaths or 0) then
                events[#events+1] = { "CHALLENGE_MODE_DEATH_COUNT_UPDATED", n = 1 }
            end
            if prior and prior.mapID and not active and x.completion and x.completion.mapChallengeModeID == prior.mapID
                and (not prior.level or not x.completion.level or prior.level == x.completion.level)
                and not sameValue(x.completion, S.challenge.completion) then
                events[#events+1] = { "CHALLENGE_MODE_COMPLETED", n = 1 }
            end
        end
        S.challenge = x
        return events
    end
    -- ONE equipment set store (ctx.state and ctx.character both name it): a list of { id, name, icon, items }, or { [setID] = { name, icon } }.
    capi.areas.equipmentSets = function(v)
        local list = {}
        if type(v) == "table" then
            if v[1] ~= nil or next(v) == nil then list = copy(v)
            else
                local ids = {}
                for id in pairs(v) do ids[#ids + 1] = id end
                table.sort(ids)
                for i, id in ipairs(ids) do list[i] = copy(v[id]); list[i].id = list[i].id or id end
            end
        end
        S.equipmentSets = list
        return { { "EQUIPMENT_SETS_CHANGED", n = 1 } }
    end
    S.equipmentSets = {}
    -- Areas the character state keeps (tests/fake_character.lua): bnet is the Battle.net half of its social area, secrets its secrets area.
    capi.areas.bnet = function(v)
        local soc = {}
        for k, x in pairs((C() or {}).social or {}) do soc[k] = x end
        soc.bnet = v ~= false and (v.friends or v) or nil
        return st.character.set({ social = soc })
    end
    capi.areas.secrets = function(v) return st.character.set({ secrets = v }) end
    S.challenge = { maps = {}, affixes = {} }
    S.used, S.locked, S.rangeChecks, S.whispers, S.invites = {}, {}, {}, {}, {}

    -- ===== item locations and the cursor =====
    local function locOf(loc)
        if type(loc) ~= "table" then return nil end
        if type(loc.GetBagAndSlot) == "function" and (loc.IsBagAndSlot == nil or loc:IsBagAndSlot()) then
            local b, s = loc:GetBagAndSlot()
            if b then return "bag", b, s end
        end
        if type(loc.GetEquipmentSlot) == "function" then local e = loc:GetEquipmentSlot(); if e then return "equip", e end end
        if loc.bagID then return "bag", loc.bagID, loc.slotIndex end
        if loc.equipmentSlotIndex then return "equip", loc.equipmentSlotIndex end
    end
    local function itemAt(loc)
        local kind, a, b = locOf(loc)
        local c = C()
        if not c then return nil end
        if kind == "bag" then local bag = c.bags[a]; return bag and bag.slots[b], kind, a, b end
        if kind == "equip" then return st.character.worn("player", a), kind, a end
    end
    if client == "forever" then
        -- RuneforgeUtil, ItemUtil and ItemInteractionUI read power and item data.
        -- Only explicit item fixtures determine Runeforge eligibility and cost.
        area("runeforge", nil, {})
        local function validID(id) return nonnegativeInteger(id) and id > 0 end
        local function validPowerFilter(row)
            return type(row) == "table" and (row.filter == nil or
                (nonnegativeInteger(row.filter) and row.filter <= Enum.RuneforgePowerFilterMeta.MaxValue))
        end
        local function checkLists(rows)
            checkedList(rows, function(row)
                if not validPowerFilter(row) then return false end
                checkedList(row.primary, validID, "runeforge needs primary power IDs")
                checkedList(row.other, validID, "runeforge needs other power IDs")
                return true
            end, "runeforge needs power lists with optional filters")
        end
        local setRuneforge = capi.areas.runeforge
        capi.areas.runeforge = function(v)
            if v == false then return setRuneforge(v) end
            assert(type(v) == "table" and (v.powers == nil or type(v.powers) == "table"),
                "runeforge needs an optional powers map or false")
            for id, row in pairs(v.powers or {}) do
                assert(nonnegativeInteger(id) and id > 0 and type(row) == "table", "runeforge powers need IDs and power records")
                if row.slots ~= nil then
                    checkedList(row.slots, function(name) return type(name) == "string" end, "runeforge slots need a list of names")
                end
            end
            assert(v.craftSpellID == nil or nonnegativeInteger(v.craftSpellID), "runeforge.craftSpellID needs a spell ID")
            if v.powerLists ~= nil then checkLists(v.powerLists) end
            if v.journalLists ~= nil then
                checkedList(v.journalLists, function(row)
                    if not validPowerFilter(row) then return false end
                    for _, key in ipairs({ "classID", "specID", "covenantID" }) do
                        if row[key] ~= nil and not nonnegativeInteger(row[key]) then return false end
                    end
                    checkedList(row.ids, validID, "runeforge needs journal power IDs")
                    return true
                end, "runeforge needs journal lists with optional IDs and filters")
            end
            for _, key in ipairs({ "currencies", "modifiers" }) do
                if v[key] ~= nil then
                    checkedList(v[key], function(id) return nonnegativeInteger(id) and id > 0 end, "runeforge." .. key .. " needs a list of IDs")
                end
            end
            local learned = v.newPowerID
            assert(learned == nil or (validID(learned) and v.powers and v.powers[learned]),
                "runeforge.newPowerID needs a power in this snapshot")
            local before = S.runeforge
            local events = setRuneforge(v)
            if before.powers then
                local updated = {}
                for id, row in pairs(v.powers or {}) do
                    if not sameValue(before.powers[id], row) then updated[#updated + 1] = id end
                end
                table.sort(updated)
                for _, id in ipairs(updated) do events[#events + 1] = { "RUNEFORGE_POWER_INFO_UPDATED", id, n = 2 } end
            end
            if learned and learned ~= before.newPowerID then
                events[#events + 1] = { "NEW_RUNEFORGE_POWER_ADDED", learned, n = 2 }
            end
            return events
        end
        local function itemData(loc)
            local item = itemAt(loc)
            local runeforge = item and item.runeforge
            return type(runeforge) == "table" and runeforge or nil
        end
        local function power(id) return (S.runeforge.powers or {})[id] end
        -- Preserve the supplied ordering. Blizzard's power ranking is not inferred.
        def("C_LegendaryCrafting.GetRuneforgePowers", function(loc, filter)
            local data = loc == nil and S.runeforge or itemData(loc)
            local lists = data and data.powerLists or {}
            if loc ~= nil then checkLists(lists) end
            for _, row in ipairs(lists) do
                if row.filter == filter then return copy(row.primary), copy(row.other) end
            end
            return {}, {}
        end)
        def("C_LegendaryCrafting.GetRuneforgePowersByClassSpecAndCovenant", function(class, spec, covenant, filter)
            for _, row in ipairs(S.runeforge.journalLists or {}) do
                if row.classID == class and row.specID == spec and row.covenantID == covenant and row.filter == filter then
                    return copy(row.ids)
                end
            end
            return {}
        end)
        def("C_LegendaryCrafting.GetRuneforgeModifierInfo", function(loc, id, index, modifiers)
            local data = itemData(loc)
            if not data or type(data.modifierInfo) ~= "table" or type(modifiers) ~= "table" then return end
            for _, row in ipairs(data.modifierInfo) do
                if type(row) == "table" and row.powerID == id and row.index == index and type(row.modifiers) == "table"
                    and tCompare(row.modifiers, modifiers, 1) then
                    assert(type(row.name) == "string", "runeforge modifier needs a name")
                    checkedList(row.description, function(line) return type(line) == "string" end, "runeforge needs description lines")
                    return row.name, copy(row.description)
                end
            end
        end)
        def("C_LegendaryCrafting.MakeRuneforgeCraftDescription", function(loc, id, modifiers)
            if not locOf(loc) or not validID(id) then return end
            checkedList(modifiers, validID, "runeforge needs modifier IDs")
            return { baseItem = loc, runeforgePowerID = id, modifiers = copy(modifiers) }
        end)
        def("C_LegendaryCrafting.GetRuneforgePowerInfo", function(id)
            local info = copy(power(id))
            if not info then return nil end
            info.runeforgePowerID, info.slots = id, info.slots or {}
            return info
        end)
        def("C_LegendaryCrafting.GetRuneforgePowerSlots", function(id)
            local row = power(id)
            return copy(row and row.slots or {})
        end)
        for name, field in pairs({
            IsRuneforgeLegendary = "legendary",
            IsRuneforgeLegendaryMaxLevel = "maxLevel",
            IsValidRuneforgeBaseItem = "validBase",
        }) do
            def("C_LegendaryCrafting." .. name, function(loc)
                local row = itemData(loc)
                return row ~= nil and row[field] == true
            end)
        end
        def("C_LegendaryCrafting.GetRuneforgeLegendaryCost", function(loc)
            local row = itemData(loc)
            return copy(row and row.cost or {})
        end)
        def("C_LegendaryCrafting.GetRuneforgeLegendaryCraftSpellID", function() return S.runeforge.craftSpellID or 0 end)
        def("C_LegendaryCrafting.GetRuneforgeLegendaryCurrencies", function() return copy(S.runeforge.currencies or {}) end)
        def("C_LegendaryCrafting.GetRuneforgeModifiers", function() return copy(S.runeforge.modifiers or {}) end)
        def("C_LegendaryCrafting.GetRuneforgeLegendaryComponentInfo", function(loc)
            local row = itemData(loc)
            return row and copy(row.components)
        end)
        def("C_LegendaryCrafting.GetRuneforgeItemPreviewInfo", function(loc, powerID, modifiers)
            if powerID ~= nil or (modifiers ~= nil and (type(modifiers) ~= "table" or next(modifiers))) then return end
            local row = itemData(loc)
            return row and copy(row.preview)
        end)
        local function upgradeCost(base, candidate)
            local row, item = itemData(base), itemAt(candidate)
            if not row or not row.legendary or row.maxLevel or not item or type(row.upgrades) ~= "table" then return end
            local cost = row.upgrades[item.guid] or row.upgrades[item.id]
            if type(cost) == "table" then return cost end
        end
        def("C_LegendaryCrafting.GetRuneforgeLegendaryUpgradeCost", function(base, candidate)
            return copy(upgradeCost(base, candidate) or {})
        end)
        def("C_LegendaryCrafting.IsUpgradeItemValidForRuneforgeLegendary", function(base, candidate)
            return upgradeCost(base, candidate) ~= nil
        end)
        local function runeforgeMode(isUpgrade)
            local interaction = (C() or {}).interaction
            return interaction and (interaction.runeforgeIsUpgrade == true) == isUpgrade
                and _G.C_PlayerInteractionManager.IsValidNPCInteraction(_G.Enum.PlayerInteractionType.LegendaryCrafting)
        end
        local function configuredModifier(id)
            if not validID(id) then return false end
            for _, configured in ipairs(S.runeforge.modifiers or {}) do
                if id == configured then return true end
            end
            return false
        end
        -- RuneforgeCreateFrame dispatches after confirmation. Retain only a local request.
        def("C_LegendaryCrafting.CraftRuneforgeLegendary", function(description)
            if not runeforgeMode(false) or type(description) ~= "table" or not validID(description.runeforgePowerID) then return end
            local data, info = itemData(description.baseItem), power(description.runeforgePowerID)
            if not data or data.validBase ~= true or not info or info.state ~= _G.Enum.RuneforgePowerState.Available then return end
            local modifiers = description.modifiers
            if type(modifiers) ~= "table" or not configuredModifier(modifiers[1]) or not configuredModifier(modifiers[2])
                or modifiers[1] == modifiers[2] then return end
            for key in pairs(modifiers) do if key ~= 1 and key ~= 2 then return end end
            S.runeforgeRequest = { kind = "craft", baseGUID = _G.C_Item.GetItemGUID(description.baseItem),
                runeforgePowerID = description.runeforgePowerID, modifiers = { modifiers[1], modifiers[2] } }
        end)
        def("C_LegendaryCrafting.UpgradeRuneforgeLegendary", function(base, candidate)
            if not runeforgeMode(true) or not upgradeCost(base, candidate) then return end
            local baseItem, upgradeItem = itemAt(base), itemAt(candidate)
            if baseItem ~= upgradeItem then
                S.runeforgeRequest = { kind = "upgrade", baseGUID = _G.C_Item.GetItemGUID(base),
                    upgradeGUID = _G.C_Item.GetItemGUID(candidate) }
            end
        end)
    end
    if client == "forever" then
        -- ItemInteractionUIDocumentation and Blizzard_ItemInteractionUI:
        -- selection events carry the location being selected or toggled off.
        local interaction, pendingItem, selectedItem = {}, nil, nil
        local function chargeInfo()
            return interaction.charge or { newChargeAmount = 0, rechargeRate = 0, timeToNextCharge = 0 }
        end
        capi.areas.itemInteraction = function(v)
            if v == false then v = {} end
            if type(v) ~= "table" or (v.info ~= nil and type(v.info) ~= "table")
                or (v.spellID ~= nil and type(v.spellID) ~= "number") or (v.charge ~= nil and
                    (type(v.charge) ~= "table" or type(v.charge.newChargeAmount) ~= "number"
                    or type(v.charge.rechargeRate) ~= "number" or type(v.charge.timeToNextCharge) ~= "number")) then
                error("st.capi.set: itemInteraction must contain valid info, spellID and charge fields, or be false", 0)
            end
            local old = chargeInfo()
            interaction = copy(v)
            if not interaction.info then pendingItem, selectedItem = nil, nil end
            local charge = chargeInfo()
            if old.newChargeAmount ~= charge.newChargeAmount or old.rechargeRate ~= charge.rechargeRate
                or old.timeToNextCharge ~= charge.timeToNextCharge then
                return { { "ITEM_INTERACTION_CHARGE_INFO_UPDATED", n = 1 } }
            end
            return {}
        end
        def("C_ItemInteraction.GetItemInteractionInfo", function() return copy(interaction.info) end)
        def("C_ItemInteraction.GetChargeInfo", function() return copy(chargeInfo()) end)
        def("C_ItemInteraction.GetItemInteractionSpellId", function() return interaction.spellID or 0 end)
        -- OnShow initializes the frame before the stock code clears any pending item.
        def("C_ItemInteraction.InitializeFrame", function()
            if interaction.info and _G.C_PlayerInteractionManager.IsValidNPCInteraction(_G.Enum.PlayerInteractionType.ItemInteraction) then
                S.itemInteractionInitializeRequested = true
            end
        end)
        def("C_ItemInteraction.GetItemConversionCurrencyCost", function(loc)
            local item = itemAt(loc)
            return copy(item and item.conversion and item.conversion.currencyCost) or { currencyID = 0, amount = 0 }
        end)
        local function clearPendingItem()
            local previous = pendingItem
            pendingItem, selectedItem = nil, nil
            if previous then event("ITEM_INTERACTION_ITEM_SELECTION_UPDATED", previous) end
        end
        -- CompleteItemInteraction passes no arguments. Record only the attempt on the
        -- selected instance, without deciding whether the server would allow the conversion.
        def("C_ItemInteraction.PerformItemInteraction", function(...)
            if select("#", ...) ~= 0 or not pendingItem or itemAt(pendingItem) ~= selectedItem
                or not _G.C_PlayerInteractionManager.IsValidNPCInteraction(_G.Enum.PlayerInteractionType.ItemInteraction) then return end
            S.itemInteractionRequest = { itemGUID = _G.C_Item.GetItemGUID(pendingItem), spellID = interaction.spellID }
        end)
        def("C_ItemInteraction.ClearPendingItem", clearPendingItem)
        def("C_ItemInteraction.Reset", function()
            clearPendingItem()
            _G.C_ItemInteraction.CloseUI()
        end)
        def("C_ItemInteraction.SetPendingItem", function(loc)
            if not loc then clearPendingItem(); return true end
            local item, kind, a, b = itemAt(loc)
            if not interaction.info or not item or (item.conversion and item.conversion.valid == false) then return false end
            local location = kind == "bag" and _G.ItemLocation:CreateFromBagAndSlot(a, b)
                or _G.ItemLocation:CreateFromEquipmentSlot(a)
            if pendingItem and pendingItem:IsEqualTo(location) then clearPendingItem(); return true end
            pendingItem, selectedItem = location, item
            local update = kind == "bag" and _G.ItemLocation:CreateFromBagAndSlot(a, b)
                or _G.ItemLocation:CreateFromEquipmentSlot(a)
            event("ITEM_INTERACTION_ITEM_SELECTION_UPDATED", update)
            return true
        end)
    end
    if client == "forever" then
        -- ItemDocumentation and GameDialogDefs: the confirmation has no payload.
        -- Seed the server's pending item explicitly. The dialog owns its accept and cancel actions.
        local pending
        capi.areas.bindConversion = function(v)
            if v == false then pending = nil; return {} end
            if type(v) ~= "table" or type(v.bagID) ~= "number" or type(v.slotIndex) ~= "number" then
                error("st.capi.set: bindConversion must contain bagID and slotIndex, or be false", 0)
            end
            local location = { bagID = v.bagID, slotIndex = v.slotIndex }
            local item = itemAt(location)
            if not item then error("st.capi.set: bindConversion must reference an item", 0) end
            pending = { location = location, item = item }
            return { { "CONVERT_TO_BIND_TO_ACCOUNT_CONFIRM", n = 1 } }
        end
        def("ClearPendingBindConversionItem", function() pending = nil end)
        def("ConvertItemToBindToAccount", function()
            local selected = pending
            pending = nil
            if not selected or itemAt(selected.location) ~= selected.item then return end
            selected.item.bindType = _G.Enum.ItemBind.ToBnetAccount
            selected.item.bound = true
        end)
    end
    -- PlayerScriptDocumentation and GameDialogDefs.lua: check the item's armor subclass for the player.
    local preferredArmor = {
        MAGE = 1, PRIEST = 1, WARLOCK = 1,
        DRUID = 2, ROGUE = 2,
        HUNTER = 3, SHAMAN = 3,
        DEATHKNIGHT = 4, PALADIN = 4, WARRIOR = 4,
    }
    def("IsItemPreferredArmorType", function(loc)
        local item = itemAt(loc)
        if not item then return false end
        local _, playerClass = _G.UnitClass("player")
        local preferred = preferredArmor[playerClass]
        if not preferred then return false end
        local class, subclass = select(6, _G.C_Item.GetItemInfoInstant(item.id))
        return (item.classID or class) == 4 and (item.subClassID or item.subclassID or subclass) == preferred
    end)
    local function key(kind, a, b) return kind .. ":" .. tostring(a) .. ":" .. tostring(b) end
    -- AuctionHouseDocumentation and Blizzard_AuctionHouseUI. Item keys include suffix, level and pet species.
    -- A query publishes on advance. Query caches are separate from the market and the replication snapshot.
    if client == "forever" then
        local function api(k, fn) def("C_AuctionHouse." .. k, fn) end
        local function market() return S.auctions end
        local function list(k)
            local a = market()
            a[k] = a[k] or {}
            return a[k]
        end
        local make = d["C_AuctionHouse.MakeItemKey"]
        local function key(r)
            if r.itemKey then return r.itemKey end
            return make(r.itemID or r.id, r.itemLevel, r.itemSuffix, r.battlePetSpeciesID)
        end
        local function token(k) return table.concat({ k.itemID, k.itemLevel or 0, k.itemSuffix or 0, k.battlePetSpeciesID or 0 }, ":") end
        local function quantity(r) return r.quantity or r.count or 1 end
        local function unit(r) return r.unitPrice or r.buyoutAmount or r.buyoutPrice or r.bidAmount or r.minBid or 0 end
        local function record(r)
            local t = copy(r)
            t.itemKey, t.itemLink, t.quantity = copy(key(r)), r.itemLink or r.link, quantity(r)
            t.buyoutAmount = t.buyoutAmount or t.buyoutPrice
            return t
        end
        local function find(rows, id)
            for i, r in ipairs(rows) do if r.auctionID == id then return r, i end end
        end
        local function max(rows, field)
            local n = 0
            for _, r in ipairs(rows) do n = math.max(n, r[field] or 0) end
            return n
        end
        local function queued(fn)
            if not d["C_AuctionHouse.IsThrottledMessageSystemReady"]() then return end
            market().query = fn
        end
        local before = st.beforeAdvance
        st.beforeAdvance = function(...)
            local a = market()
            if a.query then
                local fn = a.query
                a.query = nil
                fn()
                fire("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
            end
            return before(...)
        end
        local function favorite(k)
            for i, v in ipairs(list("favorites")) do if token(v) == token(k) then return i end end
        end
        local function full() return #list("favorites") >= (market().maxFavorites or 100) end
        api("HasMaxFavorites", full)
        api("HasFavorites", function() return #list("favorites") > 0 end)
        api("FavoritesAreAvailable", function() return market().favoritesAvailable ~= false end)
        api("IsFavoriteItem", function(k) return favorite(k) ~= nil end)
        api("SetFavoriteItem", function(k, on)
            local i = favorite(k)
            if market().favoritesAvailable == false then return end
            if on and not i and not full() then table.insert(list("favorites"), copy(k))
            elseif not on and i then table.remove(list("favorites"), i)
            else return end
            fire("AUCTION_HOUSE_FAVORITES_UPDATED")
        end)
        local function metadata(k, field)
            for _, r in ipairs(list("rows")) do
                if token(key(r)) == token(k) then
                    if field == "itemLink" then return r.itemLink or r.link end
                    return r[field]
                end
            end
        end
        api("GetItemKeyInfo", function(k, restrictQualityToFilter)
            local info = metadata(k, restrictQualityToFilter and "filteredItemKeyInfo" or "itemKeyInfo")
            return type(info) == "table" and copy(info) or nil
        end)
        api("GetItemKeySampleLink", function(k) return metadata(k, "itemLink") end)
        api("GetItemKeyRequiredLevel", function(k) return metadata(k, "requiredLevel") end)
        api("GetExtraBrowseInfo", function(k) return metadata(k, "extraInfo") end)
        api("GetFilterGroups", function() return copy(list("filterGroups")) end)
        api("GetAuctionItemSubClasses", function(id) return copy(list("subClasses")[id] or {}) end)
        api("GetTimeLeftBandInfo", function(band)
            local b = list("timeBands")[band] or ({ [0] = {0,1800}, {1800,7200}, {7200,43200}, {43200,172800} })[band]
            if b then return b[1], b[2] end
        end)
        api("SupportsCopperValues", function() return market().supportsCopper == true end)
        api("ShouldAutoPopulatePrice", function() return market().autoPrice ~= false end)
        local function level(r, q)
            local n = r.requiredLevel or r.level or key(r).itemLevel or 0
            return (not q.minLevel or n >= q.minLevel) and (not q.maxLevel or q.maxLevel == 0 or n <= q.maxLevel)
        end
        local function matches(r, q)
            if not level(r, q) then return false end
            local text, name = (q.searchString or ""):lower(), (r.name or ""):lower()
            if text ~= "" and not name:find(text, 1, true) then return false end
            local quality, any
            for _, f in ipairs(q.filters or {}) do
                if f == 1 and r.isCollected or f == 2 and not r.usable or f == 3 and not r.currentExpansion
                    or f == 4 and not r.upgrade or f == 5 and text ~= name or f == 13 and not r.legendaryCrafted then return false end
                if f >= 6 and f <= 12 then quality, any = true, any or r.qualityID == f - 6 end
            end
            if quality and not any then return false end
            if not q.itemClassFilters or #q.itemClassFilters == 0 then return true end
            for _, f in ipairs(q.itemClassFilters) do
                if f.classID == r.classID and (not f.subClassID or f.subClassID == r.subClassID)
                    and (not f.inventoryType or f.inventoryType == r.inventoryType) then return true end
            end
            return false
        end
        local function order(rows, sorts, commodity)
            if not sorts or #sorts == 0 then return end
            local function value(r, n)
                if commodity then return n == 1 and quantity(r) or unit(r) end
                if n == 1 then return r.name or "" end
                if n == 2 then return r.level or key(r).itemLevel or 0 end
                if n == 3 then return r.bidAmount or r.minBid or 0 end
                if n == 4 then return r.buyoutAmount or 0 end
                if n == 5 then return r.timeLeftSeconds or 0 end
                return r.minPrice or unit(r)
            end
            table.sort(rows, function(a, b)
                for _, s in ipairs(sorts) do
                    local x, y = value(a, s.sortOrder), value(b, s.sortOrder)
                    if x ~= y then if s.reverseSort then return x > y end; return x < y end
                end
                return (a.auctionID or 0) < (b.auctionID or 0)
            end)
        end
        local function page(q)
            local added = {}
            local n = #q.rows
            for i = n + 1, math.min(#q.all, n + (market().pageSize or #q.all)) do
                q.rows[i] = q.all[i]
                added[#added + 1] = q.all[i]
            end
            q.full = #q.rows == #q.all
            return copy(added)
        end
        local function browse(query, keys)
            local q, wanted = copy(query), {}
            for _, k in ipairs(keys or {}) do wanted[token(k)] = true end
            queued(function()
                local results, byKey = { rows = {}, all = {} }, {}
                for _, r in ipairs(list("rows")) do
                    local k = key(r)
                    local id = token(k)
                    if (not keys or wanted[id]) and matches(r, q) then
                        if not byKey[id] then
                            byKey[id] = { itemKey = copy(k), totalQuantity = 0, minPrice = unit(r), name = r.name, appearanceLink = r.appearanceLink }
                            table.insert(results.all, byKey[id])
                        end
                        local v = byKey[id]
                        v.totalQuantity, v.minPrice = v.totalQuantity + quantity(r), math.min(v.minPrice, unit(r))
                        v.containsOwnerItem = v.containsOwnerItem or r.containsOwnerItem == true
                    end
                end
                order(results.all, q.sorts)
                page(results)
                market().browse = results
                fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
            end)
        end
        api("SendBrowseQuery", browse)
        api("SearchForFavorites", function(sorts) browse({ sorts = sorts }, list("favorites")) end)
        api("SearchForItemKeys", function(keys, sorts) browse({ sorts = sorts }, keys) end)
        api("GetBrowseResults", function() return copy(list("browse").rows or {}) end)
        api("HasFullBrowseResults", function() return list("browse").full == true end)
        api("RequestMoreBrowseResults", function()
            local q = list("browse")
            if q.all and not q.full then queued(function() fire("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", page(q)) end) end
        end)
        local function results(k)
            return list("search")[type(k) == "number" and k or token(k)]
        end
        local function search(k, sorts, separate, low, high)
            k, sorts = copy(k), copy(sorts)
            queued(function()
                local q = { all = {}, rows = {}, minLevel = low, maxLevel = high, sorts = sorts, separate = separate }
                local commodity = list("commodities")[k.itemID]
                for _, r in ipairs(list("rows")) do
                    if key(r).itemID == k.itemID and r.unitPrice then commodity = true end
                end
                for _, r in ipairs(list("rows")) do
                    if commodity and r.unitPrice and key(r).itemID == k.itemID or not commodity and token(key(r)) == token(k) and level(r, q) then
                        q.all[#q.all + 1] = record(r)
                    end
                end
                order(q.all, sorts, commodity)
                page(q)
                local id = commodity and k.itemID or token(k)
                list("search")[id] = q
                if commodity then fire("COMMODITY_SEARCH_RESULTS_UPDATED", id) else fire("ITEM_SEARCH_RESULTS_UPDATED", copy(k)) end
            end)
        end
        api("SendSearchQuery", search)
        api("SendSellSearchQuery", search)
        api("HasSearchResults", function(k) return results(k) ~= nil or results(k.itemID) ~= nil end)
        for _, kind in ipairs({ "Commodity", "Item" }) do
            local function rows(k) return (results(k) or {}).rows or {} end
            api("GetNum" .. kind .. "SearchResults", function(k) return #rows(k) end)
            api("Get" .. kind .. "SearchResultInfo", function(k, i) return copy(rows(k)[i]) end)
            api("HasFull" .. kind .. "SearchResults", function(k) return (results(k) or {}).full == true end)
            api("Get" .. kind .. "SearchResultsQuantity", function(k)
                local n = 0
                for _, r in ipairs(rows(k)) do n = n + quantity(r) end
                return n
            end)
            api("Refresh" .. kind .. "SearchResults", function(k, low, high)
                local q = results(k) or {}
                search(type(k) == "number" and make(k) or k, q.sorts, q.separate, low, high)
            end)
            api("RequestMore" .. kind .. "SearchResults", function(k)
                local q = results(k)
                if not q or q.full then return true end
                queued(function() page(q); fire(kind:upper() .. "_SEARCH_RESULTS_ADDED", copy(k)) end)
                return false
            end)
            if kind == "Commodity" then
                api("GetMaxCommoditySearchResultPrice", function(k) return max(rows(k), "unitPrice") end)
            else
                api("GetMaxItemSearchResultBid", function(k) return max(rows(k), "bidAmount") end)
                api("GetMaxItemSearchResultBuyout", function(k) return max(rows(k), "buyoutAmount") end)
            end
        end

        local function owned(id) return find(list("owned"), id) end
        local function byID(id) return owned(id) or find(list("rows"), id) or find(list("bids"), id) end
        api("GetAuctionInfoByID", function(id) local r = byID(id); if r then return record(r) end end)
        for _, k in ipairs({ "Bid", "OwnedAuction" }) do
            local field = k == "Bid" and "bids" or "owned"
            local function types()
                local out, seen = {}, {}
                for _, r in ipairs(list(field)) do
                    local id = token(key(r))
                    if not seen[id] then out[#out + 1], seen[id] = copy(key(r)), true end
                end
                return out
            end
            api("GetNum" .. k .. "Types", function() return #types() end)
            api("Get" .. k .. "Type", function(i) return types()[i] end)
            api("GetNum" .. k .. "s", function() return #list(field) end)
            api("Get" .. k .. "Info", function(i) local r = list(field)[i]; if r then return record(r) end end)
            api("Get" .. k .. "s", function()
                local out = {}
                for i, r in ipairs(list(field)) do out[i] = record(r) end
                return out
            end)
            api("HasFull" .. k .. "Results", function() return market()[field .. "Full"] ~= false end)
            api("Query" .. k .. "s", function(sorts, auctionIDs)
                queued(function()
                    local rows = list(field)
                    for _, id in ipairs(auctionIDs or {}) do
                        local r = find(list("rows"), id)
                        if r and r.isHighBidder and not find(rows, id) then rows[#rows + 1] = record(r) end
                    end
                    order(rows, sorts)
                    market()[field .. "Full"] = true
                    fire(k == "Bid" and "BIDS_UPDATED" or "OWNED_AUCTIONS_UPDATED")
                end)
            end)
            local prefix = k == "Bid" and "GetMaxBidItem" or "GetMaxOwnedAuction"
            api(prefix .. "Bid", function() return max(list(field), "bidAmount") end)
            api(prefix .. "Buyout", function() return max(list(field), "buyoutAmount") end)
        end
        api("RequestOwnedAuctionBidderInfo", function(id)
            local r = owned(id)
            if r then fire("OWNED_AUCTION_BIDDER_INFO_RECEIVED", id, r.bidder); return r.bidder end
        end)
        local valid = auctionQuantity
        local function pay(cost)
            if not cost or cost < 0 or cost % 1 ~= 0 or cost > C().money then return false end
            if cost > 0 then C().money = C().money - cost; fire("PLAYER_MONEY") end
            return true
        end
        local function remove(rows, id)
            local _, i = find(rows, id)
            if i then table.remove(rows, i) end
        end
        local function canCancel(id)
            local r = owned(id)
            return r ~= nil and r.status ~= 1 and r.canCancel ~= false and (r.cancelCost or 0) <= C().money
        end
        api("CanCancelAuction", canCancel)
        api("GetCancelCost", function(id) local r = owned(id); return r and r.cancelCost or 0 end)
        api("CancelAuction", function(id)
            if not canCancel(id) or not pay(owned(id).cancelCost or 0) then return end
            remove(list("owned"), id)
            remove(list("rows"), id)
            fire("AUCTION_CANCELED", id)
            fire("OWNED_AUCTIONS_UPDATED")
        end)
        api("PlaceBid", function(id, amount)
            local r = find(list("rows"), id)
            if not r or r.unitPrice or owned(id) or r.containsOwnerItem or r.containsAccountItem or not valid(amount) then return end
            local buy = r.buyoutAmount or r.buyoutPrice or 0
            local prior = find(list("bids"), id)
            if buy > 0 and amount > buy then return end
            if amount ~= buy and (amount < (r.minBid or 1) or amount < (r.bidAmount or 0) + (r.minIncrement or 1)) then return end
            if not pay(amount - (prior and prior.bidAmount or 0)) then return end
            remove(list("bids"), id)
            if amount == buy then
                remove(list("rows"), id)
                fire("AUCTION_HOUSE_PURCHASE_COMPLETED", id)
                fire("ITEM_PURCHASED", key(r).itemID)
            else
                r.bidAmount, r.isHighBidder = amount, true
                table.insert(list("bids"), record(r))
                fire("BID_ADDED", id)
            end
            fire("BIDS_UPDATED")
        end)
        -- Quotes use the cheapest available units. Reprice before committing, including after a competing purchase.
        local function quote(id, n)
            if not valid(n) then return end
            local rows, cost, take = {}, 0, {}
            for _, r in ipairs(list("rows")) do
                if key(r).itemID == id and valid(r.unitPrice) and not r.containsOwnerItem and not r.containsAccountItem
                    and not (r.auctionID and owned(r.auctionID)) then rows[#rows + 1] = r end
            end
            table.sort(rows, function(a, b) return a.unitPrice < b.unitPrice end)
            for _, r in ipairs(rows) do
                local num = math.min(n, quantity(r))
                take[r], cost, n = num, cost + r.unitPrice * num, n - num
                if n == 0 then return cost, take end
            end
        end
        api("StartCommoditiesPurchase", function(id, n)
            market().quote = nil
            local total = quote(id, n)
            if not total then fire("COMMODITY_PRICE_UNAVAILABLE"); return end
            market().quote = { id = id, n = n, total = total, expires = now() + (market().quoteDuration or 30) }
            fire("COMMODITY_PRICE_UPDATED", math.ceil(total / n), total)
        end)
        api("GetQuoteDurationRemaining", function() return math.max(0, (market().quote or {}).expires and market().quote.expires - now() or 0) end)
        api("CancelCommoditiesPurchase", function() market().quote = nil end)
        api("ConfirmCommoditiesPurchase", function(id, n)
            local q = market().quote
            market().quote = nil
            local total, take = quote(id, n)
            if not q or q.id ~= id or q.n ~= n or now() >= q.expires or total ~= q.total or not pay(total) then
                fire("COMMODITY_PURCHASE_FAILED")
                return
            end
            local rows = list("rows")
            for i = #rows, 1, -1 do
                local r = rows[i]
                if take[r] then
                    r.quantity = quantity(r) - take[r]
                    if r.quantity == 0 then table.remove(rows, i) end
                end
            end
            list("commodities")[id] = true
            fire("COMMODITY_PURCHASE_SUCCEEDED")
            fire("COMMODITY_PURCHASED", id, n)
        end)

        -- Deposits are fixture prices per unit and duration. Never spend against a missing price.
        local deposit = auctionDeposit
        api("CalculateCommodityDeposit", deposit)
        api("CalculateItemDeposit", function(loc, duration, n)
            local r = itemAt(loc)
            if r then return deposit(r.id, duration, n) end
        end)
        local function commodity(r) return r.isCommodity == true or list("commodities")[r.id] == true end
        api("GetItemKeyFromItem", function(loc) local r = itemAt(loc); if r then return copy(key(r)) end end)
        api("GetItemCommodityStatus", function(loc)
            local r = itemAt(loc)
            if not r then return 0 end
            return commodity(r) and 2 or 1
        end)
        local function available(loc)
            local r, kind, bag = itemAt(loc)
            if not r or kind ~= "bag" or bag < 0 or bag > 5 or r.locked or r.bound or r.isBound or r.canAuction == false then return 0 end
            return r.count
        end
        api("GetAvailablePostCount", available)
        api("IsSellItemValid", function(loc) return available(loc) > 0 end)
        local function post(confirm, bulk, loc, duration, n, bid, buy)
            local a, r, kind, bag, slot = market(), itemAt(loc)
            local p = a.sale
            a.sale = nil
            if confirm and (not p or p.r ~= r or p.bag ~= bag or p.slot ~= slot or p.bulk ~= bulk or p.duration ~= duration
                or p.n ~= n or p.bid ~= bid or p.buy ~= buy) then return false end
            if not valid(n) or n > available(loc) or commodity(r) ~= bulk or not valid(duration) or duration > 3
                or bulk and not valid(buy) or not valid(buy or bid) or bid and (not valid(bid) or buy and bid > buy) then
                fire("AUCTION_HOUSE_POST_ERROR")
                return false
            end
            local cost = deposit(r.id, duration, n)
            if not cost or cost > C().money then fire("AUCTION_HOUSE_POST_ERROR"); return false end
            if a.confirmPost and not confirm then
                a.sale = { r = r, bag = bag, slot = slot, bulk = bulk, duration = duration, n = n, bid = bid, buy = buy, cost = cost }
                fire("AUCTION_HOUSE_POST_WARNING")
                return true
            end
            if confirm and p.cost ~= cost or not pay(cost) then return false end
            repeat a.lastID = (a.lastID or 0) + 1 until not byID(a.lastID)
            local sale = { auctionID = a.lastID, itemKey = copy(key(r)), itemID = r.id, itemLink = r.link, name = r.name,
                quantity = n, status = 0, minBid = bid, buyoutAmount = bulk and buy * n or buy,
                unitPrice = bulk and buy or nil, containsOwnerItem = true }
            table.insert(list("owned"), sale)
            table.insert(list("rows"), copy(sale))
            r.count = r.count - n
            if r.count == 0 then C().bags[bag].slots[slot] = nil end
            fire("BAG_UPDATE", bag)
            fire("AUCTION_HOUSE_AUCTION_CREATED", sale.auctionID)
            fire("OWNED_AUCTIONS_UPDATED")
            return false
        end
        api("PostItem", function(...) return post(false, false, ...) end)
        api("ConfirmPostItem", function(...) post(true, false, ...) end)
        api("PostCommodity", function(loc, d, n, price) return post(false, true, loc, d, n, nil, price) end)
        api("ConfirmPostCommodity", function(loc, d, n, price) post(true, true, loc, d, n, nil, price) end)
        api("CancelSell", function() market().sale = nil end)
        api("CloseAuctionHouse", function()
            local a = market()
            a.open = false
            a.sale, a.quote, a.query, a.pending, a.browse, a.search = nil, nil, nil, nil, nil, nil
            fire("AUCTION_HOUSE_CLOSED")
        end)
    end

    -- BankDocumentation and BankFrame.lua. BankType 0 is character, 1 guild, 2 account.
    -- Tab IDs address the same bags as C_Container. The Era buttons use fixture inventory IDs.
    do
        S.bank = {}
        capi.areas.bank = function(v)
            local open = S.bank.open == true
            S.bank = v == false and {} or copy(v)
            if open == (S.bank.open == true) then return {} end
            return { { open and "BANKFRAME_CLOSED" or "BANKFRAME_OPENED", n = 1 } }
        end
        def("GetNumBankSlots", function()
            local n = S.bank.purchasedSlots or 0
            return n, n >= (S.bank.maxSlots or rawget(_G, "NUM_BANKBAGSLOTS") or 6)
        end)
        def("BankButtonIDToInvSlotID", function(id, bag)
            local slots = bag and S.bank.bagSlots or not bag and S.bank.buttonSlots
            return slots and slots[id] or nil
        end)
        local function tabs(kind) return S.bank[kind] and S.bank[kind].tabs or {} end
        local function view(kind) return S.bank.open == true and S.bank[kind] ~= nil and S.bank[kind].canView ~= false end
        local function usable(kind)
            return view(kind) and S.bank[kind].canUse ~= false and (S.bank[kind].lockedReason or 0) == 0
        end
        def("C_Bank.CanViewBank", view)
        def("C_Bank.CanUseBank", usable)
        local function closeBank()
            if S.bank.open then S.bank.open = false; fire("BANKFRAME_CLOSED") end
        end
        def("C_Bank.CloseBankFrame", closeBank)
        if client == "era" then
            local function slotCost(purchased)
                if type(purchased) ~= "number" or purchased < 0 or purchased % 1 ~= 0 then return end
                local cost = type(S.bank.slotCosts) == "table" and S.bank.slotCosts[purchased + 1]
                if type(cost) == "number" and cost >= 0 and cost % 1 == 0 then return cost end
            end
            def("CloseBankFrame", closeBank)
            def("GetBankSlotCost", function(purchased)
                local cost = slotCost(purchased)
                if cost then return cost end
                if st.onDefault then st.onDefault("GetBankSlotCost", purchased) end
                return 0 -- BankFrame compares the display value to GetMoney().
            end)
            -- FrameXML subtracts this offset to get a 1-based bag button index.
            def("GetFirstBagBankSlotIndex", function() return 28 end)
            def("PurchaseSlot", function()
                if S.bank.open ~= true then return end
                local purchased, full = d.GetNumBankSlots()
                local cost, c = slotCost(purchased), C()
                if full or not cost or not c or (c.money or 0) < cost then return end
                S.bank.purchasedSlots = purchased + 1
                if cost > 0 then
                    c.money = c.money - cost
                    fire("PLAYER_MONEY")
                end
                fire("PLAYERBANKBAGSLOTS_CHANGED")
            end)
        end
        def("C_Bank.FetchDepositedMoney", function(kind) return S.bank[kind] and S.bank[kind].money or 0 end)
        def("C_Bank.FetchNumPurchasedBankTabs", function(kind) return #tabs(kind) end)
        def("C_Bank.FetchPurchasedBankTabIDs", function(kind)
            local ids = {}
            for i, tab in ipairs(tabs(kind)) do ids[i] = tab.ID end
            return ids
        end)
        def("C_Bank.FetchPurchasedBankTabData", function(kind)
            local data = copy(tabs(kind))
            for _, tab in ipairs(data) do tab.bankType = kind end
            return data
        end)
        def("C_Bank.CanPurchaseBankTab", function(kind)
            local b = S.bank[kind]
            return usable(kind) and b.canPurchase == true and (not b.maxTabs or #tabs(kind) < b.maxTabs)
        end)
        local function api(name, fn) def("C_Bank." .. name, fn) end
        api("FetchViewableBankTypes", function()
            local out = {}
            for k = 0, 2 do if view(k) then out[#out + 1] = k end end
            return out
        end)
        api("AreAnyBankTypesViewable", function() return view(0) or view(1) or view(2) end)
        api("ShouldUsePlayerBagsInBank", function() return S.bank.usePlayerBags == true end)
        api("BankBagTypeAndIDToInvSlot", function(k, slot) return ((S.bank[k] or {}).bagSlots or {})[slot] end)
        api("FetchBankLockedReason", function(k) return (S.bank[k] or {}).lockedReason end)
        api("FetchMaxNumBankTabs", function(k) return (S.bank[k] or {}).maxTabs or #tabs(k) end)
        api("HasMaxBankTabs", function(k)
            local max = (S.bank[k] or {}).maxTabs
            return max ~= nil and #tabs(k) >= max
        end)
        local function supports(k, key, fallback)
            local b = S.bank[k]
            if b and b[key] ~= nil then return b[key] end
            return fallback
        end
        local function auto(k) return supports(k, "autoDeposit", k == 0 or k == 2) end
        local function transfer(k) return supports(k, "moneyTransfer", k == 2) end
        api("DoesBankTypeSupportAutoDeposit", auto)
        api("DoesBankTypeSupportMoneyTransfer", transfer)
        local function can(k, deposit)
            local b = S.bank[k]
            if not usable(k) or not transfer(k) then return false end
            if deposit then return b.canDeposit ~= false and (C().money or 0) > 0 and (b.money or 0) < (b.maxMoney or math.huge) end
            return b.canWithdraw ~= false and (b.money or 0) > 0
        end
        for name, deposit in pairs({ DepositMoney = true, WithdrawMoney = false }) do
            api("Can" .. name, function(k) return can(k, deposit) end)
            api(name, function(k, amount)
                if not can(k, deposit) or type(amount) ~= "number" or amount <= 0 or amount % 1 ~= 0 then return end
                local b, c, delta = S.bank[k], C(), deposit and amount or -amount
                local balance, cash = (b.money or 0) + delta, (c.money or 0) - delta
                if cash < 0 or balance < 0 or balance > (b.maxMoney or math.huge) then return end
                b.money, c.money = balance, cash
                fire("PLAYER_MONEY")
                fire("ACCOUNT_MONEY")
            end)
        end
        local function offer(k)
            if not d["C_Bank.CanPurchaseBankTab"](k) then return end
            local o = (S.bank[k].offers or {})[#tabs(k) + 1]
            if o and o.tabCost and o.tabCost >= 0 then return o end
        end
        api("FetchNextPurchasableBankTabData", function(k)
            local o = offer(k)
            if not o then return end
            local r = copy(o)
            r.tab, r.size, r.canAfford = nil, nil, (C().money or 0) >= o.tabCost
            return r
        end)
        api("PurchaseBankTab", function(k)
            local b, c, o = S.bank[k], C(), offer(k)
            if not o or (c.money or 0) < o.tabCost or not o.tab or not o.tab.ID then return end
            local id = o.tab.ID
            for _, tab in ipairs(tabs(k)) do if tab.ID == id then return end end
            b.tabs = b.tabs or {}
            b.tabs[#b.tabs + 1] = copy(o.tab)
            if not c.bags[id] then c.bags[id] = { size = o.size or 0, slots = {} } end
            if o.tabCost > 0 then c.money = c.money - o.tabCost; fire("PLAYER_MONEY") end
            fire("BANK_TABS_CHANGED", k)
        end)
        api("UpdateBankTabSettings", function(k, id, name, icon, flags)
            if not usable(k) then return end
            for _, tab in ipairs(tabs(k)) do
                if tab.ID == id then
                    tab.name, tab.icon, tab.depositFlags = name, tonumber(icon) or icon, flags
                    fire("BANK_TAB_SETTINGS_UPDATED", k)
                    return
                end
            end
        end)
        local function allowed(kind, it)
            if not it or (kind ~= 0 and kind ~= 1 and kind ~= 2) then return false end
            if it.bankAllowed and it.bankAllowed[kind] ~= nil then return it.bankAllowed[kind] end
            return kind == 0 or not it.bound
        end
        def("C_Bank.IsItemAllowedInBankType", function(kind, location) return allowed(kind, itemAt(location)) end)
        def("C_Bank.AutoDepositItemsIntoBank", function(kind)
            local c = C()
            if not usable(kind) or not auto(kind) or not c or c.cursor then return end
            local changes = {}
            -- Only fixture-designated stacks, in backpack order, into empty purchased slots.
            local function deposit(item)
                for _, tab in ipairs(tabs(kind)) do
                    local bag = c.bags[tab.ID]
                    if bag and tab.ID > 5 then
                        for i = 1, bag.size do
                            if not bag.slots[i] then bag.slots[i] = item; changes[tab.ID] = true; return true end
                        end
                    end
                end
            end
            for id = 0, 5 do
                local bag = c.bags[id]
                for i = 1, bag and bag.size or 0 do
                    local it = bag.slots[i]
                    if it and it.autoDeposit and not it.locked and allowed(kind, it) and deposit(it) then
                        bag.slots[i], changes[id] = nil, true
                    end
                end
            end
            for id = 0, 5 do if changes[id] then fire("BAG_UPDATE", id) end end
            for _, tab in ipairs(tabs(kind)) do if changes[tab.ID] then fire("BAG_UPDATE", tab.ID) end end
            if next(changes) then fire("BAG_UPDATE_DELAYED") end
        end)
        -- ContainerDocumentation and BankFrame: only purchased tabs participate.
        -- The server comparator is unknown. Compact ordinary bags by item ID, keeping
        -- equal IDs in source order. Permute whole records without merging stacks.
        local function sortBags(ids)
            local c, destinations, items, seen = C(), {}, {}, {}
            local held = c.cursor and c.cursor.from
            local disabled = _G.Enum.BagSlotFlags.DisableAutoSort
            for _, id in ipairs(ids) do
                local bag = c.bags[id]
                if bag and not seen[id] and (bag.bagType or 0) == 0 and not (id == 0 and S.backpackAutosortDisabled)
                    and not _G.C_Container.GetBagSlotFlag(id, disabled) then
                    seen[id] = true
                    for slot = 1, bag.size do
                        local item = bag.slots[slot]
                        if not (item and item.locked) and not (held and held.bag == id and held.slot == slot) then
                            destinations[#destinations + 1] = { id = id, slot = slot }
                            if item then items[#items + 1] = { item = item, index = #items + 1 } end
                        end
                    end
                end
            end
            table.sort(items, function(a, b)
                if a.item.id == b.item.id then
                    if S.sortBagsRightToLeft then return a.index > b.index end
                    return a.index < b.index
                end
                return a.item.id < b.item.id
            end)
            local changed = {}
            for i, dest in ipairs(destinations) do
                local row = items[S.sortBagsRightToLeft and #destinations + 1 - i or i]
                local slots, value = c.bags[dest.id].slots, row and row.item
                if slots[dest.slot] ~= value then
                    slots[dest.slot] = value
                    if not changed[dest.id] then changed[dest.id] = true; fire("BAG_UPDATE", dest.id) end
                end
            end
            if next(changed) then fire("BAG_UPDATE_DELAYED") end
        end
        local function sortBank(kind)
            if (kind ~= 0 and kind ~= 2) or not usable(kind) or S.bankAutosortDisabled then return end
            local first = kind == 0 and 6 or 15 -- BagIndex.CharacterBankTab_1 and AccountBankTab_1
            local ids = {}
            for _, tab in ipairs(tabs(kind)) do
                local id = tab.ID
                if type(id) == "number" and id >= first and id < first + 9 then ids[#ids + 1] = id end
            end
            sortBags(ids)
        end
        def("C_Container.SortBags", function() sortBags({ 0, 1, 2, 3, 4 }) end)
        def("C_Container.SortBank", sortBank)
        def("C_Container.SortBankBags", function() sortBank(0) end)
        def("C_Container.SortAccountBankBags", function() sortBank(2) end)
    end
    local function itemId(x)
        if type(x) == "number" then return x end
        if type(x) == "string" then return tonumber(x:match("item:(%-?%d+)") or x:match("^%s*(%d+)%s*$")) end
    end
    def("C_Item.DoesItemExist", function(loc) return (itemAt(loc)) ~= nil end)
    -- Blizzard_ObjectAPI Item.lua: a location names the item currently in this slot. Metadata requires item data.
    def("C_Item.GetItemID", function(loc) local it = itemAt(loc); return it and it.id end)
    def("C_Item.GetStackCount", function(loc) local it = itemAt(loc); return it and it.count end)
    local function cachedItem(loc)
        local it = itemAt(loc)
        if it and _G.C_Item.IsItemDataCachedByID(it.id) then return it end
    end
    def("C_Item.IsItemDataCached", function(loc) return cachedItem(loc) ~= nil end)
    def("C_Item.GetItemName", function(loc) local it = cachedItem(loc); return it and it.name end)
    def("C_Item.GetItemQuality", function(loc) local it = cachedItem(loc); return it and it.quality end)
    def("C_Item.GetItemMaxStackSize", function(loc) local it = cachedItem(loc); return it and it.maxStack end)
    -- TransmogOutfitInfoDocumentation, Blizzard_Transmog and Blizzard_TransmogShared.
    -- The viewed outfit has a draft. Display, saved slots and saved situations are independent.
    do
        local function api(name, fn) def("C_TransmogOutfitInfo." .. name, fn) end
        local function t() return S.transmog end
        local function rows() return t().outfits or {} end
        local function active() return t().activeOutfitID or t().equippedOutfitID or 0 end
        local function view() return t().viewedOutfitID or active() end
        local function current() return rows()[view()] or {} end
        local function infos()
            local result = {}
            for id, r in pairs(rows()) do
                result[#result + 1] = { outfitID = id, name = r.name, icon = r.icon, isDisabled = r.isDisabled == true,
                    playerFacingOutfitIndex = r.playerFacingOutfitIndex, isEventOutfit = r.isEventOutfit == true,
                    situationCategories = copy(r.situationCategories or {}) }
            end
            table.sort(result, function(a, b)
                if a.playerFacingOutfitIndex == b.playerFacingOutfitIndex then return a.outfitID < b.outfitID end
                return (a.playerFacingOutfitIndex or math.huge) < (b.playerFacingOutfitIndex or math.huge)
            end)
            local index = 0
            for _, r in ipairs(result) do
                index = r.playerFacingOutfitIndex or index + 1
                r.playerFacingOutfitIndex = index
            end
            return result
        end
        local function find(key, value)
            for _, r in ipairs(infos()) do
                if r[key] == value or key == "name" and (r.name or ""):lower() == value:lower() then return r end
            end
        end
        api("GetOutfitsInfo", infos)
        api("GetOutfitInfo", function(id) return find("outfitID", id) end)
        api("GetOutfitInfoByName", function(name) return find("name", name) end)
        api("GetOutfitInfoByPlayerFacingIndex", function(i) return find("playerFacingOutfitIndex", i) end)
        api("GetCurrentlyViewedOutfitID", view)
        api("GetActiveOutfitID", active)
        api("IsEquippedGearOutfitDisplayed", function() return active() == (t().equippedOutfitID or 0) end)
        api("InTransmogEvent", function() return t().inEvent == true end)
        api("TransmogEventActive", function() return t().eventActive == true end)
        api("IsTransmogEnabled", function() return t().enabled ~= false end)
        api("GetNextOutfitCost", function() return t().nextOutfitCost or 0 end)
        api("IsUsableDiscountAvailable", function() return t().discountAvailable == true end)
        local function count(source)
            local n = 0
            for _, r in pairs(rows()) do if not source or r.source == source then n = n + 1 end end
            return n
        end
        api("GetNumberOfOutfitsUnlockedForSource", count)
        -- CTProbe 71313/71346: usable capacity differs from the number of saved outfits.
        -- Blizzard_Transmog also checks the PlayerPurchased source separately before purchase.
        local function capacity() return t().maxOutfits or (client == "era" and 0 or 50) end
        local function sourceLimit(source)
            local limit = (t().outfitLimits or {})[source]
            if limit then return limit end
            -- Without a per-source fixture, assume any free slot can be purchased.
            if source == 2 then return count(source) + math.max(0, capacity() - count()) end
            return count(source)
        end
        api("GetMaxNumberOfTotalOutfitsForSource", sourceLimit)
        api("GetMaxNumberOfUsableOutfits", capacity)
        local function valid(name)
            return type(name) == "string" and name:find("%S") ~= nil and not name:find("%c") and not (t().invalidNames or {})[name]
        end
        api("IsValidTransmogOutfitName", valid)
        api("AddNewOutfit", function(name, icon)
            local s, id = t(), 1
            if not valid(name) or count() >= capacity() or count(2) >= sourceLimit(2) then return end
            s.outfits = s.outfits or {}
            for key in pairs(s.outfits) do id = math.max(id, key + 1) end
            s.outfits[id] = { name = name, icon = icon, source = 2 }
            fire("TRANSMOG_OUTFITS_CHANGED", id)
        end)
        api("CommitOutfitInfo", function(id, name, icon)
            local r = rows()[id]
            if r and not r.isDisabled and valid(name) then r.name, r.icon = name, icon; fire("TRANSMOG_OUTFITS_CHANGED") end
        end)
        api("PickupOutfit", function(id) if rows()[id] then C().cursor = { type = "transmogoutfit", id = id } end end)
        local function display(id, trigger, toggle, remove)
            local s, r = t(), rows()[id]
            if id ~= s.equippedOutfitID and not r or r and r.isDisabled then return end
            if remove and active() == id then id = s.equippedOutfitID end
            s.activeOutfitID = id or 0
            if toggle then
                s.lockedOutfits = s.lockedOutfits or {}
                s.lockedOutfits[active()] = not s.lockedOutfits[active()]
            end
            fire("TRANSMOG_DISPLAYED_OUTFIT_CHANGED")
        end
        api("ChangeDisplayedOutfit", display)
        api("ClearDisplayedOutfit", function(trigger, toggle) display(t().equippedOutfitID, trigger, toggle) end)
        api("ChangeToOutfit", function(i, remove)
            local r = find("playerFacingOutfitIndex", i)
            if r then display(r.outfitID, nil, false, remove) end
        end)
        local function draft()
            local s = t()
            s.outfitDraft = s.outfitDraft or { slots = {}, situations = {}, secondary = {}, options = {} }
            return s.outfitDraft
        end
        api("ChangeViewedOutfit", function(id)
            if rows()[id] and id ~= view() then
                local s = t()
                s.viewedOutfitID, s.outfitDraft = id, nil
                fire("VIEWED_TRANSMOG_OUTFIT_CHANGED")
            end
        end)
        api("GetOutfitSituationsEnabled", function() return t().situationsEnabled ~= false end)
        api("SetOutfitSituationsEnabled", function(on) t().situationsEnabled = on end)
        api("GetUISituationCategoriesAndOptions", function() return copy(t().situationCategories or {}) end)
        local function situation(opt)
            return table.concat({ opt.situationID or 0, opt.specID or 0, opt.loadoutID or 0, opt.equipmentSetID or 0 }, ":")
        end
        api("GetOutfitSituation", function(opt)
            local key, x = situation(opt), draft()
            if x.situations[key] ~= nil then return x.situations[key] end
            return (current().situations or {})[key] == true
        end)
        api("UpdatePendingSituation", function(opt, value)
            local key, x = situation(opt), draft()
            if ((current().situations or {})[key] == true) == value then x.situations[key] = nil else x.situations[key] = value end
            fire("VIEWED_TRANSMOG_OUTFIT_SITUATIONS_CHANGED")
        end)
        api("HasPendingOutfitSituations", function() return next(draft().situations) ~= nil end)
        api("ClearAllPendingSituations", function() draft().situations = {}; fire("VIEWED_TRANSMOG_OUTFIT_SITUATIONS_CHANGED") end)
        api("ResetOutfitSituations", function()
            local x = draft()
            x.situations = {}
            for k, v in pairs(current().situations or {}) do if v then x.situations[k] = false end end
            fire("VIEWED_TRANSMOG_OUTFIT_SITUATIONS_CHANGED")
        end)
        local function commitSituations()
            local r, x = rows()[view()], draft()
            if not r or r.isDisabled or not next(x.situations) then return end
            r.situations = r.situations or {}
            for k, v in pairs(x.situations) do r.situations[k] = v end
            x.situations = {}
            fire("VIEWED_TRANSMOG_OUTFIT_SITUATIONS_CHANGED")
        end
        api("CommitPendingSituations", commitSituations)

        -- Outfit inventory slot arguments are zero based (TransmogShared passes slotID - 1).
        local inventory = { [1] = 0, [3] = 1, [15] = 3, [5] = 4, [19] = 5, [4] = 6, [9] = 7, [10] = 8,
            [6] = 9, [7] = 10, [8] = 11, [16] = 12, [17] = 13, [18] = 14 }
        -- Set and custom-set arrays use inventory indices. Both outfit shoulders map to one inventory slot.
        local byOutfitSlot = { [2] = 3 }
        for slot, outfitSlot in pairs(inventory) do byOutfitSlot[outfitSlot] = slot end
        local function meta(slot) return (t().outfitSlots or {})[slot] or {} end
        local function weapon(slot) return slot >= 12 and slot <= 14 end
        api("GetTransmogOutfitSlotFromInventorySlot", function(i) return inventory[i + 1] or -1 end)
        api("GetTransmogOutfitSlotForInventoryType", function(i)
            return inventory[d["C_Transmog.GetSlotForInventoryType"](i)] or -1
        end)
        api("IsSlotWeaponSlot", weapon)
        api("CanPlayerTransmogSlot", function(slot) return slot >= 0 and slot <= 14 and meta(slot).canTransmogrify ~= false end)
        api("SlotHasSecondary", function(slot) return slot == 1 or meta(slot).secondarySlot ~= nil end)
        local function location(slot, kind)
            local m = meta(slot)
            local name = m.slotName
            local paper = _G.C_PaperDollInfo
            if not name and byOutfitSlot[slot] and paper and paper.GetInventorySlotInfoForInvSlot then
                local _, _, _, invName = paper.GetInventorySlotInfoForInvSlot(byOutfitSlot[slot])
                if invName then name = invName:upper() end
            end
            return { slot = slot, type = kind, slotName = name, collectionType = m.collectionType, isSecondary = slot == 2 or m.isSecondary == true }
        end
        api("GetLinkedSlotInfo", function(slot)
            local primary = meta(slot).primarySlot or (slot == 2 and 1 or slot)
            local secondary = meta(primary).secondarySlot or (primary == 1 and 2)
            return { primarySlotInfo = location(primary, 0), secondarySlotInfo = secondary and location(secondary, 0) or nil }
        end)
        api("GetAllSlotLocationInfo", function()
            local a, b = {}, {}
            for id = 0, 14 do
                a[#a + 1] = location(id, 0)
                if weapon(id) and meta(id).canHaveIllusions ~= false then b[#b + 1] = location(id, 1) end
            end
            return a, b
        end)
        api("GetSlotGroupInfo", function() return copy(t().slotGroups or {}) end)
        api("GetUnassignedAtlasForSlot", function(slot) return meta(slot).atlas end)
        api("GetUnassignedDisplayAtlasForSlot", function(slot) return meta(slot).displayAtlas end)
        api("GetEquippedSlotOptionFromTransmogSlot", function(slot) return meta(slot).equippedOption or 0 end)
        api("GetIllusionDefaultIMAIDForCollectionType", function(k) return (t().defaultIllusions or {})[k] end)
        api("GetCollectionInfoForSlotAndOption", function(slot, option, kind)
            return copy(((meta(slot).collections or {})[option] or {})[kind])
        end)
        local function source(id) return (t().sources or {})[id] or {} end
        api("GetItemModifiedAppearanceEffectiveCategory", function(id) return source(id).categoryID end)
        api("GetAllTransmogOutfitOptionSheatheCategoryInfo", function(id) return copy(source(id).sheatheCategories or {}) end)
        local function ids(id, slot) return (((t().sets or {})[id] or {}).slots or {})[byOutfitSlot[slot]] or {} end
        api("GetSourceIDsForSlot", function(id, slot) return copy(ids(id, slot)) end)
        api("GetSetSourcesForSlot", function(id, slot)
            local result = {}
            for _, n in ipairs(ids(id, slot)) do
                local r = copy(source(n))
                r.sourceID = n
                result[#result + 1] = r
            end
            return result
        end)
        for _, prefix in ipairs({ "WeaponOption", "Option" }) do
            api("Get" .. prefix .. "sForSlot", function(slot)
                local m = meta(slot)
                return copy(m.options or {}), copy(m.artifactOptions or {})
            end)
            api("SetViewed" .. prefix .. "ForSlot", function(slot, opt)
                draft().options[slot] = opt
                fire(prefix == "Option" and "VIEWED_TRANSMOG_OUTFIT_SLOT_OPTION_CHANGED" or "VIEWED_TRANSMOG_OUTFIT_SLOT_WEAPON_OPTION_CHANGED", slot, opt)
            end)
        end
        local function key(slot, kind, opt)
            return table.concat({ slot, kind, opt or draft().options[slot] or 0 }, ":")
        end
        api("SetSecondarySlotState", function(slot, opt, on)
            if on == nil then on, opt = opt, nil end
            local k = key(slot, 0, opt)
            local d = draft().secondary
            if ((current().secondary or {})[k] == true) == on then d[k] = nil else d[k] = on end
            fire("VIEWED_TRANSMOG_OUTFIT_SECONDARY_SLOTS_CHANGED")
        end)
        api("GetSecondarySlotState", function(slot, opt)
            local k = key(slot, 0, opt)
            if draft().secondary[k] ~= nil then return draft().secondary[k] end
            return (current().secondary or {})[k] == true
        end)
        local function saved(k) return (current().slots or {})[k] or { transmogID = 0, displayType = 0 } end
        local function pending(slot, kind, opt, id, display, sheathe)
            local k = key(slot, kind, opt)
            local old = saved(k)
            if old.transmogID == id and old.displayType == display and old.sheatheCategory == sheathe then
                draft().slots[k] = nil
            else
                draft().slots[k] = { transmogID = id, displayType = display, sheatheCategory = sheathe, slot = slot, type = kind, option = opt }
            end
        end
        local function refresh() fire("VIEWED_TRANSMOG_OUTFIT_SLOT_REFRESH") end
        api("SetPendingTransmog", function(...) pending(...); refresh() end)
        api("SetPendingTransmogSheatheCategory", function(slot, opt, category)
            local k = key(slot, 0, opt)
            local r = draft().slots[k] or saved(k)
            pending(slot, 0, opt, r.transmogID, r.displayType, category)
            refresh()
        end)
        api("GetViewedOutfitSlotInfo", function(slot, kind, opt)
            local k = key(slot, kind, opt)
            local p = draft().slots[k]
            local r = copy(p or saved(k))
            r.hasPending, r.isTransmogrified = p ~= nil, r.displayType == 1 or r.displayType == 3
            r.isPendingCollected = p ~= nil and source(r.transmogID).isCollected == true
            r.canTransmogrify, r.texture = meta(slot).canTransmogrify ~= false, source(r.transmogID).texture
            return r
        end)
        api("HasPendingOutfitTransmogs", function() return next(draft().slots) ~= nil or next(draft().secondary) ~= nil end)
        api("RevertPendingTransmog", function(slot, kind, opt) draft().slots[key(slot, kind, opt)] = nil; refresh() end)
        api("ClearAllPendingTransmogs", function() local x = draft(); x.slots, x.secondary = {}, {}; refresh() end)
        local function replace(slots)
            local x = draft()
            x.slots = {}
            for k, r in pairs(current().slots or {}) do
                if r.displayType ~= 0 then x.slots[k] = { slot = r.slot, type = r.type, option = r.option, transmogID = 0, displayType = 0 } end
            end
            for _, r in pairs(slots) do pending(r.slot, r.type, r.option, r.transmogID, r.displayType, r.sheatheCategory) end
        end
        api("ClearOutfit", function() replace({}); refresh() end)
        api("SetOutfitToOutfit", function(id) if rows()[id] then replace(rows()[id].slots or {}); refresh() end end)
        api("SetOutfitToSet", function(id)
            local set = (t().sets or {})[id]
            if not set then return end
            replace({})
            for slot, options in pairs(set.slots or {}) do
                if inventory[slot] and options[1] then pending(inventory[slot], 0, 0, options[1], 1) end
            end
            refresh()
        end)
        api("SetOutfitToCustomSet", function(id)
            local set = (t().customSets or {})[id]
            if not set then return end
            replace({})
            for slot, r in pairs(set.slots or {}) do
                local target = inventory[slot]
                if target and (r.appearanceID or 0) > 0 then pending(target, 0, 0, r.appearanceID, 1) end
                if target and (r.illusionID or 0) > 0 then pending(target, 1, 0, r.illusionID, 1) end
                if slot == 3 and (r.secondaryAppearanceID or 0) > 0 then pending(2, 0, 0, r.secondaryAppearanceID, 1) end
            end
            refresh()
        end)
        api("GetPendingTransmogCost", function()
            local cost = 0
            for _, r in pairs(draft().slots) do cost = cost + (source(r.transmogID).cost or 0) end
            return cost, t().modifierFlags or 0
        end)
        api("CommitAndApplyAllPending", function(discount)
            local r, x = rows()[view()], draft()
            if not r or r.isDisabled then return end
            r.slots, r.secondary = r.slots or {}, r.secondary or {}
            for k, v in pairs(x.slots) do
                r.slots[k] = v
                fire("VIEWED_TRANSMOG_OUTFIT_SLOT_SAVE_SUCCESS", v.slot, v.type, v.option)
            end
            for k, v in pairs(x.secondary) do r.secondary[k] = v end
            if discount and next(x.slots) then t().discountAvailable = false end
            x.slots, x.secondary = {}, {}
            commitSituations()
            display(view())
            refresh()
        end)
    end
    -- ItemDocumentation.lua, Blizzard_ObjectAPI/Item.lua and the client inventory enum.
    -- Prefer a matching item link over another instance of the same ID. Only use optional fields the fixture provides.
    local itemMetadata
    do
        local function metadata(x)
            if x == nil then return nil end
            local id = itemId(x) or _G.C_Item.GetItemIDForItemInfo(x)
            local state, match = C()
            local function find(slots)
                for _, it in pairs(slots) do
                    if it.link == x or (not id and it.name == x) then return it end
                    if id and it.id == id then match = match or it end
                end
            end
            local exact = find(state.equipment)
            if exact then return exact end
            for _, bag in pairs(state.bags) do
                exact = find(bag.slots)
                if exact then return exact end
            end
            return match or (id and (env.data or {}).items and env.data.items[id])
        end
        itemMetadata = metadata
        def("C_PlayerInfo.CanUseItem", function(x)
            local it = metadata(x)
            return type(it) == "table" and it.usable ~= false
        end)
        -- TransmogItemsDocumentation: several modified appearances can share
        -- one visual. Collection state belongs to the source, not the visual ID.
        area("transmog", nil, {})
        do
            local setTransmog = capi.areas.transmog
            capi.areas.transmog = function(v)
                local before = S.transmog.sources
                local events = setTransmog(v)
                local after = S.transmog.sources
                if type(before) ~= "table" or type(after) ~= "table" then return events end
                local function collected(row) return type(row) == "table" and row.isCollected == true end
                for id, row in pairs(after) do
                    if type(id) == "number" and collected(row) and not collected(before[id]) then
                        events[#events + 1] = { "TRANSMOG_COLLECTION_SOURCE_ADDED", id, n = 2 }
                    end
                end
                for id, row in pairs(before) do
                    if type(id) == "number" and collected(row) and not collected(after[id]) then
                        events[#events + 1] = { "TRANSMOG_COLLECTION_SOURCE_REMOVED", id, n = 2 }
                    end
                end
                table.sort(events, function(a, b) return a[2] < b[2] end)
                if #events > 0 then
                    if client == "forever" then
                        for i = 1, #events do
                            local id = events[i][2]
                            if collected(after[id]) and after[id].isCosmetic == true then
                                events[#events + 1] = { "TRANSMOG_COSMETIC_COLLECTION_SOURCE_ADDED", id, n = 2 }
                            end
                        end
                    end
                    events[#events + 1] = { "TRANSMOG_COLLECTION_UPDATED", n = 1 }
                end
                return events
            end
        end
        function st.character.tooltip.SetOutfit(id) return st.character.tooltip.title((S.transmog.outfits or {})[id]) end
        function st.character.tooltip.SetTransmogrifyItem(slot)
            return st.character.tooltip.item((S.transmog.pending or {})[slot])
        end
        local function source(id) return (S.transmog.sources or {})[id] end
        def("C_TransmogCollection.GetItemInfo", function(x)
            local it = metadata(x)
            local id = it and it.id or itemId(x)
            local selected = it and it.transmog and it.transmog.sourceID
            if selected and source(selected) then return source(selected).visualID, selected end
            local match
            for key, row in pairs(S.transmog.sources or {}) do
                if row.itemID == id and id then
                    if row.itemLink and row.itemLink == x then return row.visualID, key end
                    if match == nil then match = key else match = false end
                end
            end
            if match then return source(match).visualID, match end
        end)
        def("C_TransmogCollection.GetSourceInfo", function(id)
            local row = copy(source(id))
            if row then row.sourceID = id; return row end
        end)
        def("C_TransmogCollection.GetSourceItemID", function(id) local row = source(id); return row and row.itemID end)
        def("C_TransmogCollection.PlayerHasTransmogItemModifiedAppearance", function(id)
            local row = source(id)
            return row ~= nil and row.isCollected == true
        end)
        -- TransmogItemsDocumentation, AppearanceSourceDocumentation and Blizzard_Wardrobe.
        -- Multiple modified appearances can grant one visual, including sources excluded from a filtered page.
        do
            local function api(k, fn) def("C_TransmogCollection." .. k, fn) end
            local function map(k)
                local t = S.transmog
                t[k] = t[k] or {}
                return t[k]
            end
            local function ids(rows)
                local out = {}
                for id in pairs(rows) do out[#out + 1] = id end
                table.sort(out)
                return out
            end
            local function visual(id) return map("appearances")[id] or {} end
            local function category(id) return map("categories")[id] or {} end
            local function all(id)
                local out = {}
                for k, s in pairs(map("sources")) do if s.visualID == id then out[#out + 1] = k end end
                table.sort(out)
                return out
            end
            api("GetAllAppearanceSources", all)
            local function fits(s, class, cat, loc)
                local slot = s.inventorySlot or s.slot
                return (not cat or cat == 0 or s.categoryID == cat) and (not class or class == 0 or not s.classID or class == s.classID)
                    and (not loc or not loc.slotID or not slot or slot == loc.slotID)
            end
            local function sources(id, cat, loc, class)
                local out = {}
                for _, k in ipairs(all(id)) do
                    local s = source(k)
                    if fits(s, class, cat, loc) and (not class or s.isValidSourceForPlayer ~= false) then
                        out[#out + 1] = d["C_TransmogCollection.GetSourceInfo"](k)
                    end
                end
                return out
            end
            api("GetAppearanceSources", function(id, cat, loc) return sources(id, cat, loc) end)
            api("GetValidAppearanceSourcesForClass", function(id, class, cat, loc) return sources(id, cat, loc, class) end)
            api("GetAppearanceInfoBySource", function(k)
                local s = source(k)
                if not s then return end
                local a, group = visual(s.visualID), all(s.visualID)
                local own, valid = a.isCollected == true, false
                for _, id in ipairs(group) do
                    local r = source(id)
                    own, valid = own or r.isCollected == true, valid or r.isValidSourceForPlayer ~= false
                end
                return { appearanceID = s.visualID, appearanceIsCollected = own, sourceIsCollected = s.isCollected == true,
                    sourceIsCollectedPermanent = s.isCollected == true and not s.isConditional, sourceIsCollectedConditional = s.isConditional == true,
                    meetsTransmogPlayerCondition = s.meetsTransmogPlayerCondition ~= false, appearanceIsUsable = a.isUsable ~= false,
                    appearanceHasAnyNonLevelRequirements = a.hasRequirements == true, appearanceMeetsNonLevelRequirements = a.meetsRequirements ~= false,
                    appearanceNumSources = #group, sourceIsKnown = s.isKnown ~= false, canDisplayOnPlayer = s.canDisplayOnPlayer ~= false,
                    isAnySourceValidForPlayer = valid }
            end)
            local function enchant(id)
                local a = visual(id)
                if a.canHaveIllusion ~= nil then return a.canHaveIllusion end
                for _, k in ipairs(all(id)) do if category(source(k).categoryID).canHaveIllusions then return true end end
                return false
            end
            api("CanAppearanceHaveIllusion", enchant)
            api("GetAppearanceSourceInfo", function(id)
                local s = source(id)
                if s then return { category = s.categoryID, itemAppearanceID = s.visualID, canHaveIllusion = enchant(s.visualID),
                    icon = s.icon, isCollected = s.isCollected == true, itemLink = s.itemLink, transmoglink = s.transmoglink,
                    sourceType = s.sourceType, itemSubclass = s.itemSubclass, ignoreModelAttachmentChecksForIllusion = s.ignoreModelAttachmentChecksForIllusion } end
            end)
            for k, field in pairs({ GetSourceIcon = "icon", GetSourceRequiredHoliday = "holidayName", GetCategoryForItem = "categoryID",
                GetPairedArtifactAppearance = "pairedSourceID" }) do
                api(k, function(id) local s = source(id); if s then return s[field] end end)
            end
            api("GetAppearanceSourceDrops", function(id) return copy((source(id) or {}).drops or {}) end)
            local function camera(id, variation)
                local a = visual(id)
                return (a.cameraIDs or {})[variation] or a.cameraID
            end
            api("GetAppearanceCameraID", camera)
            api("GetAppearanceCameraIDBySource", function(id, v)
                local s = source(id)
                if s then return (s.cameraIDs or {})[v] or s.cameraID or camera(s.visualID, v) end
            end)
            api("GetArtifactAppearanceStrings", function(id) local a = visual(id); return a.name, a.hyperlink end)
            api("GetFallbackWeaponAppearance", function() return S.transmog.fallbackWeapon end)
            api("GetCategoryInfo", function(id)
                local c = map("categories")[id]
                if c then return c.name, c.isWeapon == true, c.canHaveIllusions == true, c.canMainHand == true, c.canOffHand == true, c.canRanged == true end
            end)
            api("IsCategoryValidForItem", function(cat, x)
                local _, k = d["C_TransmogCollection.GetItemInfo"](x)
                if k then return source(k).categoryID == cat end
                local id = itemId(x)
                for _, s in pairs(map("sources")) do if id and s.itemID == id and s.categoryID == cat then return true end end
                return false
            end)
            api("PlayerKnowsSource", function(id) local s = source(id); return s ~= nil and s.isKnown ~= false end)
            for k, field in pairs({ PlayerCanCollectSource = "playerCanCollect", AccountCanCollectSource = "accountCanCollect" }) do
                api(k, function(id)
                    local s = source(id)
                    if not s or s.hasItemData == false then return false, false end
                    return true, s[field] == true
                end)
            end
            local function owned(id, mod)
                for _, s in pairs(map("sources")) do
                    if id and s.itemID == id and (mod == nil or (s.itemModID or 0) == mod) and s.isCollected then return true end
                end
                return false
            end
            api("PlayerHasTransmog", owned)
            api("PlayerHasTransmogByItemInfo", function(x)
                local _, k = d["C_TransmogCollection.GetItemInfo"](x)
                if k then return source(k).isCollected == true end
                return owned(itemId(x))
            end)
            api("IsAppearanceHiddenVisual", function(id) return visual(id).isHideVisual == true end)
            api("GetIsAppearanceFavorite", function(id) return visual(id).isFavorite == true end)
            api("SetIsAppearanceFavorite", function(id, on)
                local a = visual(id)
                if a.isFavorite == on or not map("appearances")[id] and #all(id) == 0 then return end
                a.isFavorite, map("appearances")[id] = on, a
                fire("TRANSMOG_COLLECTION_ITEM_FAVORITE_UPDATE", id, on)
            end)
            api("HasFavorites", function()
                for _, a in pairs(map("appearances")) do if a.isFavorite then return true end end
                return false
            end)
            api("HasAnyAppearance", function()
                for _, rows in ipairs({ map("sources"), map("appearances") }) do
                    for _, a in pairs(rows) do if a.isCollected then return true end end
                end
                return false
            end)
            api("GetLatestAppearance", function()
                local s = source(S.transmog.latestSource)
                if s then return s.visualID, s.categoryID end
            end)
            api("IsNewAppearance", function(id)
                if visual(id).isNew then return true end
                for _, k in ipairs(all(id)) do if source(k).isNew then return true end end
                return false
            end)
            api("ClearNewAppearance", function(id)
                visual(id).isNew = false
                for _, k in ipairs(all(id)) do source(k).isNew = false end
            end)
            local function illusion(id)
                local r = copy(map("illusions")[id])
                if r then r.visualID = r.visualID or id; return r end
            end
            api("GetIllusionInfo", illusion)
            api("GetIllusionStrings", function(id)
                local a = map("illusions")[id]
                if a then return a.name, a.hyperlink, a.sourceText end
            end)
            api("GetIllusions", function(cat)
                local out = {}
                for _, id in ipairs(ids(map("illusions"))) do
                    local a = illusion(id)
                    if not cat or not a.categoryID or a.categoryID == cat then out[#out + 1] = a end
                end
                return out
            end)
            api("IsSpellItemEnchantmentHiddenVisual", function(id)
                for _, a in pairs(map("illusions")) do if a.spellItemEnchantmentID == id and a.isHideVisual then return true end end
                return false
            end)

            -- Filter indices correspond to the client's TRANSMOG_SOURCE labels.
            local function filters() return map("filters") end
            local function count() return S.transmog.numSources or 6 end
            local function valid(i) return i > 0 and i <= count() and not (S.transmog.invalidSources or {})[i] end
            local function checked(i) return not (filters().excluded or {})[i] end
            local function set(i, on)
                if not valid(i) then return end
                local f = filters()
                f.excluded = f.excluded or {}
                f.excluded[i] = not on or nil
            end
            local function allSources()
                for i = 1, count() do if valid(i) and not checked(i) then return false end end
                return true
            end
            local function both() return filters().collected ~= false and filters().uncollected ~= false end
            api("GetNumTransmogSources", count)
            api("IsValidTransmogSource", valid)
            api("SetSourceTypeFilter", set)
            api("IsSourceTypeFilterChecked", checked)
            api("SetAllSourceTypeFilters", function(on) for i = 1, count() do set(i, on) end end)
            api("AreAllSourceTypeFiltersChecked", allSources)
            api("SetAllCollectionTypeFilters", function(on) filters().collected, filters().uncollected = on, on end)
            api("AreAllCollectionTypeFiltersChecked", both)
            for part, key in pairs({ AllFactions = "allFactions", AllRaces = "allRaces", Collected = "collected", Uncollected = "uncollected" }) do
                api("Get" .. part .. "Shown", function() return filters()[key] ~= false end)
                api("Set" .. part .. "Shown", function(on) filters()[key] = on end)
            end
            local function class() return filters().classID or S.transmog.defaultClassID or 0 end
            api("GetClassFilter", class)
            api("SetClassFilter", function(id) filters().classID = id end)
            api("SetDefaultFilters", function() S.transmog.filters = {} end)
            api("IsUsingDefaultFilters", function()
                return both() and allSources() and filters().allFactions ~= false and filters().allRaces ~= false
                    and class() == (S.transmog.defaultClassID or 0)
            end)
            local function matches(s, a)
                local f = filters()
                if not checked(s.sourceType) or (f.allRaces == false and s.wrongRace) or (f.allFactions == false and s.wrongFaction) then return false end
                local text = (map("search")[1] or ""):lower()
                return text == "" or (s.name or ""):lower():find(text, 1, true) or (a.name or ""):lower():find(text, 1, true)
            end
            local function rows(cat, loc, filtered, option)
                local grouped, ownedByID = {}, {}
                for _, s in pairs(map("sources")) do
                    local id = s.visualID
                    if id and s.isCollected then ownedByID[id] = true end
                    if id and fits(s, filtered and class(), cat, loc) and (not s.option or not option or s.option == option)
                        and (not filtered or matches(s, visual(id))) then grouped[id] = true end
                end
                local out, n, f = {}, 0, filters()
                for _, id in ipairs(ids(grouped)) do
                    local a = visual(id)
                    local own = ownedByID[id] or a.isCollected == true
                    if not filtered or f[own and "collected" or "uncollected"] ~= false then
                        local row = copy(a)
                        row.visualID, row.isCollected, row.isFavorite = id, own, a.isFavorite == true
                        out[#out + 1] = row
                        if own then n = n + 1 end
                    end
                end
                return out, n
            end
            api("GetCategoryAppearances", function(cat, loc, option) return (rows(cat, loc, true, option)) end)
            for prefix, filtered in pairs({ Get = false, GetFiltered = true }) do
                api(prefix .. "CategoryTotal", function(cat) return #rows(cat, nil, filtered) end)
                api(prefix .. "CategoryCollectedCount", function(cat) return select(2, rows(cat, nil, filtered)) end)
            end
            api("SetSearchAndFilterCategory", function(cat) S.transmog.searchCategory = cat end)
            api("UpdateUsableAppearances", function() fire("TRANSMOG_COLLECTION_ITEM_UPDATE") end)
            local function size(kind)
                local t = S.transmog
                if kind == 1 then return #rows(t.searchCategory) end
                return #ids(t.sets or {})
            end
            local function busy(kind) return map("searching")[kind] == true end
            api("SearchSize", size)
            api("SearchProgress", function(kind) return busy(kind) and (S.transmog.searchProgress or 0) or size(kind) end)
            api("IsSearchInProgress", busy)
            api("IsSearchDBLoading", function() return S.transmog.loading == true end)
            api("SetSearch", function(kind, text)
                map("search")[kind] = text
                map("searching")[kind] = S.transmog.loading == true
                return not busy(kind)
            end)
            api("ClearSearch", function(kind) map("search")[kind], map("searching")[kind] = nil, nil; return true end)
            api("EndSearch", function() S.transmog.searching = {} end)

            -- A generated link refers to an immutable snapshot in this run only.
            local function custom(id) return map("customSets")[id] end
            local function maxSets() return S.transmog.maxCustomSets or 25 end
            local function validName(name) return type(name) == "string" and name:find("%S") ~= nil and not name:find("%c") end
            api("GetCustomSets", function() return ids(map("customSets")) end)
            api("GetNumMaxCustomSets", maxSets)
            api("IsValidCustomSetName", validName)
            api("GetCustomSetInfo", function(id) local r = custom(id); if r then return r.name, r.icon end end)
            api("GetCustomSetItemTransmogInfoList", function(id) local r = custom(id); if r then return copy(r.slots) end end)
            api("GetInspectItemTransmogInfoList", function() return copy(S.transmog.inspect or {}) end)
            api("NewCustomSet", function(name, icon, slots)
                local keys = ids(map("customSets"))
                if #keys >= maxSets() or not validName(name) then return end
                local id = math.max(S.transmog.lastCustomID or 0, keys[#keys] or 0) + 1
                S.transmog.lastCustomID = id
                map("customSets")[id] = { name = name, icon = icon, slots = copy(slots) }
                fire("TRANSMOG_CUSTOM_SETS_CHANGED")
                return id
            end)
            api("RenameCustomSet", function(id, name)
                local row = custom(id)
                if not row or not validName(name) or row.name == name then return end
                row.name = name
                fire("TRANSMOG_CUSTOM_SETS_CHANGED")
            end)
            api("ModifyCustomSet", function(id, slots)
                local row = custom(id)
                if not row or sameValue(row.slots, slots) then return end
                row.slots = copy(slots)
                fire("TRANSMOG_CUSTOM_SETS_CHANGED")
            end)
            api("DeleteCustomSet", function(id)
                if not custom(id) then return end
                map("customSets")[id] = nil
                fire("TRANSMOG_CUSTOM_SETS_CHANGED")
            end)
            api("GetCustomSetHyperlinkFromItemTransmogInfoList", function(slots)
                local links = map("customSetLinks")
                local link
                repeat
                    S.transmog.linkIndex = (S.transmog.linkIndex or 0) + 1
                    link = "|Htransmogoutfit:" .. S.transmog.linkIndex .. "|h[Outfit]|h"
                until not links[link]
                links[link] = copy(slots)
                return link
            end)
            api("GetItemTransmogInfoListFromCustomSetHyperlink", function(link) return copy(map("customSetLinks")[link]) end)
        end
        local function locked(id) return (S.transmog.lockedOutfits or {})[id] == true end
        def("C_TransmogOutfitInfo.IsLockedOutfit", locked)
        def("C_TransmogOutfitInfo.IsEquippedGearOutfitLocked", function() return locked(S.transmog.equippedOutfitID) end)
        -- ItemDocumentation distinguishes identifier queries from live ItemLocation
        -- queries. Comparisons are supplied for ordered pairs of exact links.
        for method, field in pairs({ IsAnimaItemByID = "anima", IsArtifactPowerItem = "artifactPower", IsCurioItem = "curio" }) do
            def("C_Item." .. method, function(x)
                local it = metadata(x)
                return it ~= nil and it[field] == true
            end)
        end
        for method, field in pairs({ IsCorruptedItem = "corrupted", IsDecorItem = "decor", IsRelicItem = "relic" }) do
            def("C_Item." .. method, function(x)
                local it = metadata(x)
                if not it then return nil end
                return it[field] == true
            end)
        end
        for method, field in pairs({ IsItemCorrupted = "corrupted", IsItemConduit = "conduit", IsItemCorruptionRelated = "corruptionRelated",
            IsItemCorruptionResistant = "corruptionResistant", CanViewItemPowers = "viewablePowers",
            DoesItemMatchBonusTreeReplacement = "matchesBonusTreeReplacement", DoesItemMatchTrackJump = "matchesTrackJump",
            DoesItemMatchTargetEnchantingSpell = "matchesTargetEnchantingSpell",
            DoesItemMatchSpellItemCondition = "matchesSpellItemCondition" }) do
            def("C_Item." .. method, function(loc)
                local it = itemAt(loc)
                return it ~= nil and it[field] == true
            end)
        end
        def("C_Item.GetItemStatDelta", function(first, second)
            local it = metadata(first)
            if it and it.link == first and it.statDeltas and it.statDeltas[second] then return copy(it.statDeltas[second]) end
        end)
        -- ItemDocumentation: itemInfo may be an ID, name or hyperlink. Keep
        -- per-copy spell and appearance data on the item itself.
        for _, kind in ipairs({ "Helpful", "Harmful" }) do
            def("C_Item.Is" .. kind .. "Item", function(x)
                local it = metadata(x)
                if it and it[kind:lower()] ~= nil then return it[kind:lower()] end
                local spell = it and it.spellID or select(2, _G.C_Item.GetItemSpell(x))
                local check = _G.C_Spell["IsSpell" .. kind]
                if spell and check then return check(spell) end
            end)
        end
        def("C_Item.GetItemChildInfo", function(x, slot)
            local it, ids = metadata(x), {}
            for _, child in ipairs(it and it.children or {}) do
                if not slot or slot == child.slotID then ids[#ids + 1] = child.id end
            end
            return ids
        end)
        def("C_Item.GetFirstTriggeredSpellForItem", function(id, quality)
            local it = metadata(id)
            local spells = it and it.triggeredSpells and it.triggeredSpells[quality]
            if spells then return spells[1] end
        end)
        def("C_Item.GetSetBonusesForSpecializationByItemID", function(spec, id)
            local it = metadata(id)
            return copy(it and it.setBonuses and it.setBonuses[spec] or {})
        end)
        def("C_Item.IsItemSpecificToPlayerClass", function(x)
            local it = metadata(x)
            if it and it.class then return it.class == C().player.class end
        end)
        -- MerchantFrame_GetLimitedCurrencyItemInfo consumes the currency's
        -- current quantities, not a frozen copy from when the item was added.
        def("C_Item.GetLimitedCurrencyItemInfo", function(x)
            local it = metadata(x)
            if not (it and it.limitedCurrencyID) then return end
            for _, row in ipairs(C().currencies.list or {}) do
                if row.id == it.limitedCurrencyID then return row.name, row.icon, row.count, row.max, row.totalEarned end
            end
        end)
        -- DressUpFrames and Blizzard_TransmogShared distinguish the applied
        -- appearance from the effective appearance after absent overrides.
        for _, kind in ipairs({ "Base", "Applied", "Current" }) do
            def("C_Item.Get" .. kind .. "ItemTransmogInfo", function(loc)
                local it = itemAt(loc)
                local t = it and it.transmog
                if not t then return end
                if kind ~= "Current" then return copy(t[kind:lower()]) end
                local current = copy(t.base or {})
                for k, id in pairs(t.applied or {}) do if id ~= 0 then current[k] = id end end
                return current
            end)
        end
        def("C_Item.CanItemTransmogAppearance", function(loc)
            local it = itemAt(loc)
            local errors = _G.Enum.TransmogOutfitSlotError
            if not it then return false, errors.NoItem end
            local code = it.transmog and it.transmog.errorCode
            if code then return code == errors.Ok, code end
        end)
        def(client == "era" and "C_Item.IsDressableItem" or "C_Item.IsDressableItemByID", function(x)
            local it = metadata(x)
            local base = type(it) == "table" and it.transmog and it.transmog.base
            if base and base.appearanceID then return base.appearanceID ~= 0 end
            return select(2, d["C_TransmogCollection.GetItemInfo"](x)) ~= nil
        end)
        def("C_Item.GetItemLearnTransmogSet", function(x)
            local it = metadata(x)
            return it and it.learnTransmogSet
        end)
        def("C_Item.GetItemConversionOutputIcon", function(loc)
            local it = itemAt(loc)
            return it and it.conversion and it.conversion.icon
        end)
        def("C_Item.IsItemConvertibleAndValidForPlayer", function(loc)
            local it = itemAt(loc)
            return it and it.conversion and it.conversion.valid
        end)
        local keys, types = {}, {}
        for name, index in pairs(_G.Enum and _G.Enum.InventoryType or {}) do
            local token = name:match("^Index(.+)Type$")
            if token then
                token = token:gsub("^NonEquip$", "Non_Equip"):gsub("^Profession", "Profession_"):gsub("^Equipablespell", "Equipablespell_")
                keys[index] = "INVTYPE_" .. token:upper()
                types[keys[index]] = index
            end
        end
        def("C_Item.GetItemInventorySlotKey", function(index) return keys[index] end)
        def("C_Item.GetItemInventorySlotInfo", function(index) return _G[keys[index]] end)
        local function inventoryType(it, id)
            local token = it and it.equipLoc or select(4, _G.C_Item.GetItemInfoInstant(id))
            if token == "" then return types.INVTYPE_NON_EQUIP end
            return types[token]
        end
        def("C_Item.GetItemInventoryTypeByID", function(x) return inventoryType(metadata(x), x) end)
        def("C_Item.GetItemInventoryType", function(loc)
            local it = itemAt(loc)
            if it then return inventoryType(it, it.id) end
        end)
        def("C_Item.IsEquippedItemType", function(name)
            if type(name) ~= "string" or name == "" then return false end
            for _, it in pairs(C().equipment) do
                local _, class, sub = _G.C_Item.GetItemInfoInstant(it.id)
                if name == (it.itemType or class) or name == (it.itemSubType or sub) then return true end
            end
            return false
        end)
        def("C_Item.GetItemNumAddedSockets", function(x)
            local it = metadata(x)
            return it and (it.addedSockets or (it.sockets and 0))
        end)
        def("C_Item.GetItemNumSockets", function(x)
            local it = metadata(x)
            if it and it.socketTypes then return #it.socketTypes end
            if it and it.sockets then return it.sockets + (it.addedSockets or 0) end
            local stats = it and it.stats or _G.C_Item.GetItemStats(x)
            if type(stats) ~= "table" then return nil end
            local n = 0
            for k, v in pairs(stats) do if k:match("^EMPTY_SOCKET_") then n = n + v end end
            local link = type(x) == "string" and x:find("item:") and x or (it and it.link)
            if link then
                for index = 1, 4 do if _G.C_Item.GetItemGemID(link, index) then n = n + 1 end end
            end
            return n
        end)
        def("C_Item.GetItemUniqueness", function(x)
            local it = metadata(x)
            local u = it and it.uniqueness
            if u and u.limitCategoryID and u.limitCategoryCount then return u.limitCategoryID, u.limitCategoryCount end
        end)
        def("C_Item.GetItemUniquenessByID", function(x)
            local it = metadata(x)
            local u = it and it.uniqueness
            if u then return u.isUnique, u.limitCategoryName, u.limitCategoryCount, u.limitCategoryID end
        end)
        def("C_Item.GetItemCreationContext", function(x)
            local it = metadata(x)
            if it and it.creationContext then return it.id, it.creationContext end
        end)
        def("C_Item.GetItemSpecInfo", function(x)
            local it = metadata(x)
            if it and it.specs then
                local out = {}
                for i, spec in ipairs(it.specs) do out[i] = spec.specID end
                return out
            end
        end)
        def("C_Item.DoesItemContainSpec", function(x, classID, specID)
            local it = metadata(x)
            if not (it and it.specs) then return nil end
            for _, spec in ipairs(it.specs) do
                if spec.classID == classID and (not specID or specID == 0 or spec.specID == specID) then return true end
            end
            return false
        end)
        def("C_Item.IsItemBindToAccountUntilEquip", function(x)
            local it = metadata(x)
            local bind = it and it.bindType or select(14, _G.C_Item.GetItemInfo(x))
            return bind == _G.Enum.ItemBind.ToBnetAccountUntilEquipped
        end)
    end
    -- ContainerFrame reads the purchase summary then each cost by index.
    do
        local function purchase(bag, slot, equipped)
            local c = C()
            if equipped then return c.equipment[slot] end
            return c.bags[bag] and c.bags[bag].slots[slot]
        end
        def("C_Container.IsBattlePayItem", function(bag, slot)
            local it = purchase(bag, slot)
            return it ~= nil and it.battlePay == true
        end)
        def("C_Container.GetMaxArenaCurrency", function() return S.flags.maxArenaCurrency or 0 end)
        local function stone()
            for bag = 0, 4 do
                local b = C().bags[bag]
                for i = 1, b and b.size or 0 do
                    local it = b.slots[i]
                    if it and (it.id == 6948 or it.hearthstone) then return it, bag, i end
                end
            end
        end
        def("C_Container.PlayerHasHearthstone", function() local it = stone(); return it and it.id end)
        def("C_Container.UseHearthstone", function()
            local it, bag, slot = stone()
            if not it or it.locked or it.usable == false or d["C_Item.IsLocked"]({ bagID = bag, slotIndex = slot }) then return false end
            S.used[#S.used + 1] = { bag = bag, slot = slot, id = it.id }
            return true
        end)
        def("C_Container.ContainerRefundItemPurchase", function(bag, slot, equipped)
            local c, it = C(), purchase(bag, slot, equipped)
            local loc = equipped and { equipmentSlotIndex = slot } or { bagID = bag, slotIndex = slot }
            if not it or c.cursor or it.locked or d["C_Item.IsLocked"](loc) or not d["C_Item.CanBeRefunded"](loc) then return end
            local p, credits, replacements = it.purchase, {}, {}
            if (p.money or 0) < 0 then return end
            -- Resolve every currency and reserve every required slot before removing the purchase.
            for _, cost in ipairs(p.currencies or {}) do
                local row
                for _, r in ipairs(c.currencies.list or {}) do
                    if cost.currencyID and r.id == cost.currencyID or not cost.currencyID and cost.name and r.name == cost.name then row = r; break end
                end
                if not row or (cost.currencyCount or 0) <= 0 then return end
                credits[row] = (credits[row] or 0) + cost.currencyCount
            end
            local costs = p.items or {}
            for id = 0, 4 do
                local b = c.bags[id]
                for i = 1, b and b.size or 0 do
                    if #replacements == #costs then break end
                    if not b.slots[i] or b.slots[i] == it then
                        local cost = costs[#replacements + 1]
                        local itemID = cost.itemID or tonumber((cost.hyperlink or ""):match("item:(%d+)"))
                        if not itemID or (cost.itemCount or 0) <= 0 then return end
                        local item = st.character.itemOf({ id = itemID, link = cost.hyperlink, count = cost.itemCount })
                        replacements[#replacements + 1] = { bag = id, slot = i, item = item }
                    end
                end
            end
            if #replacements < #costs then return end
            local changed = {}
            if equipped then c.equipment[slot] = nil; fire("PLAYER_EQUIPMENT_CHANGED", slot, false)
            else c.bags[bag].slots[slot] = nil; changed[bag] = true end
            for _, r in ipairs(replacements) do c.bags[r.bag].slots[r.slot] = r.item; changed[r.bag] = true end
            for row, amount in pairs(credits) do
                row.count = (row.count or 0) + amount
                fire("CURRENCY_DISPLAY_UPDATE", row.id, row.count)
            end
            if (p.money or 0) > 0 then c.money = (c.money or 0) + p.money; fire("PLAYER_MONEY") end
            for id in pairs(changed) do fire("BAG_UPDATE", id) end
            if next(changed) then fire("BAG_UPDATE_DELAYED") end
        end)
        def("C_Container.GetContainerItemPurchaseInfo", function(bag, slot, equipped)
            local it = purchase(bag, slot, equipped)
            local p = it and it.purchase
            if p then return { money = p.money or 0, refundSeconds = p.refundSeconds, itemCount = #(p.items or {}),
                currencyCount = #(p.currencies or {}), hasEnchants = p.hasEnchants == true } end
        end)
        for kind, field in pairs({ Item = "items", Currency = "currencies" }) do
            def("C_Container.GetContainerItemPurchase" .. kind, function(bag, slot, index, equipped)
                local it = purchase(bag, slot, equipped)
                local costs = it and it.purchase and it.purchase[field]
                if costs then return copy(costs[index]) end
            end)
        end
        def("C_Item.CanBeRefunded", function(loc)
            local it = itemAt(loc)
            local p = it and it.purchase
            return not not (p and (p.refundSeconds or 0) > 0 and ((p.money or 0) > 0 or #(p.items or {}) > 0 or #(p.currencies or {}) > 0))
        end)
    end
    -- BuffFrame.lua mutates timeLeft in the returned list, converting ms
    -- to seconds. Keep the legacy GetWeaponEnchantInfo fields in ms.
    def("C_Item.GetWeaponEnchantInfo", function(slot)
        local key = ({ [0] = "main", "off", "thrown" })[slot]
        local e = (C().player.weaponEnchants or {})[key]
        if not e then return {} end
        if e.enchants then return copy(e.enchants) end
        return { { hasEnchant = true, enchantType = e.enchantType or e.enchantmentType or _G.Enum.ItemEnchantType.Temporary,
            timeLeft = e.expires or 0, charges = e.charges or 0, enchantID = e.id, enchantIconID = e.icon } }
    end)
    do
        -- PaperDollInfo prefers imbues. C_Spell targets an explicit type in the same list.
        local function pick(slot, kind)
            local types, chosen, index = _G.Enum.ItemEnchantType
            for i, e in ipairs(d["C_Item.GetWeaponEnchantInfo"](slot)) do
                if e.hasEnchant and (e.enchantType == types.Temporary or e.enchantType == types.Imbue)
                    and (kind == nil or e.enchantType == kind) then
                    chosen, index = e, i
                    if e.enchantType == types.Imbue then break end
                end
            end
            return chosen, index
        end
        local function cancel(slot, kind)
            local _, index = pick(slot, kind)
            if not index then return end
            local key = ({ [0] = "main", "off", "thrown" })[slot]
            local enchants = C().player.weaponEnchants
            local rows = enchants[key].enchants
            if rows then table.remove(rows, index) end
            if not rows or #rows == 0 then enchants[key] = nil end
            event("WEAPON_ENCHANT_CHANGED")
        end
        def("C_PaperDollInfo.GetTemporaryEnchantmentInfo", function(slot)
            local chosen = pick(slot - 16)
            if chosen then return { enchantID = chosen.enchantID, remainingTimeMs = chosen.timeLeft or 0,
                chargesRemaining = chosen.charges or 0, hasExpirationTime = (chosen.timeLeft or 0) > 0 } end
        end)
        def("C_PaperDollInfo.CancelTemporaryEnchantment", function(slot) cancel(slot - 16) end)
        def("C_Spell.CancelItemTempEnchantment", function(slot, kind)
            if kind ~= nil then cancel(slot, kind) end
        end)
    end

    -- DyeColorInfoDocumentation and Deprecated_12_1_0. A single item can
    -- supply several colors. Legacy singular getters select the first ID.
    area("dyes", nil, {})
    do
        local function api(name, fn) def("C_DyeColor." .. name, fn) end
        local function find(rows, id)
            for _, row in ipairs(rows or {}) do if row.ID == id then return row end end
        end
        local function owned(row) return row ~= nil and (row.numOwned or 0) > 0 end
        local function ids(rows, onlyOwned, field, value)
            local result = {}
            for _, row in ipairs(rows or {}) do
                if (not onlyOwned or owned(row)) and (not field or (value ~= nil and row[field] == value)) then
                    result[#result + 1] = row.ID
                end
            end
            return result
        end
        api("GetAllDyeColorCategories", function() return ids(S.dyes.categories) end)
        api("GetAllDyeColors", function(onlyOwned) return ids(S.dyes.colors, onlyOwned) end)
        api("GetDyeColorCategoryInfo", function(id) return copy(find(S.dyes.categories, id)) end)
        api("GetDyeColorInfo", function(id)
            local row = copy(find(S.dyes.colors, id))
            if row then
                row.numOwned = row.numOwned or 0
                for _, key in ipairs({ "swatchColorStart", "swatchColorEnd" }) do
                    local c = row[key]
                    if c then row[key] = _G.CreateColor(c.r, c.g, c.b, 1) end
                end
            end
            return row
        end)
        api("IsDyeColorOwned", function(id) return owned(find(S.dyes.colors, id)) end)
        api("GetDyeColorsInCategory", function(id, onlyOwned) return ids(S.dyes.colors, onlyOwned, "dyeColorCategoryID", id) end)
        for suffix, resolve in pairs({ Item = itemId, ItemLocation = d["C_Item.GetItemID"] }) do
            local function colors(x) return ids(S.dyes.colors, false, "itemID", resolve(x)) end
            api("GetDyeColorsFor" .. suffix, colors)
            api("GetDyeColorFor" .. suffix, function(x) return colors(x)[1] end)
        end
    end

    -- ConsoleScriptCollectionDocumentation. Scripts are inert metadata, never executed.
    do
        local function id(n) return type(n) == "number" and n >= 0 and n % 1 == 0 end
        local function channel(n) return type(n) == "number" and n >= 0 and n <= 1 end
        area("console", nil, {})
        local set = capi.areas.console
        capi.areas.console = function(v)
            if v == false then return set(v) end
            assert(type(v) == "table", "console needs a record")
            local tags = {}
            for key, row in pairs(v.collections or {}) do
                assert(id(key) and type(row) == "table" and type(row.name) == "string", "invalid console collection")
                if row.tag ~= nil then
                    assert(type(row.tag) == "string" and not tags[row.tag], "console needs unique string tags")
                    tags[row.tag] = true
                end
                for _, e in ipairs(row.elements or {}) do
                    assert(type(e) == "table" and ((id(e.consoleScriptID) and e.collectionID == nil)
                        or (id(e.collectionID) and e.consoleScriptID == nil)), "invalid console element")
                end
            end
            for key, row in pairs(v.scripts or {}) do
                assert(id(key) and type(row) == "table" and type(row.name) == "string" and type(row.help) == "string"
                    and type(row.script) == "string" and type(row.params) == "string" and type(row.isLuaScript) == "boolean",
                    "invalid console script record")
            end
            for key, c in pairs(v.colors or {}) do
                assert(id(key) and type(c) == "table" and channel(c.r) and channel(c.g) and channel(c.b), "invalid console color")
            end
            return set(v)
        end
        local function data(id, row)
            if row then return { ID = id, name = row.name } end
        end
        def("C_ConsoleScriptCollection.GetCollectionDataByID", function(id)
            return data(id, (S.console.collections or {})[id])
        end)
        def("C_ConsoleScriptCollection.GetCollectionDataByTag", function(tag)
            if type(tag) ~= "string" then return end
            for id, row in pairs(S.console.collections or {}) do
                if row.tag == tag then return data(id, row) end
            end
        end)
        def("C_ConsoleScriptCollection.GetElements", function(id)
            local row = (S.console.collections or {})[id]
            return copy(row and row.elements or {})
        end)
        def("C_ConsoleScriptCollection.GetScriptData", function(id)
            local row = (S.console.scripts or {})[id]
            if row then
                local result = copy(row)
                result.ID = id
                return result
            end
            if st.onDefault then st.onDefault("C_ConsoleScriptCollection.GetScriptData", id) end
        end)
        def("ConsoleGetColorFromType", function(kind)
            local c = (S.console.colors or {})[kind]
            if c then return _G.CreateColor(c.r, c.g, c.b, 1) end
            if st.onDefault then st.onDefault("ConsoleGetColorFromType", kind) end
        end)
    end
    -- ModelSceneMixin and ModelSceneActorMixin register frame identities,
    -- independently of immutable scene, camera and display records.
    area("modelInfo", nil, {})
    do
        local set = capi.areas.modelInfo
        capi.areas.modelInfo = function(v)
            if v and v.fov ~= nil then
                local f = v.fov
                assert(type(f) == "table" and type(f.min) == "number" and type(f.default) == "number"
                    and type(f.max) == "number" and f.min > 0 and f.min <= f.default and f.default <= f.max
                    and f.max < math.huge, "invalid modelInfo.fov limits")
            end
            -- ModelPreviewFrame refreshes the displayed scene once for a catalog change.
            local old = S.modelInfo
            local events = set(v)
            for _, field in ipairs({ "scenes", "actors", "displays", "cameras" }) do
                if not sameValue(old[field] or {}, S.modelInfo[field] or {}) then
                    return { { "UI_MODEL_SCENE_INFO_UPDATED", n = 1 } }
                end
            end
            return events
        end
    end
    def("GetCameraFOVDefaults", function()
        local fov = S.modelInfo.fov
        if fov then return fov.default, fov.min, fov.max end
        if st.onDefault then st.onDefault("GetCameraFOVDefaults") end
        return 0, 0, 0
    end)
    def("GetUICameraInfo", function(id)
        local r = (S.modelInfo.uiCameras or {})[id]
        if not r then
            if st.onDefault then st.onDefault("GetUICameraInfo", id) end
            return 0,0,0,0,0,0,0,0,0,false
        end
        return r.posX,r.posY,r.posZ,r.lookAtX,r.lookAtY,r.lookAtZ,
            r.animID,r.animVariation,r.animFrame,r.useModelCenter
    end)
    do
        local function api(name, fn) def("C_ModelInfo." .. name, fn) end
        for suffix, key in pairs({ ModelScene = "activeScenes", ModelSceneActor = "activeActors" }) do
            api("AddActive" .. suffix, function(frame, id)
                local m = S.modelInfo
                m[key] = m[key] or setmetatable({}, { __mode = "k" })
                m[key][frame] = id
            end)
            api("ClearActive" .. suffix, function(frame)
                local active = S.modelInfo[key]
                if active then active[frame] = nil end
            end)
        end
        api("GetModelSceneInfoByID", function(id)
            local scene = (S.modelInfo.scenes or {})[id]
            if scene then return scene.modelSceneType, copy(scene.modelCameraIDs or {}), copy(scene.modelActorsIDs or {}), scene.flags or 0 end
        end)
        for suffix, key in pairs({ Actor = "actors", ActorDisplay = "displays", Camera = "cameras" }) do
            api("GetModelScene" .. suffix .. "InfoByID", function(id)
                local row = (S.modelInfo[key] or {})[id]
                if row then
                    local result = copy(row)
                    if st.installedFrom and st.installedFrom.CreateVector3D == "blizzard-ui" then
                        for _, field in ipairs({ "target", "zoomedTargetOffset", "position" }) do
                            local v = result[field]
                            if v then result[field] = _G.CreateVector3D(v.x, v.y, v.z) end
                        end
                    end
                    return result
                end
            end)
        end
    end

    local icon = global("C_Item.GetItemIcon")
    def("C_Item.GetItemIcon", function(loc)
        if type(loc) ~= "table" then return icon(loc) end
        local it = cachedItem(loc)
        return it and it.texture
    end)
    def("C_Item.IsBound", function(loc) local it = itemAt(loc); return it ~= nil and it.bound == true end)
    -- A lock lasts while the cursor holds the item taken from the slot: ClearCursor, DeleteCursorItem and every other way to empty the cursor release it.
    def("C_Item.IsLocked", function(loc)
        local it, k, a, b = itemAt(loc)
        local cur = C() and C().cursor
        local from = cur and cur.type == "item" and cur.from
        if it and it.locked then return true end
        if k == "equip" then return it ~= nil and from and from.equip == a or false end
        return it ~= nil and S.locked[key(k, a, b)] == true and k == "bag" and from and from.bag == a and from.slot == b or false
    end)
    def("C_Item.LockItem", function(loc) local it = itemAt(loc); if it then it.locked = true end end)
    def("C_Item.UnlockItem", function(loc) local it = itemAt(loc); if it then it.locked = false end end)
    def("C_Item.IsCurrentItem", function(x) local c = C(); local id = itemId(x); return c ~= nil and c.cursor ~= nil and c.cursor.type == "item" and id ~= nil and c.cursor.id == id end)
    -- Measured (CTProbe v20, Era 1.15.9.71313 and Forever 1.60.1.71309, gap I10): an item pick-up fires CURSOR_CHANGED(false, 1, 0, 0) from the default cursor, then
    -- ITEM_LOCK_CHANGED and ITEM_LOCKED of the bag slot. The old cursor type is 1 when the cursor already held an item (Enum.UICursorType).
    local function takeItem(c, id)
        local old = c.cursor and c.cursor.type == "item" and 1 or 0
        c.cursor = { type = "item", id = id }
        fire("CURSOR_CHANGED", false, 1, old, 0)
    end
    def("C_Cursor.GetCursorItem", function()
        local cur = C() and C().cursor
        local from = cur and cur.type == "item" and cur.from
        if not from or not (from.bag or from.equip) or not st.character.cursorSource(cur, false) then return end
        if from.equip then return _G.ItemLocation:CreateFromEquipmentSlot(from.equip) end
        return _G.ItemLocation:CreateFromBagAndSlot(from.bag, from.slot)
    end)
    -- ItemSocketInfo, Reforge and ScrappingMachineUI. Selections reference
    -- the original instance. Replacing the item invalidates the selection.
    do
        local socket, reforge, scrap = nil, nil, {}
        local function live(row)
            if row and itemAt(row.location) == row.item then return row.item end
        end
        function st.character.tooltip.SetSocketedItem() return st.character.tooltip.item(live(socket)) end
        function st.character.tooltip.SetReforgeItem() return st.character.tooltip.item(live(reforge)) end
        function st.character.tooltip.SetExistingSocketGem(i)
            local it = live(socket)
            return st.character.tooltip.item(it and it.gems and it.gems[i])
        end
        function st.character.tooltip.SetSocketGem(i)
            local it = live(socket)
            return st.character.tooltip.item(it and it.pendingGems and it.pendingGems[i])
        end
        local function cursorItem()
            local c = C()
            local cur = c.cursor
            local from = cur and cur.type == "item" and cur.from
            if not from or cur.split or not (from.bag or from.equip) then return end
            local location = { bagID = from.bag, slotIndex = from.slot, equipmentSlotIndex = from.equip }
            local item = itemAt(location)
            if item and not item.locked and item.id == cur.id then return { item = item, location = location } end
        end
        local function release(row)
            local loc = row.location
            if loc.bagID then S.locked[key("bag", loc.bagID, loc.slotIndex)] = nil end
            C().cursor = nil
            fire("CURSOR_CHANGED", true, 0, 1, 0)
        end
        local function openSocket(loc)
            local it = itemAt(loc)
            if not it or it.locked or not it.socketTypes or #it.socketTypes == 0 then return false end
            if socket then socket.item.pendingGems = nil end
            socket = { item = it, location = loc, sources = {} }
            fire("SOCKET_INFO_UPDATE")
            return true
        end
        def("SocketInventoryItem", function(slot) openSocket({ equipmentSlotIndex = slot }) end)
        def("C_Container.SocketContainerItem", function(bag, slot) return openSocket({ bagID = bag, slotIndex = slot }) end)
        local function consume(row, n)
            local loc, it = row.location, row.item
            it.count = it.count - n
            if it.count == 0 then C().bags[loc.bagID].slots[loc.slotIndex] = nil end
            fire("BAG_UPDATE", loc.bagID)
        end
        do
            local function api(name, fn)
                def("C_ItemSocketInfo." .. name, fn)
                if client == "era" and name ~= "CompleteSocketing" and name ~= "GetCurrUIType" and name ~= "IsArtifactRelicItem" then def(name, fn) end
            end
            api("GetSocketTypes", function(index)
                local it = live(socket)
                return it and it.socketTypes[index]
            end)
            api("CloseSocketInfo", function()
                if socket then socket.item.pendingGems = nil; socket = nil; fire("SOCKET_INFO_CLOSE") end
            end)
            api("GetCurrUIType", function() return (live(socket) or {}).socketUIType or 0 end)
            api("GetNumSockets", function() return #((live(socket) or {}).socketTypes or {}) end)
            api("GetSocketItemInfo", function()
                local it = live(socket)
                if it then return it.name, it.texture, it.quality end
            end)
            api("GetSocketItemRefundable", function() return (live(socket) or {}).refundable == true end)
            api("GetSocketItemBoundTradeable", function() return (live(socket) or {}).boundTradeable == true end)
            api("IsArtifactRelicItem", function(x)
                local it = itemMetadata(x)
                return type(it) == "table" and it.artifactRelic == true or
                    ((S.progression.artifactUI or {}).relics or {})[itemId(x)] ~= nil
            end)
            for prefix, field in pairs({ Existing = "gems", New = "pendingGems" }) do
                local function gem(i)
                    local it = live(socket)
                    if it and it.socketTypes[i] and it[field] and it[field][i] then return st.character.itemOf(it[field][i]) end
                end
                api("Get" .. prefix .. "SocketInfo", function(i)
                    local g = gem(i)
                    if g then
                        local matches = g.gemMatchesSocket
                        if matches == nil then matches = g.gemType == nil or g.gemType == "Prismatic" or
                            socket.item.socketTypes[i] == "Prismatic" or g.gemType == socket.item.socketTypes[i] end
                        return g.name, g.texture, matches
                    end
                end)
                api("Get" .. prefix .. "SocketLink", function(i)
                    local g = gem(i)
                    if g then return g.link end
                end)
            end
            local function bound()
                for _, g in pairs((live(socket) or {}).pendingGems or {}) do
                    if type(g) == "table" and g.bound then return true end
                end
                return false
            end
            api("HasBoundGemProposed", bound)
            api("ClickSocketButton", function(i)
                local it, row = live(socket), cursorItem()
                if not it or not it.socketTypes[i] then return end
                if row and row.item.gemType and row.location.bagID and row.item ~= it then
                    it.pendingGems = it.pendingGems or {}
                    socket.sources[i], it.pendingGems[i] = row, row.item
                    release(row)
                elseif not C().cursor and it.pendingGems and it.pendingGems[i] then
                    socket.sources[i], it.pendingGems[i] = nil, nil
                else return end
                socket.confirm = nil
                fire("SOCKET_INFO_UPDATE")
            end)
            local function complete()
                local it = live(socket)
                if not it or not socket.confirm then return end
                socket.confirm = nil
                local costs = {}
                for _, row in pairs(socket.sources) do
                    local g = live(row)
                    if not g or d["C_Item.IsLocked"](row.location) then fire("SOCKET_INFO_FAILURE"); return end
                    costs[g] = (costs[g] or 0) + 1
                    if costs[g] > g.count then fire("SOCKET_INFO_FAILURE"); return end
                end
                fire("SOCKET_INFO_ACCEPT")
                it.gems = it.gems or {}
                for i, g in pairs(it.pendingGems) do
                    it.gems[i] = st.character.itemOf(g)
                    it.gems[i].count = 1
                    local pattern = "(item:%d+:" .. string.rep("[^:|]*:", i) .. ")[^:|]*"
                    it.link = it.link:gsub(pattern, function(prefix) return prefix .. it.gems[i].id end, 1)
                end
                for _, row in pairs(socket.sources) do consume(row, 1) end
                if bound() then it.bound = true end
                it.refundable, it.boundTradeable, it.pendingGems, socket.sources = false, false, nil, {}
                fire("SOCKET_INFO_SUCCESS")
                fire("SOCKET_INFO_UPDATE")
            end
            api("CompleteSocketing", complete)
            api("AcceptSockets", function()
                local it = live(socket)
                if not it or not next(it.pendingGems or {}) then return end
                socket.confirm = true
                if it.refundable then fire("SOCKET_INFO_REFUNDABLE_CONFIRM")
                elseif bound() and not it.bound then fire("SOCKET_INFO_BIND_CONFIRM")
                else complete() end
            end)
        end
        -- ItemUpgradeDocumentation and Blizzard_ItemUpgradeUI. The first
        -- level is current. Costs accumulate but stat deltas use the target.
        do
            area("itemUpgrade", nil, {})
            local selected
            local function api(name, fn) def("C_ItemUpgrade." .. name, fn) end
            local function current() return live(selected) end
            local function levels(it) return it and it.upgrade and it.upgrade.upgradeLevelInfos or {} end
            local function valid(it)
                return it ~= nil and not it.locked and it.upgrade ~= nil and it.upgrade.itemUpgradeable ~= false and #levels(it) > 1
            end
            local function info(it)
                local r = copy(it.upgrade)
                local rows = levels(it)
                r.name, r.iconID, r.displayQuality = it.name, it.texture, it.quality
                r.itemUpgradeable = valid(it)
                r.currUpgrade = r.currUpgrade or (rows[1] or {}).upgradeLevel or 0
                r.maxUpgrade = r.maxUpgrade or r.currUpgrade + math.max(0, #rows - 1)
                r.maxItemLevel = r.maxItemLevel or (it.itemLevel or 0) + ((rows[#rows] or {}).itemLevelIncrement or 0)
                r.minItemLevel = r.minItemLevel or it.itemLevel
                r.upgradeCostTypesForSeason = r.upgradeCostTypesForSeason or {}
                for index, row in ipairs(r.upgradeLevelInfos or {}) do
                    row.upgradeLevel = row.upgradeLevel or r.currUpgrade + index - 1
                    row.currencyCostsToUpgrade, row.itemCostsToUpgrade = row.currencyCostsToUpgrade or {}, row.itemCostsToUpgrade or {}
                    row.levelStats, row.itemLevelIncrement = row.levelStats or {}, row.itemLevelIncrement or 0
                    row.displayQuality = row.displayQuality or it.quality
                    row.effects, row.pvpItemLevel = nil, nil
                end
                return r
            end
            def("C_Item.GetItemUpgradeInfo", function(x)
                local it = itemMetadata(x)
                if type(it) ~= "table" or not it.upgrade then return nil end
                local u = info(it)
                return { currentLevel = u.currUpgrade, maxLevel = u.maxUpgrade, maxItemLevel = u.maxItemLevel,
                    trackString = u.trackString, trackStringID = u.trackStringID }
            end)
            function st.character.tooltip.SetUpgradeItem() return st.character.tooltip.item(current() or S.transmog.upgradeItem) end
            api("CanUpgradeItem", function(loc) return valid(itemAt(loc)) end)
            local function selectItem(row, cursor)
                if not row or not valid(row.item) then return end
                selected = row
                if cursor then release(row) end
                fire("ITEM_UPGRADE_MASTER_SET_ITEM")
            end
            api("SetItemUpgradeFromCursorItem", function() selectItem(cursorItem(), true) end)
            api("SetItemUpgradeFromLocation", function(loc)
                local it, kind, a, b = itemAt(loc)
                if it then
                    local location = kind == "bag" and { bagID = a, slotIndex = b } or { equipmentSlotIndex = a }
                    selectItem({ item = it, location = location })
                end
            end)
            local function clear()
                if selected then selected = nil; fire("ITEM_UPGRADE_MASTER_UPDATE") end
            end
            api("ClearItemUpgrade", clear)
            api("CloseItemUpgrade", clear)
            api("GetItemHyperlink", function() local it = current(); if it then return it.link end end)
            api("GetItemUpgradeItemInfo", function() local it = current(); if it then return info(it) end end)
            api("IsItemBound", function() return (current() or {}).bound == true end)
            api("GetItemUpgradeCurrentLevel", function()
                local it = current()
                if it then return it.itemLevel, it.upgrade.isPvpItemLevel == true end
            end)
            api("GetItemUpgradePvpItemLevelDeltaValues", function(n)
                local rows = levels(current())
                if rows[1] and rows[1].pvpItemLevel and rows[(n or 1) + 1] then
                    return rows[1].pvpItemLevel, rows[(n or 1) + 1].pvpItemLevel
                end
            end)
            local function effects(n) return (levels(current())[(n or 1) + 1] or {}).effects or {} end
            api("GetNumItemUpgradeEffects", function() return #effects(0) end)
            api("GetItemUpgradeEffect", function(i, n)
                if effects(0)[i] and effects(n)[i] then return effects(0)[i], effects(n)[i] end
            end)
            local function slot(x)
                local it = itemMetadata(x)
                if type(it) == "table" and it.upgrade and it.upgrade.highWatermarkSlot then return it.upgrade.highWatermarkSlot end
            end
            local function watermark(id)
                local w = (S.itemUpgrade.watermarks or {})[id]
                if w then return w.character, w.account end
            end
            api("GetHighWatermarkSlotForItem", slot)
            api("GetHighWatermarkForSlot", watermark)
            api("GetHighWatermarkForItem", function(x) return watermark(slot(x)) end)
            local function pay(it, n)
                local money, currency, items, bags = 0, {}, {}, {}
                for i = 2, n + 1 do
                    local row = levels(it)[i]
                    if row.failureMessage or (row.moneyCost or 0) < 0 then return false end
                    money = money + (row.moneyCost or 0)
                    for _, cost in ipairs(row.currencyCostsToUpgrade or {}) do
                        if cost.cost < 0 then return false end
                        currency[cost.currencyID] = (currency[cost.currencyID] or 0) + cost.cost
                    end
                    for _, cost in ipairs(row.itemCostsToUpgrade or {}) do
                        if cost.cost < 0 then return false end
                        items[cost.itemID] = (items[cost.itemID] or 0) + cost.cost
                    end
                end
                local c, charges = C(), {}
                if money > (c.money or 0) then return false end
                for _, r in ipairs(c.currencies.list or {}) do
                    local amount = currency[r.id]
                    if amount and amount <= (r.count or 0) then charges[r], currency[r.id] = amount, nil end
                end
                if next(currency) then return false end
                for bag, data in pairs(c.bags) do
                    for i, item in pairs(data.slots) do
                        local loc = { bagID = bag, slotIndex = i }
                        if items[item.id] and item ~= it and not d["C_Item.IsLocked"](loc) then
                            local quantity = math.min(items[item.id], item.count)
                            bags[#bags + 1] = { item = item, location = loc, quantity = quantity }
                            items[item.id] = items[item.id] - quantity
                            if items[item.id] == 0 then items[item.id] = nil end
                        end
                    end
                end
                if next(items) then return false end
                if money > 0 then c.money = c.money - money; fire("PLAYER_MONEY") end
                for row, amount in pairs(charges) do row.count = row.count - amount; fire("CURRENCY_DISPLAY_UPDATE", row.id, row.count) end
                for _, row in ipairs(bags) do consume(row, row.quantity) end
                return true
            end
            api("UpgradeItem", function(n)
                local it = current()
                n = n or 1
                if not valid(it) or type(n) ~= "number" or n % 1 ~= 0 or n < 1 or n >= #levels(it) or not pay(it, n) then
                    fire("ITEM_UPGRADE_FAILED")
                    return
                end
                local u, rows = it.upgrade, levels(it)
                local rank = info(it).currUpgrade
                for _ = 1, n do table.remove(rows, 1) end
                local delta = rows[1].itemLevelIncrement or 0
                it.itemLevel, it.quality = (it.itemLevel or 0) + delta, rows[1].displayQuality or it.quality
                u.currUpgrade = rows[1].upgradeLevel or rank + n
                for _, r in ipairs(rows) do r.itemLevelIncrement = (r.itemLevelIncrement or 0) - delta end
                local mark = (S.itemUpgrade.watermarks or {})[u.highWatermarkSlot]
                if mark then
                    mark.character = math.max(mark.character or 0, it.itemLevel)
                    mark.account = math.max(mark.account or 0, it.itemLevel)
                end
                fire("ITEM_UPGRADE_MASTER_UPDATE")
            end)
        end
        def("C_Reforge.SetReforgeFromCursorItem", function()
            local row = cursorItem()
            if not row or not row.item.reforge then return end
            reforge = row
            release(row)
            fire("FORGE_MASTER_SET_ITEM", row.item.id)
        end)
        def("C_Reforge.GetReforgeItemInfo", function()
            local it = live(reforge)
            if not it then return end
            local r = it.reforge
            return r.index or 0, it.id, it.name, it.quality, r.soulbound or "", r.cost or 0
        end)
        if client == "era" then
            -- ReforgeDocumentation describes the lists and option tuple.
            -- Read explicit values from the selected item without changing it.
            local function reforgeRows(field)
                local item = live(reforge)
                local data = item and item.reforge
                local rows = type(data) == "table" and data[field]
                return type(rows) == "table" and rows or {}
            end
            def("C_Reforge.GetReforgeItemStats", function() return copy(reforgeRows("stats")) end)
            def("C_Reforge.GetSourceReforgeStats", function() return copy(reforgeRows("sources")) end)
            def("C_Reforge.GetNumReforgeOptions", function() return #reforgeRows("options") end)
            local function reforgeOption(index)
                if type(index) ~= "number" then return end
                for _, row in ipairs(reforgeRows("options")) do
                    if type(row) == "table" and row.reforgeID == index then return row end
                end
            end
            def("C_Reforge.GetReforgeOptionInfo", function(index)
                local row = reforgeOption(index)
                if row then
                    return row.srcStatName, row.srcStat, row.srcStatReduction, row.dstStatName, row.dstStat, row.dstStatAddition
                end
            end)
            def("C_Reforge.GetDestinationReforgeStats", function(srcStat, srcStatValue)
                local result = {}
                if type(srcStat) ~= "number" or type(srcStatValue) ~= "number" then return result end
                for _, row in ipairs(reforgeRows("options")) do
                    if type(row) == "table" and row.srcStat == srcStat and row.srcStatReduction == srcStatValue then
                        result[#result + 1] = { name = row.dstStatName, stat = row.dstStat,
                            statAddition = row.dstStatAddition, reforgeID = row.reforgeID }
                    end
                end
                return result
            end)
            -- The Classic frame uses -1 for restore and an explicit option ID for reforge.
            def("C_Reforge.ReforgeItem", function(index)
                local item = live(reforge)
                local data = item and item.reforge
                if type(data) ~= "table" then return end
                if (index == -1 and nonnegativeInteger(data.index)) or (nonnegativeInteger(index) and reforgeOption(index)) then
                    S.reforgeRequest = { optionID = index, itemGUID = _G.C_Item.GetItemGUID(reforge.location) }
                end
            end)
        end
        def("C_Reforge.CloseReforge", function()
            if reforge then reforge = nil; fire("FORGE_MASTER_CLOSED") end
        end)
        -- Blizzard_ScrappingMachineUI.lua creates a 3 by 3 grid numbered 0..8.
        local machine = {}
        capi.areas.scrappingMachine = function(v)
            if v == false then v = {} end
            assert(type(v) == "table" and (v.name == nil or type(v.name) == "string")
                and (v.spellID == nil or nonnegativeInteger(v.spellID)), "scrappingMachine needs a name or spellID")
            machine = copy(v)
            return {}
        end
        def("C_ScrappingMachineUI.GetScrapSpellID", function() return machine.spellID or 0 end)
        def("C_ScrappingMachineUI.GetScrappingMachineName", function() return machine.name end)
        def("C_ScrappingMachineUI.DropPendingScrapItemFromCursor", function(index)
            if type(index) ~= "number" or index % 1 ~= 0 or index < 0 or index > 8 or live(scrap[index]) then return end
            local row = cursorItem()
            if not row or not row.location.bagID or not row.item.scrappable then return end
            for _, other in pairs(scrap) do if live(other) == row.item then return end end
            scrap[index] = row
            release(row)
            fire("SCRAPPING_MACHINE_ITEM_ADDED", index)
            event("SCRAPPING_MACHINE_PENDING_ITEM_CHANGED")
        end)
        def("C_ScrappingMachineUI.GetCurrentPendingScrapItemLocationByIndex", function(index)
            local row = scrap[index]
            if live(row) then return _G.ItemLocation:CreateFromBagAndSlot(row.location.bagID, row.location.slotIndex) end
        end)
        local function hasScrappableItems()
            for _, row in pairs(scrap) do if live(row) then return true end end
            return false
        end
        def("C_ScrappingMachineUI.HasScrappableItems", hasScrappableItems)
        local function recordScrappingRequest(kind)
            if hasScrappableItems()
                and _G.C_PlayerInteractionManager.IsValidNPCInteraction(_G.Enum.PlayerInteractionType.ScrappingMachine) then
                S.scrappingMachineRequest = kind
            end
        end
        -- The button starts a request and the spell completion requests removal of the current item.
        def("C_ScrappingMachineUI.ScrapItems", function() recordScrappingRequest("scrap") end)
        def("C_ScrappingMachineUI.RemoveCurrentScrappingItem", function()
            recordScrappingRequest("removeCurrent")
        end)
        local function remove(index)
            if not scrap[index] then return false end
            scrap[index] = nil
            fire("SCRAPPING_MACHINE_ITEM_REMOVED", index)
            return true
        end
        def("C_ScrappingMachineUI.RemoveItemToScrap", function(index)
            if remove(index) then event("SCRAPPING_MACHINE_PENDING_ITEM_CHANGED") end
        end)
        local function removeItems(onlyStale)
            local changed = false
            for index = 0, 8 do
                if not onlyStale or not live(scrap[index]) then changed = remove(index) or changed end
            end
            if changed then event("SCRAPPING_MACHINE_PENDING_ITEM_CHANGED") end
        end
        def("C_ScrappingMachineUI.RemoveAllScrapItems", function() removeItems(false) end)
        def("C_ScrappingMachineUI.ValidateScrappingList", function() removeItems(true) end)
        def("C_ScrappingMachineUI.CloseScrappingMachine", function()
            removeItems(false)
            _G.C_PlayerInteractionManager.ClearInteraction(_G.Enum.PlayerInteractionType.ScrappingMachine)
        end)
    end
    -- SlashCommands.lua: /equip accepts an item, /equipslot also sets
    -- the destination. Swap whole instances and leave the cursor alone.
    local equipmentDestination
    do
        local destinations = { HEAD = 1, NECK = 2, SHOULDER = 3, BODY = 4, CHEST = 5, ROBE = 5, WAIST = 6, LEGS = 7, FEET = 8,
            WRIST = 9, HAND = 10, FINGER = 11, TRINKET = 13, CLOAK = 15, WEAPON = 16, WEAPONMAINHAND = 16, ["2HWEAPON"] = 16,
            WEAPONOFFHAND = 17, SHIELD = 17, HOLDABLE = 17, RANGED = 18, RANGEDRIGHT = 18, THROWN = 18, RELIC = 18, TABARD = 19 }
        function st.character.tooltip.compare(it)
            if not it then return end
            local c, slots = C(), {}
            local id = it.id or itemId(it.link)
            local token = it.equipLoc or (id and select(4, _G.C_Item.GetItemInfoInstant(id)))
            local kind = token and token:match("^INVTYPE_(.+)")
            local first = destinations[kind]
            if not first then return end
            local dual = kind == "FINGER" or kind == "TRINKET" or kind == "2HWEAPON" or kind == "WEAPON" and c.player.dualWield
            for slot = first, first + (dual and 1 or 0) do
                if c.equipment[slot] and slot ~= it.slot then slots[#slots + 1] = slot end
            end
            return slots
        end
        local function destination(c, it, dst)
            if not it or it.locked then return end
            local token = it.equipLoc or select(4, _G.C_Item.GetItemInfoInstant(it.id))
            local kind = token and token:match("^INVTYPE_(.+)")
            local first = destinations[kind]
            if not first then return end
            local dual = kind == "FINGER" or kind == "TRINKET" or kind == "WEAPON" and c.player.dualWield
            local target = dst or (dual and c.equipment[first] and not c.equipment[first + 1] and first + 1 or first)
            if target ~= first and not (dual and target == first + 1) then return end
            if c.equipment[target] and c.equipment[target].locked or kind == "2HWEAPON" and c.equipment[17] then return end
            if target == 17 and c.equipment[16] and c.equipment[16].equipLoc == "INVTYPE_2HWEAPON" then return end
            return target
        end
        equipmentDestination = destination
        -- EquipmentFlyout removes the current slot itself. TutorialServices
        -- reads links by packed player and bag location (Constants.lua).
        def("GetInventoryItemsForSlot", function(dst, items)
            local c = C()
            for slot, it in pairs(c.equipment) do
                if slot == dst or destination(c, it, dst) then items[ITEM_INVENTORY_LOCATION_PLAYER + slot] = it.link end
            end
            for bag = 0, 4 do
                if c.bags[bag] then
                    local base = ITEM_INVENTORY_LOCATION_PLAYER + ITEM_INVENTORY_LOCATION_BAGS + bit.lshift(bag, ITEM_INVENTORY_BAG_BIT_OFFSET)
                    for slot, it in pairs(c.bags[bag].slots) do
                        if destination(c, it, dst) then items[base + slot] = it.link end
                    end
                end
            end
        end)
        local function equip(c, bag, slot, target)
            local slots = c.bags[bag].slots
            slots[slot], c.equipment[target] = c.equipment[target], slots[slot]
            fire("PLAYER_EQUIPMENT_CHANGED", target, false)
            fire("UNIT_INVENTORY_CHANGED", "player")
            fire("BAG_UPDATE", bag)
            fire("BAG_UPDATE_DELAYED")
        end
        -- PaperDollFrame and EquipmentManager check the destination before a
        -- drop. The source remains intact until the cursor is committed.
        local function cursorTarget(dst)
            local c = C()
            local cur = c.cursor
            local from = cur and cur.type == "item" and cur.from
            if not from or cur.split or not (from.bag or from.equip) then return end
            if from.equip and from.equip > 19 then return end
            local it = st.character.cursorSource(cur, false)
            local target = destination(c, it, dst)
            if target and from.equip and c.equipment[target] and not destination(c, c.equipment[target], from.equip) then return end
            return target
        end
        def("CursorCanGoInSlot", function(slot) return cursorTarget(slot) ~= nil end)
        def("C_PaperDollInfo.CursorCanGoInSlot", d.CursorCanGoInSlot)
        def("C_PaperDollInfo.CanAutoEquipCursorItem", function() return cursorTarget() ~= nil end)
        local function drop(dst)
            local c, target = C(), cursorTarget(dst)
            if not target then return end
            local from = c.cursor.from
            c.cursor = nil
            if from.bag then
                S.locked[key("bag", from.bag, from.slot)] = nil
                equip(c, from.bag, from.slot, target)
            elseif from.equip ~= target then
                c.equipment[from.equip], c.equipment[target] = c.equipment[target], c.equipment[from.equip]
                fire("PLAYER_EQUIPMENT_CHANGED", from.equip, false)
                fire("PLAYER_EQUIPMENT_CHANGED", target, false)
                fire("UNIT_INVENTORY_CHANGED", "player")
            end
            fire("CURSOR_CHANGED", true, 0, 1, 0)
        end
        def("EquipCursorItem", drop)
        def("AutoEquipCursorItem", function() drop() end)
        def("IsInventoryItemLocked", function(slot)
            local c = C()
            local from = c.cursor and c.cursor.from
            local bag = slot > 19 and c.bags[slot - 19]
            local it = bag and bag.item or c.equipment[slot]
            return it and (it.locked == true or from and from.equip == slot) or false
        end)
        def("PickupInventoryItem", function(slot)
            local c = C()
            if c.cursor then
                if c.cursor.from and c.cursor.from.equip == slot then _G.ClearCursor() else drop(slot) end
                return
            end
            local bag = slot > 19 and c.bags[slot - 19]
            local it = bag and bag.item or c.equipment[slot]
            if not it or it.locked then return end
            takeItem(c, it.id)
            c.cursor.from, c.cursor.link = { equip = slot }, it.link
            fire("ITEM_LOCK_CHANGED", slot)
        end)
        def("PickupBagFromSlot", function(slot) if slot > 19 then d.PickupInventoryItem(slot) end end)
        -- GameDialogDefs confirms or cancels the pending destination by slot.
        -- Keep the exact bag instance so a later replacement cannot be bound.
        local pendingEquip
        def("CancelPendingEquip", function(target)
            if pendingEquip and pendingEquip.target == target then pendingEquip = nil end
        end)
        def("EquipPendingItem", function(target)
            local p = pendingEquip
            if not p or p.target ~= target then return end
            pendingEquip = nil
            local c = C()
            local bag = c.bags[p.bag]
            if c.cursor or not bag or bag.slots[p.slot] ~= p.item or destination(c, p.item, target) ~= target then return end
            p.item.bound = true
            if p.event == "EQUIP_BIND_REFUNDABLE_CONFIRM" then p.item.purchase = nil end
            if p.event == "EQUIP_BIND_TRADEABLE_CONFIRM" then p.item.tradeable = false end
            equip(c, p.bag, p.slot, target)
        end)
        def("C_Item.EquipItemByName", function(x, dst)
            local c, id = C(), itemId(x)
            if not x or c.cursor then return end
            local exact = type(x) == "string" and x:find("item:%d+:")
            for bag = 0, 4 do
                local b = c.bags[bag]
                for slot = 1, b and b.size or 0 do
                    local it = b.slots[slot]
                    if it and not it.locked and (it.link == x or it.name == x or not exact and it.id == id) then
                        local target = destination(c, it, dst)
                        if target then
                            local event
                            if it.purchase and d["C_Item.CanBeRefunded"]({ bagID = bag, slotIndex = slot }) then
                                event = "EQUIP_BIND_REFUNDABLE_CONFIRM"
                            elseif it.bound and it.tradeable then
                                event = "EQUIP_BIND_TRADEABLE_CONFIRM"
                            elseif it.bindType == _G.Enum.ItemBind.OnEquip and not it.bound then
                                event = "EQUIP_BIND_CONFIRM"
                            end
                            if event then
                                pendingEquip = { item = it, bag = bag, slot = slot, target = target, event = event }
                                if client == "forever" then
                                    fire(event, target, _G.ItemLocation:CreateFromBagAndSlot(bag, slot))
                                else
                                    fire(event, target)
                                end
                            else
                                equip(c, bag, slot, target)
                            end
                        end
                        return
                    end
                end
            end
        end)
    end
    local function pickup(id)
        local c = C()
        if c and id then takeItem(c, id) end
    end
    def("C_Item.PickupItem", function(x) pickup(itemId(x)) end)
    def("PickupItem", d["C_Item.PickupItem"])
    def("C_Item.UseItemByName", function(x, target) S.used[#S.used + 1] = { id = itemId(x), name = type(x) == "string" and x or nil, target = target } end)
    def("UseItemByName", d["C_Item.UseItemByName"])
    def("UseInventoryItem", function(slot, target)
        local c = C()
        local item = c and c.equipment[slot]
        if item then S.used[#S.used + 1] = { slot = slot, id = item.id, target = target } end
    end)
    def("IsEquippableItem", function(x) return _G.C_Item.IsEquippableItem(x) end)
    def("IsEquippedItem", function(x) return _G.C_Item.IsEquippedItem(x) end)
    -- Wiki: API C_Item.GetItemGem: the gem ids sit after the enchant in the link; the name comes from the item data.
    local function gemID(link, index)
        index = tonumber(index) or 1
        if index < 1 or index > 4 then return nil end
        local f = {}
        local data = tostring(link):match("item:([^|]*)")
        if not data then return end
        for v in data:gmatch("([^:]*):?") do f[#f + 1] = v end
        local gem = tonumber(f[2 + index])
        return gem and gem > 0 and gem or nil
    end
    def("C_Container.GetContainerItemGems", function(bag, slot)
        local it, gems = itemAt({ bagID = bag, slotIndex = slot }), {}
        if it then
            for i = 1, 4 do
                local g = (it.gems or {})[i]
                local id = (type(g) == "table" and g.id or g) or gemID(it.link, i)
                if id and id > 0 then gems[i] = id end
            end
        end
        return gems
    end)
    def("C_Item.GetItemGemID", function(link, index)
        local gem = gemID(link, index)
        if gem then return gem end
    end)
    def("C_Item.GetItemGem", function(link, index)
        local gem = gemID(link, index)
        if not gem then return nil end
        local info = capi.item(gem)
        return info and info[1] or nil, ("item:%d"):format(gem)
    end)
    def("GetItemGem", function(...) return _G.C_Item.GetItemGem(...) end)
    -- Measured (CTProbe v20/v21, gap I10, issue #462): a put-down of the item on the cursor fires CURSOR_CHANGED(true, 0, 1, 0), ITEM_LOCK_CHANGED and ITEM_UNLOCKED of the
    -- target slot, with no unlock event for the source slot. On both Era 1.15.9 and Forever 1.60.1, dropping into an empty other slot fires CURSOR_CHANGED first,
    -- while putting back into the same slot fires CURSOR_CHANGED last. A put-down on a full other slot (a swap) is unmeasured (gap I10): the fake keeps the old behaviour, the pick-up replaces the cursor.
    local function putDown(c, bag, slot)
        local cur = c.cursor
        local from = cur.from
        local bg = c.bags[bag]
        if from and bag > 0 and from.equip == bag + 19 then return end
        local sameSlot = from and from.bag == bag and from.slot == slot
        if from then
            local item = st.character.cursorSource(cur, not sameSlot)
            if not item then return end
            if not sameSlot then bg.slots[slot] = item end
        else
            bg.slots[slot] = { id = cur.id, count = cur.count, link = cur.link }
        end
        if from and from.guildTab then fire("GUILDBANKBAGSLOTS_CHANGED")
        elseif from and from.equip then
            fire("PLAYER_EQUIPMENT_CHANGED", from.equip, false)
            fire("UNIT_INVENTORY_CHANGED", "player")
            fire("BAG_UPDATE", bag)
            fire("BAG_UPDATE_DELAYED")
        elseif from then S.locked[key("bag", from.bag, from.slot)] = nil end
        S.locked[key("bag", bag, slot)] = nil
        c.cursor = nil
        if not sameSlot then fire("CURSOR_CHANGED", true, 0, 1, 0) end
        fire("ITEM_LOCK_CHANGED", bag, slot)
        fire("ITEM_UNLOCKED", bag, slot)
        if sameSlot then fire("CURSOR_CHANGED", true, 0, 1, 0)
        else
            if from and from.bag == _G.BANK_CONTAINER then fire("PLAYERBANKSLOTS_CHANGED", from.slot) end
            if bag == _G.BANK_CONTAINER then fire("PLAYERBANKSLOTS_CHANGED", slot) end
        end
    end
    def("C_Container.PickupContainerItem", function(bag, slot)
        local c = C()
        local bg = c and c.bags[bag]
        local it = bg and bg.slots[slot]
        if it and it.locked then return end
        if c and c.cursor and c.cursor.type == "merchant" then st.character.dropMerchant(bag, slot); return end
        if c and bg and c.cursor and c.cursor.type == "item" then
            local from = c.cursor.from
            local inRange = type(slot) == "number" and slot >= 1 and slot <= (tonumber(bg.size) or math.huge) -- as the bag was built (ctx.character bags)
            if (not it and inRange) or (from and from.bag == bag and from.slot == slot) then putDown(c, bag, slot); return end
            if not it then return end
        end
        if it then
            S.locked[key("bag", bag, slot)] = true; takeItem(c, it.id); c.cursor.from = { bag = bag, slot = slot }; c.cursor.link = it.link
            fire("ITEM_LOCK_CHANGED", bag, slot); fire("ITEM_LOCKED", bag, slot)
        end
    end)
    def("C_Container.SplitContainerItem", function(bag, slot, amount)
        local c = C()
        local bg = c and c.bags[bag]
        local it = bg and bg.slots[slot]
        if not it or it.locked or c.cursor or type(amount) ~= "number" or amount % 1 ~= 0 or amount <= 0 or amount > it.count then return end
        d["C_Container.PickupContainerItem"](bag, slot)
        c.cursor.split, c.cursor.count = amount, amount
    end)
    -- Blizzard_GuildBankUI: pickup and split use the active tab and a 1-based slot.
    -- Keep the stack in place until a successful drop, including into a container.
    do
        local function tabAt(i)
            if S.flags.guildBankEnabled == false then return end
            local c = C()
            local bank = c and c.guild and c.guild.bank
            local t = bank and bank.tabs and bank.tabs[i]
            if t and t.canView ~= false then return t end
        end
        def("QueryGuildBankTab", function(tab) if tabAt(tab) then fire("GUILDBANKBAGSLOTS_CHANGED") end end)
        local function pickupGuild(tab, slot, split)
            local t = tabAt(tab)
            if not t or type(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > 98 then return end
            local c = C()
            local cur, it = c.cursor, t.slots and t.slots[slot]
            if cur then
                local from = cur.from
                if split or cur.type ~= "item" or not from then return end
                if from.guildTab == tab and from.slot == slot then c.cursor = nil; fire("CURSOR_CHANGED"); return end
                if it or t.canDeposit == false then return end
                local src = st.character.cursorSource(cur, false)
                if not src or src.bound or src.locked then return end
                t.slots = t.slots or {}
                t.slots[slot] = st.character.cursorSource(cur, true, tab)
                if from.bag then
                    S.locked[key("bag", from.bag, from.slot)] = nil
                    fire("BAG_UPDATE", from.bag); fire("BAG_UPDATE_DELAYED")
                end
                c.cursor = nil
                fire("CURSOR_CHANGED")
                fire("GUILDBANKBAGSLOTS_CHANGED")
            elseif it and t.remainingWithdrawals ~= 0 then
                if type(it) == "number" then it = { id = it } end
                if it.locked or (split and (split <= 0 or split % 1 ~= 0 or split > (it.count or 1))) then return end
                takeItem(c, it.id)
                c.cursor.from, c.cursor.split = { guildTab = tab, slot = slot }, split
            end
        end
        def("PickupGuildBankItem", function(tab, slot) pickupGuild(tab, slot) end)
        def("SplitGuildBankItem", function(tab, slot, n) if type(n) == "number" then pickupGuild(tab, slot, n) end end)
    end
    -- SecureTemplates drops an item only when the cursor holds one. Record the
    -- request, leaving trade acceptance and any inventory transfer to the fixture.
    def("C_Item.DropItemOnUnit", function(unit)
        local c, exists = C(), global("UnitExists")
        local cur = c and c.cursor
        if not cur or cur.type ~= "item" or not exists or not exists(unit) then return end
        local from = cur.from or {}
        if cur.from and not st.character.cursorSource(cur, false) then return end
        S.used[#S.used + 1] = { id = cur.id, bag = from.bag, slot = from.slot, unit = unit }
        if from.bag then S.locked[key("bag", from.bag, from.slot)] = nil end
        c.cursor = nil
        fire("CURSOR_CHANGED")
    end)
    def("DropItemOnUnit", d["C_Item.DropItemOnUnit"])

    -- ItemTextFrame reads a one-based page after ITEM_TEXT_READY. A new snapshot
    -- replaces the open book. Navigation never wraps beyond the supplied pages.
    do
        local function close()
            if S.itemText then S.itemText = nil; fire("ITEM_TEXT_CLOSED") end
        end
        capi.areas.itemText = function(v)
            if v == false then close(); return {} end
            if type(v) ~= "table" or type(v.pages) ~= "table" or not v.pages[v.page or 1] then
                error("itemText needs a pages list and a valid starting page", 0)
            end
            local delay = v.translationDelay
            if delay ~= nil and (type(delay) ~= "number" or not (delay >= 0 and delay < math.huge)) then
                error("itemText.translationDelay needs finite nonnegative seconds", 0)
            end
            local text = copy(v)
            text.page = v.page or 1
            S.itemText = text
            if delay then
                _G.C_Timer.After(delay, function()
                    if S.itemText ~= text then return end
                    text.translationDelay = nil
                    event("ITEM_TEXT_READY")
                end)
                return { { "ITEM_TEXT_BEGIN", n = 1 }, { "ITEM_TEXT_TRANSLATION", delay, n = 2 } }
            end
            return { { "ITEM_TEXT_BEGIN", n = 1 }, { "ITEM_TEXT_READY", n = 1 } }
        end
        local function turn(delta)
            local t = S.itemText
            if not t or t.translationDelay or not t.pages[t.page + delta] then return end
            t.page = t.page + delta
            fire("ITEM_TEXT_READY")
        end
        def("ItemTextGetItem", function() return S.itemText and S.itemText.title or "" end)
        def("ItemTextGetCreator", function() return S.itemText and S.itemText.creator end)
        def("ItemTextGetMaterial", function() return S.itemText and S.itemText.material end)
        def("ItemTextGetPage", function() return S.itemText and S.itemText.page or 0 end)
        def("ItemTextGetText", function() local t = S.itemText; return t and t.pages[t.page] or "" end)
        def("ItemTextIsFullPage", function() return S.itemText ~= nil and S.itemText.fullPage == true end)
        def("ItemTextHasNextPage", function() local t = S.itemText; return t ~= nil and t.page < #t.pages end)
        def("ItemTextNextPage", function() turn(1) end)
        def("ItemTextPrevPage", function() turn(-1) end)
        def("CloseItemText", close)
    end

    -- GameDialogDefs and ItemDocumentation pair each prompt with a specific
    -- confirmation. Keep the item reference private so a replacement cannot be
    -- confirmed by a delayed response, even if the slot and item ID are unchanged.
    local prompt
    do
        local pending
        local replies = { ACTION_WILL_BIND_ITEM = "ActionBindsItem", BIND_ENCHANT = "BindEnchant",
            USE_BIND_CONFIRM = "ConfirmBindOnUse", USE_NO_REFUND_CONFIRM = "ConfirmNoRefundOnUse",
            CONFIRM_BEFORE_USE = "ConfirmOnUse", REPLACE_ENCHANT = "ReplaceEnchant",
            TRADE_REPLACE_ENCHANT = "ReplaceTradeEnchant", REPLACE_TRADESKILL_ENCHANT = "ReplaceTradeskillEnchant",
            END_BOUND_TRADEABLE = "EndBoundTradeable" }
        prompt = function(p, use)
            local item = itemAt(p.location)
            if not item or not replies[p.event] then error("itemPrompt needs a live location and a supported event", 0) end
            pending = { item = item, data = copy(p), use = use }
            if p.event == "END_BOUND_TRADEABLE" then return { p.event, p.reason, n = 2 } end
            if p.event:find("REPLACE", 1, true) then return { p.event, p.existing, p.replacement, n = 3 } end
            return { p.event, n = 1 }
        end
        capi.areas.itemPrompt = function(v)
            if v == false then pending = nil; return {} end
            return { prompt(v) }
        end
        local function confirm(event, reason)
            if not pending or pending.data.event ~= event or pending.data.reason ~= reason then return end
            local item, p, use = pending.item, pending.data, pending.use
            pending = nil
            if itemAt(p.location) ~= item or item.locked then return end
            if event == "USE_BIND_CONFIRM" or event == "ACTION_WILL_BIND_ITEM" or event == "BIND_ENCHANT" then item.bound = true end
            if event == "END_BOUND_TRADEABLE" then item.tradeable = false end
            if event == "USE_NO_REFUND_CONFIRM" then item.purchase = nil end
            if p.enchantID then item.enchantID = p.enchantID end
            if use then S.used[#S.used + 1] = use end
        end
        for event, method in pairs(replies) do
            def("C_Item." .. method, function(reason) confirm(event, reason) end)
        end
        def("ReplaceTradeEnchant", d["C_Item.ReplaceTradeEnchant"])
        def("C_Item.EndRefund", function(reason)
            if type(reason) == "number" then confirm("USE_NO_REFUND_CONFIRM", reason) end
        end)
    end

    -- MerchantFrame.lua and ContainerFrame.lua: individual sales and Sell All use the same buyback history.
    do
        local tradeTimerSale
        local function hasTradeTimer(item)
            return item.bound == true and item.tradeable == true
        end
        local function sellable(c, bag, slot, item, cursor)
            local held = c.cursor and c.cursor.from
            return bag >= 0 and bag <= 4 and item and not item.locked and (tonumber(item.sellPrice) or 0) > 0
                and (cursor or not (held and held.bag == bag and held.slot == slot))
        end
        def("C_Container.ShowContainerSellCursor", function(bag, slot)
            local c = C()
            local it = itemAt({ bagID = bag, slotIndex = slot })
            c.cursorShape = sellable(c, bag, slot, it) and "SELL_CURSOR" or nil
        end)
        local function included(bag)
            if bag == 0 then return not S.backpackSellJunkDisabled end
            return not global("C_Container.GetBagSlotFlag")(bag, _G.Enum.BagSlotFlags.ExcludeJunkSell)
        end
        local function sell(c, bag, slot, item, junk, cursor, endTradeTimer)
            local merchant = c.merchant
            local function commit()
                local b = c.bags[bag]
                if C() ~= c or c.merchant ~= merchant or not b or b.slots[slot] ~= item or not sellable(c, bag, slot, item, cursor) then return end
                if cursor and (c.cursor ~= cursor or cursor.id ~= item.id) then return end
                if junk and (item.quality ~= 0 or not included(bag)) then return end
                local sold = cursor and st.character.cursorSource(cursor, true) or nil
                if cursor and not sold then return end
                if not cursor then b.slots[slot] = nil; sold = item end
                if endTradeTimer then sold.tradeable = false end
                local gain = sold.sellPrice * sold.count
                merchant.buyback = merchant.buyback or {}
                local rows = merchant.buyback
                rows[#rows + 1] = { item = sold, price = gain }
                if #rows > (_G.BUYBACK_ITEMS_PER_PAGE or 12) then table.remove(rows, 1) end
                c.money = c.money + gain
                if cursor then global("ClearCursor")() end
                fire("PLAYER_MONEY")
                fire("BAG_UPDATE", bag)
                fire("BAG_UPDATE_DELAYED")
                fire("MERCHANT_UPDATE")
            end
            if st.delayedServer and st.serverQueue then st.serverQueue[#st.serverQueue + 1] = commit else commit() end
        end
        def("SellCursorItem", function()
            local c = C()
            local cursor = c and c.merchant and c.cursor
            local from = cursor and cursor.type == "item" and cursor.from
            local pending = tradeTimerSale
            if not from or not from.bag or from.equip then return end
            local item = st.character.cursorSource(cursor, false)
            if not sellable(c, from.bag, from.slot, item, cursor) then return end
            local endTradeTimer = hasTradeTimer(item)
            if endTradeTimer then
                if not (pending and pending.cursor == cursor and pending.item == item and pending.merchant == c.merchant) then
                    tradeTimerSale = { cursor = cursor, item = item, merchant = c.merchant }
                    fire("MERCHANT_CONFIRM_TRADE_TIMER_REMOVAL", global("C_Container.GetContainerItemLink")(from.bag, from.slot))
                    return
                end
                if pending.accepted then return end
                pending.accepted = true
            else
                tradeTimerSale = nil
            end
            sell(c, from.bag, from.slot, item, false, cursor, endTradeTimer)
        end)
        def("C_Container.UseContainerItem", function(bag, slot, unit)
            local c = C()
            local bg = c and c.bags[bag]
            local it = bg and bg.slots[slot]
            if not it then return end
            local use = { bag = bag, slot = slot, id = it.id, unit = unit }
            if it.confirmEvent and not c.merchant then
                local event = prompt({ event = it.confirmEvent, location = { bagID = bag, slotIndex = slot } }, use)
                fire(unpack(event, 1, event.n))
                return
            end
            S.used[#S.used + 1] = use
            if c.merchant then
                if not sellable(c, bag, slot, it) then return end
                if hasTradeTimer(it) then
                    if c.cursor then return end
                    d["C_Container.PickupContainerItem"](bag, slot)
                    d.SellCursorItem()
                else
                    sell(c, bag, slot, it)
                end
            elseif it.itemText and not it.locked then
                for _, event in ipairs(capi.areas.itemText(it.itemText)) do fire(event[1]) end
            end
        end)
        local function junk(selling)
            local c, n = C(), 0
            for bag = 0, 4 do
                local b = c.bags[bag]
                if b and included(bag) then
                    for slot = 1, b.size do
                        local it = b.slots[slot]
                        if it and it.quality == 0 and not hasTradeTimer(it) and sellable(c, bag, slot, it) then
                            n = n + 1
                            if selling then sell(c, bag, slot, it, true) end
                        end
                    end
                end
            end
            return n
        end
        def("C_MerchantFrame.GetNumJunkItems", function() return junk(false) end)
        def("C_MerchantFrame.IsSellAllJunkEnabled", function() local m = C().merchant; return m ~= nil and m.sellJunk ~= false end)
        def("C_MerchantFrame.SellAllJunkItems", function() if d["C_MerchantFrame.IsSellAllJunkEnabled"]() then junk(true) end end)
    end
    -- Blizzard: the bag slots of the paper doll follow the backpack, ContainerIDToInventoryID(1) is slot 20.
    def("C_Container.ContainerIDToInventoryID", function(id) return tonumber(id) and tonumber(id) + 19 or nil end)
    for _, name in ipairs({ "InsertItemsLeftToRight", "BackpackAutosortDisabled", "BackpackSellJunkDisabled", "BankAutosortDisabled", "SortBagsRightToLeft" }) do
        local key = name:sub(1, 1):lower() .. name:sub(2)
        def("C_Container.Set" .. name, function(on) S[key] = not not on end)
        def("C_Container.Get" .. name, function() return S[key] or false end)
    end

    -- ===== action bars: the slots of ctx.character({ actionbars = ... }) =====
    local function action(slot) local c = C(); return c and c.actionbars[tonumber(slot)] or nil end
    -- SecureTemplates supplies an already resolved action slot.
    def("UseAction", function(slot, unit, button, isKeyPress)
        if action(slot) then
            S.used[#S.used + 1] = { kind = "action", slot = tonumber(slot), unit = unit, button = button, isKeyPress = isKeyPress }
        end
    end)
    -- Forever SecureTemplates.actionrelease supplies the same resolved slot as UseAction.
    if client == "forever" then
        def("ReleaseAction", function(slot, unit, button)
            if action(slot) then
                S.used[#S.used + 1] = { kind = "actionrelease", slot = tonumber(slot), unit = unit, button = button }
            end
        end)
    end
    def("C_ActionBar.HasAction", function(slot) return action(slot) ~= nil end)
    def("C_ActionBar.GetActionTexture", function(slot)
        local f = global("GetActionTexture")
        if f then return f(slot) end
    end)
    -- An empty slot answers a table with isEnabled and isActive false, and isActive is false while no cooldown runs (measured, CTProbe v19, Era 1.15.9
    -- and Forever 1.60.1, gap S1; the rest is chosen).
    def("C_ActionBar.GetActionCooldown", function(slot)
        local a = action(slot)
        if not a then return { startTime = 0, duration = 0, isEnabled = false, isActive = false, modRate = 1 } end
        local s, dur, en = 0, 0, true
        if a.type == "spell" and global("C_Spell.GetSpellCooldown") then
            local i = global("C_Spell.GetSpellCooldown")(a.id)
            if type(i) == "table" then
                local out = {}
                for k, v in pairs(i) do out[k] = v end
                if out.isActive == nil then out.isActive = (out.duration or 0) > 0 end
                return out
            end
        elseif a.type == "item" and global("C_Item.GetItemCooldown") then
            local st1, d1, e1 = global("C_Item.GetItemCooldown")(a.id)
            s, dur, en = st1 or 0, d1 or 0, e1 ~= 0 and e1 ~= false
        end
        return { startTime = s, duration = dur, isEnabled = en, isActive = dur > 0, modRate = 1 }
    end)
    def("C_ActionBar.GetActionCharges", function(slot)
        local a = action(slot)
        if a and a.charges then return { currentCharges = a.charges, maxCharges = a.maxCharges or a.charges, cooldownStartTime = 0, cooldownDuration = 0, chargeModRate = 1 } end
    end)
    -- A count above the maximum shows the replacement ("*"), a count of 2 or more shows the number, other counts show nothing.
    def("C_ActionBar.GetActionDisplayCount", function(slot, max, replacement)
        local f = global("GetActionCount")
        local n = f and f(slot) or 0
        if n > (tonumber(max) or 9999) then return replacement or "*" end
        if n > 1 then return tostring(n) end
        return ""
    end)
    def("C_ActionBar.EnableActionRangeCheck", function(slot, on) S.rangeChecks[tonumber(slot)] = on and true or nil end)
    def("C_ActionBar.IsActionInRange", function(slot)
        local a = action(slot)
        if a and S.rangeChecks[tonumber(slot)] and a.inRange ~= nil then return a.inRange end
    end)
    def("C_ActionBar.IsAssistedCombatAction", function(slot) local a = action(slot); return a ~= nil and a.assisted == true end)
    def("C_ActionBar.GetActionLossOfControlCooldownInfo", function(slot)
        local a = action(slot)
        if a then local l = a.lossOfControl or {}; return { startTime = l.startTime or 0, duration = l.duration or 0, modRate = l.modRate or 1, displayText = l.displayText or "", displayType = l.displayType or 0 } end
    end)

    -- ===== the quest log =====
    local function quests() local c = C(); return c and c.quests or {} end
    local function questById(id) for i, q in ipairs(quests()) do if id and q.id == id and not q.header then return q, i end end end
    def("C_QuestLog.GetMaxNumQuestsCanAccept", function()
        local n = rawget(_G, "MAX_QUESTLOG_QUESTS")
        return type(n) == "number" and n or (client == "era" and 20 or 40)
    end)
    def("C_QuestLog.GetQuestInfo", function(id) local q = questById(id); return q and q.title or nil end)
    def("C_QuestLog.IsFailed", function(id) local q = questById(id); return q ~= nil and q.failed == true end)
    def("C_QuestLog.IsPushableQuest", function(id) local q = questById(id); return q ~= nil and q.pushable == true end)
    local function watch(id, on)
        local q = questById(id)
        if not q then return false end
        if (q.watched == true) ~= on then q.watched = on or nil; fire("QUEST_WATCH_LIST_CHANGED", id, on) end
        return true
    end
    def("C_QuestLog.AddQuestWatch", function(id) return watch(id, true) end)
    def("C_QuestLog.RemoveQuestWatch", function(id) return watch(id, false) end)
    -- QuestUtils promotes automatic watches to manual. Keep world watches
    -- separate from ordinary watches, with the client QuestWatchConsts limits.
    do
        local function worldWatches(kind, index)
            local count, first = 0, nil
            for _, q in ipairs(quests()) do
                if q.isWorldQuest and q.worldWatchType ~= nil and (kind == nil or q.worldWatchType == kind) then
                    count, first = count + 1, first or q
                    if count == index then return count, q end
                end
            end
            return count, first
        end
        local function remove(id)
            local q = questById(id)
            if not q or q.worldWatchType == nil then return false end
            q.worldWatchType = nil
            fire("QUEST_WATCH_LIST_CHANGED", id, false)
            return true
        end
        def("C_QuestLog.RemoveWorldQuestWatch", remove)
        def("C_QuestLog.AddWorldQuestWatch", function(id, kind)
            local q = questById(id)
            if kind == nil then kind = 1 end
            if not q or not q.isWorldQuest or (kind ~= 0 and kind ~= 1) then return false end
            if q.worldWatchType == kind then return true end
            local n, first = worldWatches(kind)
            if kind == 1 and n >= 5 then return false end
            if kind == 0 and first then remove(first.id) end
            q.worldWatchType = kind
            fire("QUEST_WATCH_LIST_CHANGED", id, true)
            return true
        end)
        def("C_QuestLog.GetNumWorldQuestWatches", function() return (worldWatches()) end)
        def("C_QuestLog.GetQuestIDForWorldQuestWatchIndex", function(index)
            local n, q = worldWatches(nil, index)
            if q and n == index then return q.id end
        end)
    end
    def("C_QuestLog.GetQuestWatchType", function(id)
        local q = questById(id)
        if q and q.worldWatchType ~= nil then return q.worldWatchType end
        if q and q.watched then local e = rawget(_G, "Enum"); return type(e) == "table" and type(e.QuestWatchType) == "table" and e.QuestWatchType.Manual or 1 end
    end)
    def("C_QuestLog.GetNextWaypointText", function(id) local q = questById(id); return q and q.waypointText or nil end)
    def("C_QuestLog.GetSelectedQuest", function() local qs = quests(); return qs.selectedQuestID or 0 end)
    def("C_QuestLog.SetSelectedQuest", function(id)
        local qs = quests()
        qs.selectedQuestID, qs.selected = id, nil
        if qs.abandonID == 0 then qs.abandonID = nil end
    end)
    -- QuestLogDocumentation.lua: quest IDs except for the returned header index. Money defaults to the selected quest.
    def("C_QuestLog.GetRequiredMoney", function(id)
        local qs = quests()
        local q = questById(id or qs.selectedQuestID or (qs[qs.selected] and qs[qs.selected].id))
        return q and q.requiredMoney or 0
    end)
    def("C_QuestLog.GetHeaderIndexForQuest", function(id)
        local _, i = questById(id)
        if i then for n = i - 1, 1, -1 do if quests()[n].header then return st.character.questRow(n) end end end
        return nil
    end)
    def("C_QuestLog.GetQuestDifficultyLevel", function(id)
        local q = questById(id)
        if q then return q.difficultyLevel or q.level or _G.UnitLevel("player") end
    end)
    def("C_QuestLog.IsEliteQuest", function(id) local q = questById(id); return q ~= nil and q.elite == true end)
    def("IsQuestSequenced", function(id) local q = questById(id); return q ~= nil and q.sequenced == true end)
    -- QuestMapFrame.lua pins the selection before showing the abandon confirmation.
    def("C_QuestLog.CanAbandonQuest", function(id) local q = questById(id); return q ~= nil and q.canAbandon ~= false end)
    def("C_QuestLog.SetAbandonQuest", function()
        local qs = quests()
        qs.abandonID = qs.selectedQuestID or 0
    end)
    def("C_QuestLog.GetAbandonQuest", function()
        local q = questById(quests().abandonID)
        return q and q.id or 0
    end)
    def("C_QuestLog.GetAbandonQuestItems", function()
        local q = questById(quests().abandonID)
        if q and q.abandonItems then return copy(q.abandonItems) end
    end)
    def("C_QuestLog.AbandonQuest", function()
        local qs = quests()
        local q, i = questById(qs.abandonID or qs.selectedQuestID)
        if q and q.canAbandon ~= false then
            qs.abandonID = 0
            st.character.removeQuest(i)
            fire("QUEST_REMOVED", q.id, q.isReplayQuest == true)
            fire("QUEST_LOG_UPDATE")
        end
    end)

    -- ===== saved equipment sets =====
    local function setById(id) for i, s in ipairs(S.equipmentSets) do if s.id == id then return s, i end end end
    local function worn()
        local out, c = {}, C()
        for slot, it in pairs(c and c.equipment or {}) do if type(it) == "table" and it.id then out[slot] = it.id end end
        return out
    end
    local function nextSetId() local m = -1; for _, s in ipairs(S.equipmentSets) do if s.id > m then m = s.id end end; return m + 1 end
    def("C_EquipmentSet.GetEquipmentSetIDs", function() local o = {}; for i, s in ipairs(S.equipmentSets) do o[i] = s.id end; return o end)
    def("C_EquipmentSet.GetEquipmentSetID", function(name) for _, s in ipairs(S.equipmentSets) do if s.name == name then return s.id end end end)
    def("C_EquipmentSet.GetItemIDs", function(id) local s = setById(id); return s and copy(s.items or {}) or nil end)
    local pending = {}
    def("C_EquipmentSet.GetNumEquipmentSets", function() return #S.equipmentSets end)
    def("C_EquipmentSet.IgnoreSlotForSave", function(slot) pending[slot] = true end)
    def("C_EquipmentSet.UnignoreSlotForSave", function(slot) pending[slot] = nil end)
    def("C_EquipmentSet.IsSlotIgnoredForSave", function(slot) return pending[slot] == true end)
    def("C_EquipmentSet.ClearIgnoredSlotsForSave", function() pending = {} end)
    def("C_EquipmentSet.GetIgnoredSlots", function(id)
        local s = setById(id)
        if not s then return nil end
        local mask = {}
        for i = 1, 19 do mask[i] = s.ignored ~= nil and s.ignored[i] == true end
        return mask
    end)
    local function save(s)
        s.items, s.ignored = worn(), copy(pending)
        for slot in pairs(pending) do s.items[slot] = nil end
        fire("EQUIPMENT_SETS_CHANGED")
    end
    def("C_EquipmentSet.ModifyEquipmentSet", function(id, name, icon)
        local s = setById(id)
        if not s or type(name) ~= "string" or name == "" then return end
        s.name, s.icon = name, tonumber(icon) or icon or s.icon
        fire("EQUIPMENT_SETS_CHANGED")
    end)
    def("C_EquipmentSet.GetEquipmentSetAssignedSpec", function(id) local s = setById(id); return s and s.spec end)
    def("C_EquipmentSet.GetEquipmentSetForSpec", function(spec)
        for _, s in ipairs(S.equipmentSets) do if s.spec and s.spec == spec then return s.id end end
        return nil
    end)
    def("C_EquipmentSet.AssignSpecToEquipmentSet", function(id, spec)
        local s = setById(id)
        if not s or s.spec == spec then return end
        for _, other in ipairs(S.equipmentSets) do if other.spec == spec then other.spec = nil end end
        s.spec = spec
        fire("EQUIPMENT_SETS_CHANGED")
    end)
    def("C_EquipmentSet.UnassignEquipmentSetSpec", function(id) d["C_EquipmentSet.AssignSpecToEquipmentSet"](id, nil) end)

    -- Reserve exact matches first. Each remaining copy can fill only one slot, even for identical rings.
    -- Constants.lua and EquipmentManager_UnpackLocation define the bit layout and sentinel values.
    local function bagBase(bag)
        local offset = rawget(_G, "ITEM_INVENTORY_BANK_BAG_OFFSET") or 4
        return bag == -1 and 0x400000 or (bag > offset and 0x600000 + (bag - offset) * 256 or 0x300000 + bag * 256)
    end
    local function resolve(s, moves)
        local c, locations, waiting = C(), {}, {}
        local n, eq, inv, ignored, locked = 0, 0, 0, 0, false
        for slot = 1, 19 do
            local id = (s.items or {})[slot]
            local it = c and c.equipment[slot]
            if s.ignored and s.ignored[slot] then
                locations[slot], ignored = 1, ignored + 1
            elseif not id then locations[slot] = 0
            else
                n = n + 1
                if it and it.id == id then
                    locations[slot], eq = 0x100000 + slot, eq + 1
                    locked = locked or it.locked == true
                else
                    locations[slot] = -1
                    waiting[id] = waiting[id] or {}
                    table.insert(waiting[id], slot)
                end
            end
        end
        local function match(it, location, bag, slot)
            local slots = it and waiting[it.id]
            if not slots then return end
            local target = table.remove(slots, 1)
            locations[target] = location
            if moves then moves[target] = { item = it, bag = bag, slot = slot } end
            if #slots == 0 then waiting[it.id] = nil end
            inv = inv + 1
            locked = locked or it.locked == true or (bag ~= nil and d["C_Item.IsLocked"]({ bagID = bag, slotIndex = slot }))
        end
        if c and next(waiting) then
            for slot = 1, 19 do
                if locations[slot] ~= 0x100000 + slot then match(c.equipment[slot], 0x100000 + slot, nil, slot) end
            end
            local bags = {}
            for bag in pairs(c.bags) do if bag >= 0 then bags[#bags + 1] = bag end end
            table.sort(bags)
            if c.bags[-1] then bags[#bags + 1] = -1 end
            for _, bag in ipairs(bags) do
                local b = c.bags[bag]
                local base = bagBase(bag)
                local slots = {}
                for slot, it in pairs(b.slots) do if waiting[it.id] then slots[#slots + 1] = slot end end
                table.sort(slots)
                for _, slot in ipairs(slots) do match(b.slots[slot], base + slot, bag, slot) end
                if not next(waiting) then break end
            end
        end
        return locations, locked, n, eq, inv, ignored
    end
    def("C_Container.GetContainerItemEquipmentSetInfo", function(bag, slot)
        local names = {}
        if itemAt({ bagID = bag, slotIndex = slot }) then
            local base = bagBase(bag)
            for _, set in ipairs(S.equipmentSets) do
                for _, id in pairs(resolve(set)) do
                    if id == base + slot then names[#names + 1] = set.name; break end
                end
            end
        end
        return #names > 0, table.concat(names, ", ")
    end)
    def("C_EquipmentSet.GetItemLocations", function(id)
        local s = setById(id)
        return s and resolve(s) or nil
    end)
    def("C_EquipmentSet.EquipmentSetContainsLockedItems", function(id)
        local s = setById(id)
        if not s then return false end
        local _, locked = resolve(s)
        return locked
    end)
    def("C_EquipmentSet.GetEquipmentSetInfo", function(id)
        local s = setById(id)
        if not s then return nil end
        local _, _, n, eq, inv, ignored = resolve(s)
        return s.name, s.icon or 134400, s.id, n > 0 and eq == n, n, eq, inv, n - eq - inv, ignored
    end)
    def("C_EquipmentSet.CreateEquipmentSet", function(name, icon)
        if type(name) ~= "string" or name == "" then error("Usage: C_EquipmentSet.CreateEquipmentSet(equipmentSetName [, icon])", 2) end
        S.equipmentSets[#S.equipmentSets + 1] = { id = nextSetId(), name = name, icon = tonumber(icon) or icon }
        save(S.equipmentSets[#S.equipmentSets])
    end)
    def("C_EquipmentSet.SaveEquipmentSet", function(id, icon)
        local s = setById(id)
        if s then s.icon = tonumber(icon) or icon or s.icon; save(s) end
    end)
    def("C_EquipmentSet.DeleteEquipmentSet", function(id) local s, i = setById(id); if s then table.remove(S.equipmentSets, i); fire("EQUIPMENT_SETS_CHANGED") end end)
    -- Both CTProbe inventories allowed equipment sets with zero stored sets.
    local function canUseSets() return S.flags.canUseEquipmentSets ~= false end
    def("C_EquipmentSet.CanUseEquipmentSets", canUseSets)
    -- Resolve the entire set before touching character state. Ring swaps can
    -- form cycles, or a chain ending in the bag that supplied a new ring.
    local function equipSet(s)
        local moves, c = {}, C()
        local _, locked, n, eq, inv = resolve(s, moves)
        if locked then return false end
        -- Preserve completion-only fixtures without a full inventory.
        if not c or inv == 0 or eq + inv < n then return true end
        local planned, taken, returns = {}, {}, {}
        local lastBag = rawget(_G, "ITEM_INVENTORY_BANK_BAG_OFFSET") or 4
        for slot = 1, 19 do planned[slot] = c.equipment[slot] end
        for target, from in pairs(moves) do
            if from.bag then
                if from.bag < 0 or from.bag > lastBag then return false end
            else
                if s.ignored and s.ignored[from.slot] then return false end
                taken[from.slot] = true
            end
            planned[target] = from.item
        end
        for target in pairs(moves) do
            if not taken[target] then
                local source = moves[target]
                while not source.bag and moves[source.slot] do source = moves[source.slot] end
                if source.bag then
                    returns[source.bag] = returns[source.bag] or {}
                    returns[source.bag][source.slot] = target
                else
                    planned[source.slot] = c.equipment[target]
                end
            end
        end
        local preview = { equipment = planned, player = c.player }
        for slot = 1, 19 do
            if planned[slot] ~= c.equipment[slot] then
                if d.IsInventoryItemLocked(slot) then return false end
                if planned[slot] and not equipmentDestination(preview, planned[slot], slot) then return false end
            end
        end
        for bag, slots in pairs(returns) do
            for slot, target in pairs(slots) do c.bags[bag].slots[slot] = c.equipment[target] end
        end
        for slot = 1, 19 do
            if planned[slot] ~= c.equipment[slot] then
                c.equipment[slot] = planned[slot]
                fire("PLAYER_EQUIPMENT_CHANGED", slot, false)
            end
        end
        fire("UNIT_INVENTORY_CHANGED", "player")
        for bag = 0, lastBag do if returns[bag] then fire("BAG_UPDATE", bag) end end
        if next(returns) then fire("BAG_UPDATE_DELAYED") end
        return true
    end
    def("C_EquipmentSet.UseEquipmentSet", function(id)
        local s = setById(id)
        if not canUseSets() or not s then return false end
        local result = equipSet(s)
        fire("EQUIPMENT_SWAP_FINISHED", result, id)
        return result
    end)
    def("C_EquipmentSet.PickupEquipmentSet", function(id)
        local c = C()
        if c and canUseSets() and setById(id) then c.cursor = { type = "equipmentset", id = id }; fire("CURSOR_CHANGED", false, 1, 1) end
    end)

    -- Legacy indices refer to the current character catalog. Explicit IDs use
    -- the journal's selection and eligibility checks instead of a second state.
    local function companions(kind) return (C().player.companions or {})[kind] or {} end
    local function companionChanged(kind, selected)
        for _, row in ipairs(companions(kind)) do row.active = row == selected end
        event("COMPANION_UPDATE", kind)
    end
    def("CallCompanion", function(kind, index)
        local row = companions(kind)[index]
        if not row then return end
        if row.mountID then return d["C_MountJournal.SummonByID"](row.mountID) end
        if row.petID then return d["C_PetJournal.SummonPetByGUID"](row.petID) end
        if row.active then return d.DismissCompanion(kind) end
        if kind == "MOUNT" then
            for _, m in ipairs(S.mounts) do m.isActive = false end
            C().player.mounted = false
            fire("PLAYER_MOUNT_DISPLAY_CHANGED")
        elseif S.petJournal then
            S.petJournal.summoned = nil
        end
        companionChanged(kind, row)
    end)
    def("DismissCompanion", function(kind)
        if kind == "MOUNT" then return d.Dismount() end
        if kind ~= "CRITTER" then return end
        if S.petJournal and S.petJournal.summoned then
            return d["C_PetJournal.DismissSummonedPet"](S.petJournal.summoned)
        end
        for _, row in ipairs(companions(kind)) do
            if not row.petID and row.active then return companionChanged(kind) end
        end
    end)
    -- ===== mounts =====
    local function mount(id) for _, m in ipairs(S.mounts) do if m.mountID == id then return m end end end
    def("C_MountJournal.GetMountIDs", function() local o = {}; for i, m in ipairs(S.mounts) do o[i] = m.mountID end; return o end)
    def("C_MountJournal.GetNumMounts", function() return #S.mounts end)
    def("C_MountJournal.GetMountInfoByID", function(id)
        local m = mount(id)
        if not m then return nil end
        return m.name, m.spellID, m.icon or 134400, m.isActive == true, m.isUsable ~= false and m.isCollected ~= false, m.sourceType or 0, m.isFavorite == true,
            m.isFactionSpecific == true, m.faction, m.shouldHideOnChar == true, m.isCollected ~= false, m.mountID, m.isSteadyFlight == true
    end)
    def("C_MountJournal.GetMountInfoExtraByID", function(id)
        local m = mount(id)
        if m then return m.creatureDisplayInfoID, m.description, m.source, m.isSelfMount == true, m.mountTypeID, m.uiModelSceneID, m.animID, m.spellVisualKitID, m.disablePlayerMountPreview == true end
    end)
    -- MountJournalDocumentation: display positions and spell IDs are not journal IDs.
    do
        -- Blizzard_MountCollection.lua uses one-based menus for zero-based source and MountType enums.
        -- Store only unchecked entries so manually restoring every checkbox also restores defaults.
        local function changed() fire("MOUNT_JOURNAL_SEARCH_UPDATED") end
        local function valid(group, index)
            local limit = group == "types" and _G.Enum.MountTypeMeta.NumValues
                or group == "sources" and _G.C_PetJournal.GetNumPetSources() or _G.NUM_LE_MOUNT_JOURNAL_FILTERS
            local allowed = group == "types" and S.mounts.validTypes or group == "sources" and S.mounts.validSources
            return type(index) == "number" and index % 1 == 0 and index >= 1 and index <= limit and (not allowed or allowed[index] == true)
        end
        local function checked(group, index) return not (S.mounts[group] or {})[index] end
        local function set(group, index, value)
            if not valid(group, index) or checked(group, index) == value then return false end
            local excluded = S.mounts[group] or {}
            excluded[index] = not value or nil
            S.mounts[group] = excluded
            return true
        end
        for suffix, group in pairs({ Source = "sources", Type = "types" }) do
            def("C_MountJournal.IsValid" .. suffix .. "Filter", function(i) return valid(group, i) end)
            def("C_MountJournal.Is" .. suffix .. "Checked", function(i) return valid(group, i) and checked(group, i) end)
            def("C_MountJournal.Set" .. suffix .. "Filter", function(i, on) if set(group, i, on) then changed() end end)
            def("C_MountJournal.SetAll" .. suffix .. "Filters", function(on)
                local dirty = false
                local limit = group == "types" and _G.Enum.MountTypeMeta.NumValues or _G.C_PetJournal.GetNumPetSources()
                for i = 1, limit do if set(group, i, on) then dirty = true end end
                if dirty then changed() end
            end)
        end
        def("C_MountJournal.GetCollectedFilterSetting", function(i) return valid("collected", i) and checked("collected", i) end)
        def("C_MountJournal.SetCollectedFilterSetting", function(i, on) if set("collected", i, on) then changed() end end)
        def("C_MountJournal.IsUsingDefaultFilters", function()
            return not (next(S.mounts.types or {}) or next(S.mounts.sources or {}) or next(S.mounts.collected or {}))
        end)
        def("C_MountJournal.SetDefaultFilters", function()
            if d["C_MountJournal.IsUsingDefaultFilters"]() then return end
            S.mounts.types, S.mounts.sources, S.mounts.collected = nil, nil, nil
            changed()
        end)
        def("C_MountJournal.SetSearch", function(text)
            local query = (text or ""):lower()
            if (S.mounts.search or "") ~= query then S.mounts.search = query; changed() end
        end)
        local function visible(m)
            if m.displayed == false or not checked("collected", m.isCollected == false and 2 or 1)
                or m.isUsable == false and not checked("collected", 3) or not checked("sources", (m.sourceType or 0) + 1) then return false end
            local query = S.mounts.search
            if query and not (m.name or ""):lower():find(query, 1, true) then return false end
            if m.mountTypes then
                for _, kind in ipairs(m.mountTypes) do if checked("types", kind + 1) then return true end end
                return false
            end
            return checked("types", (m.mountType or (m.dragonriding and 3 or 0)) + 1)
        end
        def("C_MountJournal.HasDisplayableMount", function()
            for _, m in ipairs(S.mounts) do if m.displayed ~= false and not m.shouldHideOnChar then return true end end
            return false
        end)
        local function displayed(index)
            local n = 0
            for _, m in ipairs(S.mounts) do
                if visible(m) then
                    n = n + 1
                    if n == index then return m end
                end
            end
            return nil, n
        end
        def("C_MountJournal.GetNumDisplayedMounts", function() return select(2, displayed()) end)
        def("C_MountJournal.GetDisplayedMountInfo", function(index)
            local m = displayed(index)
            if m then return d["C_MountJournal.GetMountInfoByID"](m.mountID) end
        end)
        def("C_MountJournal.GetDisplayedMountID", function(index)
            local m = displayed(index)
            if m then return m.mountID end
        end)
        def("C_MountJournal.GetDisplayedMountInfoExtra", function(index)
            local m = displayed(index)
            if m then return d["C_MountJournal.GetMountInfoExtraByID"](m.mountID) end
        end)
        local function displays(m)
            if m then
                if m.displays then return copy(m.displays) end
                if m.creatureDisplayInfoID then return { { creatureDisplayID = m.creatureDisplayInfoID, isVisible = true } } end
                return {}
            end
        end
        def("C_MountJournal.GetDisplayedMountAllCreatureDisplayInfo", function(i) return displays(displayed(i)) end)
        def("C_MountJournal.GetMountAllCreatureDisplayInfoByID", function(id) return displays(mount(id)) end)
        def("C_MountJournal.GetAllCreatureDisplayIDsForMountID", function(id)
            local rows = displays(mount(id))
            if rows then
                local ids = {}
                for i, row in ipairs(rows) do ids[i] = row.creatureDisplayID end
                return ids
            end
        end)
        def("C_MountJournal.GetMountFromItem", function(itemID)
            for _, m in ipairs(S.mounts) do if itemID and m.itemID == itemID then return m.mountID end end
        end)
        def("C_MountJournal.GetMountLink", function(spellID)
            local m = mount(d["C_MountJournal.GetMountFromSpell"](spellID))
            if m then return m.link or ("|Hmount:%d|h[%s]|h"):format(m.spellID, m.name or "") end
        end)
        def("C_MountJournal.NeedsFanfare", function(id) return (mount(id) or {}).needsFanfare == true end)
        def("C_MountJournal.GetNumMountsNeedingFanfare", function()
            local n = 0
            for _, m in ipairs(S.mounts) do if m.needsFanfare then n = n + 1 end end
            return n
        end)
        def("C_MountJournal.ClearFanfare", function(id)
            local m = mount(id)
            if m then m.needsFanfare = false end
        end)
        def("C_MountJournal.ClearRecentFanfares", function()
            for _, m in ipairs(S.mounts) do if m.recent ~= false then m.needsFanfare = false end end
        end)
        local function canFavorite(m)
            return m ~= nil and m.isCollected ~= false and not m.needsFanfare and m.canSetFavorite ~= false
        end
        def("C_MountJournal.GetIsFavorite", function(index)
            local m = displayed(index)
            return m ~= nil and m.isFavorite == true, canFavorite(m)
        end)
        def("C_MountJournal.SetIsFavorite", function(index, on)
            local m = displayed(index)
            if canFavorite(m) and (m.isFavorite == true) ~= on then m.isFavorite = on; changed() end
        end)
        def("C_MountJournal.GetMountFromSpell", function(spell)
            if type(spell) == "string" then
                local resolve = global("C_Spell.GetSpellIDForSpellIdentifier")
                spell = tonumber(spell) or (resolve and resolve(spell))
            end
            for _, m in ipairs(S.mounts) do if spell and m.spellID == spell then return m.mountID end end
            return nil
        end)
        def("C_MountJournal.IsDragonridingUnlocked", function() return S.mounts.dragonridingUnlocked == true end)
        def("C_MountJournal.GetCollectedDragonridingMounts", function()
            local out = {}
            for _, m in ipairs(S.mounts) do if m.dragonriding and m.isCollected ~= false then out[#out + 1] = m.mountID end end
            return out
        end)
        local function usable(id, checkIndoors)
            local m = mount(id)
            if not m then return end
            if m.isUsable == false or m.isCollected == false then return false, m.useError end
            if checkIndoors and m.indoorError then return false, m.indoorError end
            return true, nil
        end
        def("C_MountJournal.GetMountUsabilityByID", usable)
        local function ride(m)
            for _, o in ipairs(S.mounts) do o.isActive = o == m end
            C().player.mounted = false -- the active journal row now owns the mounted state
            fire("PLAYER_MOUNT_DISPLAY_CHANGED"); fire("MOUNT_JOURNAL_USABILITY_CHANGED")
            companionChanged("MOUNT")
        end
        def("C_MountJournal.SummonByID", function(id)
            if id == 0 then
                -- The first eligible favorite makes repeated offline runs deterministic.
                for _, m in ipairs(S.mounts) do
                    if m.isFavorite and not m.needsFanfare and usable(m.mountID, true) then id = m.mountID; break end
                end
            end
            local m = mount(id)
            if m and m.isActive then ride(nil) elseif m and not m.needsFanfare and usable(id, true) then ride(m) end
        end)
        local function dismiss()
            if _G.IsMounted() then ride(nil) end
        end
        def("Dismount", dismiss)
        def("C_MountJournal.Dismiss", dismiss)
        local function pickup(kind, id)
            if id and not C().cursor then
                C().cursor = { type = kind, id = id }
                fire("CURSOR_CHANGED")
            end
        end
        def("PickupCompanion", function(kind, index)
            local m = kind == "MOUNT" and S.mounts[index]
            if m and m.isCollected ~= false then pickup("mount", m.mountID) end
        end)
        def("C_MountJournal.Pickup", function(index)
            if index == 0 then pickup("mount", 0); return end
            local m = displayed(index)
            if m and m.isCollected ~= false and not m.needsFanfare then pickup("mount", m.mountID) end
        end)
        def("C_MountJournal.GetDynamicFlightModeSpellID", function() return S.mounts.dynamicFlightModeSpellID or 0 end)
        def("C_MountJournal.PickupDynamicFlightMode", function()
            if S.mounts.dragonridingUnlocked then pickup("spell", S.mounts.dynamicFlightModeSpellID) end
        end)
        def("C_MountJournal.SwapDynamicFlightMode", function()
            local id = S.mounts.dynamicFlightModeSpellID
            if not S.mounts.dragonridingUnlocked or not id then return end
            S.mounts.dynamicFlight = not S.mounts.dynamicFlight
            for _, m in ipairs(S.mounts) do if m.dragonriding then m.isSteadyFlight = not S.mounts.dynamicFlight end end
            local c = C()
            c.castSequence = (c.castSequence or 0) + 1
            fire("UNIT_SPELLCAST_SUCCEEDED", "player", ("Cast-3-0-0-0-%d-%010X"):format(id, c.castSequence), id)
        end)
        local function available()
            local level = S.mounts.equipmentUnlockLevel
            return S.mounts.equipmentAvailable ~= false and level ~= nil and _G.UnitLevel("player") >= level
        end
        def("C_MountJournal.GetMountEquipmentUnlockLevel", function() return S.mounts.equipmentUnlockLevel or 0 end)
        def("C_MountJournal.MountEquipmentAvailable", available)
        def("C_PlayerInfo.CanPlayerUseMountEquipment", function()
            local ok = available()
            return ok, ok and "" or S.mounts.equipmentReason or ""
        end)
        def("C_MountJournal.GetAppliedMountEquipmentID", function() return S.mounts.equipmentID end)
        def("C_MountJournal.IsMountEquipmentApplied", function() return S.mounts.equipmentID ~= nil end)
        def("C_MountJournal.AreMountEquipmentEffectsSuppressed", function() return S.mounts.equipmentSuppressed == true end)
        def("C_MountJournal.IsItemMountEquipment", function(loc) return (itemAt(loc) or {}).mountEquipment == true end)
        def("C_MountJournal.ApplyMountEquipment", function(loc)
            local item, kind, bag, slot = itemAt(loc)
            if not available() or kind ~= "bag" or not item or not item.mountEquipment or item.locked
                or item.count < 1 or item.id == S.mounts.equipmentID then return false end
            S.mounts.equipmentID = item.id
            item.count = item.count - 1
            if item.count == 0 then C().bags[bag].slots[slot] = nil end
            fire("BAG_UPDATE", bag)
            fire("MOUNT_EQUIPMENT_APPLY_RESULT", true)
            return true
        end)
    end

    -- ===== loss of control, loot history, engraving =====
    do
        local function effects(unit)
            if unit == "player" then return S.lossOfControl end
            return (S.lossOfControl.byUnit or {})[unit] or {}
        end
        -- Keep each effect's index in the new list. Removing an earlier
        -- effect shifts the rest without adding them again.
        capi.areas.lossOfControl = function(v)
            local old, new, out = S.lossOfControl, copy(v or {}), {}
            local function update(unit, before, list)
                assert(type(unit) == "string" and type(list) == "table", "lossOfControl needs unit effect lists")
                local used = {}
                local changed = #before ~= #list
                for i, row in ipairs(list) do
                    assert(type(row) == "table", "lossOfControl needs effect records")
                    local match
                    for j, prev in ipairs(before) do
                        if not used[j] and row.spellID == prev.spellID and row.locType == prev.locType and row.startTime == prev.startTime then
                            match, used[j] = j, true
                            if i ~= j then changed = true end
                            for k, value in pairs(row) do if prev[k] ~= value then changed = true end end
                            for k in pairs(prev) do if row[k] == nil then changed = true end end
                            break
                        end
                    end
                    if not match then
                        out[#out + 1] = { "LOSS_OF_CONTROL_ADDED", unit, i, n = 3 }
                        changed = true
                    end
                end
                if changed then out[#out + 1] = { "LOSS_OF_CONTROL_UPDATE", unit, n = 2 } end
            end
            update("player", old, new)
            local before, after, units = old.byUnit or {}, new.byUnit or {}, {}
            for unit in pairs(before) do if unit ~= "player" then units[#units + 1] = unit end end
            for unit in pairs(after) do if unit ~= "player" and not before[unit] then units[#units + 1] = unit end end
            table.sort(units)
            for _, unit in ipairs(units) do update(unit, before[unit] or {}, after[unit] or {}) end
            S.lossOfControl = new
            return out
        end
        def("C_LossOfControl.GetActiveLossOfControlDataCountByUnit", function(unit) return #effects(unit) end)
        def("C_LossOfControl.GetActiveLossOfControlDataByUnit", function(unit, index) return copy(effects(unit)[index]) end)
        def("C_LossOfControl.GetActiveLossOfControlDuration", function(unit, index)
            local effect = effects(unit)[index]
            if not effect or not effect.startTime or not effect.duration then return nil end
            local duration = _G.C_DurationUtil.CreateDuration()
            duration:SetTimeFromStart(effect.startTime, effect.duration)
            return duration
        end)
    end
    def("C_LossOfControl.GetActiveLossOfControlDataCount", function() return #S.lossOfControl end)
    def("C_LossOfControl.GetActiveLossOfControlData", function(i) return copy(S.lossOfControl[tonumber(i)]) end)
    def("C_LootHistory.GetNumItems", function() return #S.lootHistory end)
    def("C_LootHistory.GetItem", function(i)
        local it = S.lootHistory[tonumber(i)]
        if it then return it.rollID or i, it.itemLink, #(it.players or {}), it.isDone == true, it.winnerIdx, it.isMasterLoot == true end
    end)
    def("C_LootHistory.GetPlayerInfo", function(i, p)
        local it = S.lootHistory[tonumber(i)]
        local pl = it and it.players and it.players[tonumber(p)]
        if pl then return pl.name, pl.class, pl.rollType, pl.roll, pl.isWinner == true, pl.isMe == true end
    end)
    do
        -- LootDocumentation and the stock loot frames: the fixture delivers the
        -- server's signals without choosing or granting a reward.
        capi.areas.bonusRoll = function(v)
            if type(v) ~= "table" or (v.started ~= nil and type(v.started) ~= "boolean") then
                error("bonusRoll needs a table with optional started and result fields", 0)
            end
            if (v.active ~= nil and type(v.active) ~= "boolean") or (v.failed ~= nil and type(v.failed) ~= "boolean")
                or (v.failed and v.result ~= nil) then
                error("bonusRoll needs boolean active and failed flags and cannot both fail and grant a result", 0)
            end
            local events, r = {}, v.result
            if v.active ~= nil and v.active ~= S.bonusRollActive then
                events[#events + 1] = { v.active and "BONUS_ROLL_ACTIVATE" or "BONUS_ROLL_DEACTIVATE", n = 1 }
            end
            if v.started then events[#events + 1] = { "BONUS_ROLL_STARTED", n = 1 } end
            if r ~= nil then
                if type(r) ~= "table" or type(r.typeIdentifier) ~= "string" or type(r.itemLink) ~= "string"
                    or not nonnegativeInteger(r.quantity) or not nonnegativeInteger(r.specID) or not nonnegativeInteger(r.sex)
                    or type(r.personalLootToast) ~= "boolean" or type(r.isSecondaryResult) ~= "boolean" or type(r.corrupted) ~= "boolean"
                    or (r.currencyID ~= nil and not nonnegativeInteger(r.currencyID)) then
                    error("bonusRoll.result needs the documented result fields", 0)
                end
                events[#events + 1] = { "BONUS_ROLL_RESULT", r.typeIdentifier, r.itemLink, r.quantity, r.specID, r.sex,
                    r.personalLootToast, r.currencyID, r.isSecondaryResult, r.corrupted, n = 10 }
            end
            if v.failed then events[#events + 1] = { "BONUS_ROLL_FAILED", n = 1 } end
            if v.active ~= nil then S.bonusRollActive = v.active end
            if v.failed or r then S.bonusRollActive = nil end
            return events
        end
    end
    if client == "era" then
        -- Classic LootHistory uses history indices, independent of the current loot window.
        local function masterLootRow(i, p)
            local row = S.lootHistory[tonumber(i)]
            local player = row and row.players and row.players[tonumber(p)]
            local isMasterLooter = global("IsMasterLooter")
            if row and row.isMasterLoot and not row.isDone and player and player.eligible ~= false
                and isMasterLooter and isMasterLooter() then
                return row
            end
        end
        def("C_LootHistory.CanMasterLoot", function(i, p) return masterLootRow(i, p) ~= nil end)
        def("C_LootHistory.GiveMasterLoot", function(i, p)
            local row = masterLootRow(i, p)
            if not row then return end
            local winner = tonumber(p)
            row.winnerIdx, row.isDone = winner, true
            for index, player in ipairs(row.players) do player.isWinner = index == winner end
            event("LOOT_HISTORY_ROLL_COMPLETE")
        end)
    elseif client == "forever" then
        -- LootJournalDocumentation. Query fixtures name the exact filter pair;
        -- 0 is the stock journal's unspecified class or specialization.
        area("lootJournal", nil, {})
        local setJournal = capi.areas.lootJournal
        local function itemSet(row)
            return type(row) == "table" and nonnegativeInteger(row.setID) and row.setID > 0 and nonnegativeInteger(row.itemLevel)
                and type(row.name) == "string"
        end
        local function setItem(row)
            return type(row) == "table" and nonnegativeInteger(row.itemID) and row.itemID > 0 and nonnegativeInteger(row.icon)
                and nonnegativeInteger(row.invType) and row.invType > 0
        end
        capi.areas.lootJournal = function(v)
            if v == false then return setJournal(v) end
            if type(v) ~= "table" or (v.setsByClassAndSpec ~= nil and type(v.setsByClassAndSpec) ~= "table")
                or (v.itemsBySet ~= nil and type(v.itemsBySet) ~= "table") then
                error("lootJournal needs optional setsByClassAndSpec and itemsBySet maps", 0)
            end
            for classID, specs in pairs(v.setsByClassAndSpec or {}) do
                if not nonnegativeInteger(classID) or type(specs) ~= "table" then
                    error("lootJournal sets need a class ID and specialization map", 0)
                end
                for specID, rows in pairs(specs) do
                    if not nonnegativeInteger(specID) then error("lootJournal sets need a specialization ID", 0) end
                    checkedList(rows, itemSet, "lootJournal sets need setID, itemLevel and name records")
                end
            end
            for setID, rows in pairs(v.itemsBySet or {}) do
                if not nonnegativeInteger(setID) or setID == 0 then error("lootJournal items need a set ID", 0) end
                checkedList(rows, setItem, "lootJournal items need itemID, icon and invType records")
            end
            return setJournal(v)
        end
        def("C_LootJournal.GetItemSets", function(classID, specID)
            if (classID ~= nil and not nonnegativeInteger(classID)) or (specID ~= nil and not nonnegativeInteger(specID)) then return end
            local specs = (S.lootJournal.setsByClassAndSpec or {})[classID or 0]
            return copy(specs and specs[specID or 0])
        end)
        def("C_LootJournal.GetItemSetItems", function(setID)
            return copy((S.lootJournal.itemsBySet or {})[setID])
        end)
        -- The public cancellation argument is the loot slot, not the roll ID.
        def("CancelMasterLootRoll", function(slot)
            if type(slot) ~= "number" then return end
            local c = C()
            local item = c and c.loot and c.loot[slot]
            local request = item and not item.looted and item.masterRoll
            local id = request and request.rollID
            local active = id and c.lootRolls and c.lootRolls[id]
            local source = active and active.item and active.item.masterRoll
            if not source or source.rollID ~= id then return end
            c.lootRolls[id] = nil
            event("CANCEL_LOOT_ROLL", id)
        end)
        def("C_Loot.GetLootRollDuration", function(id)
            local rolls = (C() or {}).lootRolls
            local roll = rolls and rolls[tonumber(id)]
            if roll then return roll.duration or roll.timeLeft or 0 end
        end)
    end
    do
        -- LootHistoryDocumentation. A lootListKey is scoped to one encounter.
        local function sortedDrop(drop)
            local info, order = copy(drop), {}
            info.rollInfos = info.rollInfos or {}
            for i, r in ipairs(info.rollInfos) do order[r] = i end
            table.sort(info.rollInfos, function(a, b)
                local left, right = a.state or 4, b.state or 4
                if left ~= right then return left < right end
                if a.roll ~= b.roll then return (a.roll or -1) > (b.roll or -1) end
                return order[a] < order[b]
            end)
            return info
        end
        local function dropsFor(encounterID)
            return (S.lootHistory.encounters or {})[encounterID]
        end
        def("C_LootHistory.GetSortedInfoForDrop", function(encounterID, lootListKey)
            for _, drop in ipairs(dropsFor(encounterID) or {}) do
                if drop.lootListKey == lootListKey then return sortedDrop(drop) end
            end
            return nil
        end)
        if client == "forever" then
            -- Encounter dropdown order comes from the fixture. The stock frame inserts one header before all passes.
            def("C_LootHistory.GetAllEncounterInfos", function() return copy(S.lootHistory.encounterInfos or {}) end)
            def("C_LootHistory.GetInfoForEncounter", function(encounterID)
                for _, info in ipairs(S.lootHistory.encounterInfos or {}) do
                    if info.encounterID == encounterID then return copy(info) end
                end
                return nil
            end)
            capi.areas.lootHistoryEncounter = function(id)
                if not nonnegativeInteger(id) then error("lootHistoryEncounter needs an encounter ID", 0) end
                if d["C_LootHistory.GetInfoForEncounter"](id) then
                    return { { "LOOT_HISTORY_GO_TO_ENCOUNTER", id, n = 2 } }
                end
                return {}
            end
            def("C_LootHistory.GetLootHistoryTime", now)
            def("C_LootHistory.GetSortedDropsForEncounter", function(encounterID)
                local rows = dropsFor(encounterID)
                if not rows and not d["C_LootHistory.GetInfoForEncounter"](encounterID) then return nil end
                local drops, passed = {}, {}
                for _, row in ipairs(rows or {}) do
                    local group = row.playerRollState == 5 and passed or drops
                    group[#group + 1] = sortedDrop(row)
                end
                for _, drop in ipairs(passed) do drops[#drops + 1] = drop end
                return drops
            end)
        end
    end
    -- Wiki: engraving exists in the Season of Discovery only; the state overrides (engravings.enabled).
    def("C_Engraving.IsEngravingEnabled", function()
        if S.engravings.enabled ~= nil then return S.engravings.enabled == true end
        local cs, e = global("C_Seasons.GetActiveSeason"), rawget(_G, "Enum")
        local sod = type(e) == "table" and type(e.SeasonID) == "table" and e.SeasonID.SeasonOfDiscovery or 2
        return cs ~= nil and cs() == sod
    end)
    -- EngravingInfoDocumentation, Blizzard_EngravingUI and ContainerFrame_Shared.
    -- The catalog is ordered. The applied rune travels with the bag item.
    do
        local function bagItem(bag, slot)
            local b = C().bags[bag]
            return b and b.slots[slot]
        end
        local function equipped(slot)
            local it = C().equipment[slot]
            return S.engravings[slot] or (it and it.rune)
        end
        local function engravable(it) return it ~= nil and (it.rune ~= nil or it.engravable == true) end
        function st.character.tooltip.SetEngravingRune(id)
            for _, r in ipairs(S.engravings.runes or {}) do
                if r.skillLineAbilityID == id then return st.character.tooltip.title(r) end
            end
        end
        def("C_Engraving.GetRuneForEquipmentSlot", function(slot) return copy(equipped(tonumber(slot))) end)
        def("C_Engraving.GetRuneForInventorySlot", function(bag, slot)
            local it = bagItem(bag, slot)
            return it and copy(it.rune)
        end)
        def("C_Engraving.IsEquipmentSlotEngravable", function(slot) return equipped(slot) ~= nil or engravable(C().equipment[slot]) end)
        def("C_Engraving.IsInventorySlotEngravable", function(bag, slot) return engravable(bagItem(bag, slot)) end)
        local function worn(id)
            for slot, r in pairs(S.engravings) do if type(slot) == "number" and r.skillLineAbilityID == id then return true end end
            for slot in pairs(C().equipment) do
                local r = equipped(slot)
                if r and r.skillLineAbilityID == id then return true end
            end
            return false
        end
        def("C_Engraving.IsRuneEquipped", worn)
        local function api(name, fn) def("C_Engraving." .. name, fn) end
        api("AddCategoryFilter", function(slot)
            local e = S.engravings
            e.collapsed = e.collapsed or {}
            e.collapsed[slot] = true
        end)
        api("HasCategoryFilter", function(slot) return (S.engravings.collapsed or {})[slot] == true end)
        api("ClearCategoryFilter", function(slot)
            if S.engravings.collapsed then S.engravings.collapsed[slot] = nil end
        end)
        api("ClearAllCategoryFilters", function() S.engravings.collapsed = nil end)
        api("AddExclusiveCategoryFilter", function(slot) S.engravings.exclusive = slot end)
        api("ClearExclusiveCategoryFilter", function() S.engravings.exclusive = nil end)
        api("GetExclusiveCategoryFilter", function() return S.engravings.exclusive end)
        api("GetNumRunesKnown", function(slot)
            local known, total = 0, 0
            for _, row in ipairs(S.engravings.runes or {}) do
                if slot == nil or slot == row.equipmentSlot then
                    total = total + 1
                    if row.owned ~= false then known = known + 1 end
                end
            end
            return known, total
        end)
        api("IsKnownRuneSpell", function(id)
            for _, row in ipairs(S.engravings.runes or {}) do
                if row.owned ~= false then
                    for _, spell in ipairs(row.learnedAbilitySpellIDs or {}) do if id == spell then return true end end
                end
            end
            return false
        end)
        api("GetEngravingModeEnabled", function() return S.engravings.mode == true end)
        api("SetEngravingModeEnabled", function(on)
            local e = S.engravings
            if (e.mode == true) == on or (on and not d["C_Engraving.IsEngravingEnabled"]()) then return end
            e.mode = on
            if not on and e.cast then e.cast = nil; fire("ENGRAVING_TARGETING_MODE_CHANGED", false) end
            fire("ENGRAVING_MODE_CHANGED", on)
        end)
        api("CastRune", function(id)
            local e = S.engravings
            if not d["C_Engraving.IsEngravingEnabled"]() then return end
            for _, row in ipairs(e.runes or {}) do
                if row.skillLineAbilityID == id and row.owned ~= false then
                    if row ~= e.cast then e.cast = row; fire("ENGRAVING_TARGETING_MODE_CHANGED", true) end
                    return
                end
            end
        end)
        api("GetCurrentRuneCast", function() return copy(S.engravings.cast) end)
        api("IsInventorySlotEngravableByCurrentRuneCast", function(bag, slot)
            local cast, it = S.engravings.cast, bagItem(bag, slot)
            if not cast or not engravable(it) then return false end
            local kind = it.equipmentSlot or d["C_Item.GetItemInventoryType"]({ bagID = bag, slotIndex = slot })
            return kind == cast.equipmentSlot
        end)

        def("C_Engraving.SetSearchFilter", function(text) S.engravings.search = text:lower() end)
        def("C_Engraving.EnableEquippedFilter", function(on) S.engravings.equippedOnly = on end)
        def("C_Engraving.IsEquippedFilterEnabled", function() return S.engravings.equippedOnly == true end)
        local function refresh()
            local e = S.engravings
            e.byCategory, e.categories = {}, {}
            for _, r in ipairs(e.runes or {}) do
                local slot = r.equipmentSlot
                if not e.byCategory[slot] then e.categories[#e.categories + 1] = slot; e.byCategory[slot] = {} end
                table.insert(e.byCategory[slot], r)
            end
        end
        def("C_Engraving.RefreshRunesList", refresh)
        local function matches(r, filter, owned)
            local e = S.engravings
            if owned and r.owned == false then return false end
            if not filter then return true end
            if e.exclusive and e.exclusive ~= r.equipmentSlot then return false end
            if e.equippedOnly and not worn(r.skillLineAbilityID) then return false end
            return not e.search or r.name:lower():find(e.search, 1, true) ~= nil
        end
        def("C_Engraving.GetRuneCategories", function(filter, owned)
            if not S.engravings.byCategory then refresh() end
            local out = {}
            for _, slot in ipairs(S.engravings.categories) do
                for _, r in ipairs(S.engravings.byCategory[slot]) do
                    if matches(r, filter, owned) then out[#out + 1] = slot; break end
                end
            end
            return out
        end)
        def("C_Engraving.GetRunesForCategory", function(slot, owned)
            if not S.engravings.byCategory then refresh() end
            local out = {}
            if d["C_Engraving.HasCategoryFilter"](slot) then return out end
            for _, r in ipairs(S.engravings.byCategory[slot] or {}) do
                if matches(r, true, owned) then out[#out + 1] = copy(r) end
            end
            return out
        end)
    end

    -- ===== Mythic+ and challenge mode =====
    def("C_MythicPlus.GetOwnedKeystoneChallengeMapID", function() return S.keystone and S.keystone.mapID or 0 end)
    def("C_MythicPlus.GetOwnedKeystoneLevel", function() return S.keystone and S.keystone.level or 0 end)
    local CM = function() return S.challenge end
    def("C_ChallengeMode.IsChallengeModeActive", function() return S.challengeMode == true or CM().active ~= nil end)
    def("C_ChallengeMode.GetActiveChallengeMapID", function() local a = CM().active; return a and a.mapID or nil end)
    def("C_ChallengeMode.GetActiveKeystoneInfo", function() local a = CM().active; if a then return a.level, copy(a.affixes or {}), a.wasEnergized == true end; return 0, {}, false end)
    def("C_ChallengeMode.GetMapUIInfo", function(id)
        local m = CM().maps[id]
        if m then return m.name or "", id, m.timeLimit or 0, m.texture, m.backgroundTexture or 0, m.mapID or 0 end -- mapID: the instance's map, 0 unless given
    end)
    def("C_ChallengeMode.GetMapTable", function() local o = {}; for id in pairs(CM().maps) do o[#o + 1] = id end; table.sort(o); return o end)
    def("C_ChallengeMode.GetAffixInfo", function(id) local a = CM().affixes[id]; if a then return a.name, a.description, a.fileDataID end end)
    def("C_ChallengeMode.GetOverallDungeonScore", function() return CM().score or 0 end)
    def("C_ChallengeMode.HasSlottedKeystone", function() return CM().slotted ~= nil end)
    def("C_ChallengeMode.GetSlottedKeystoneInfo", function() local s = CM().slotted; if s then return s.mapID, copy(s.affixes or {}), s.level end end)
    -- wiki: API C_PlayerInfo.GetPlayerMythicPlusRatingSummary: { currentSeasonScore, runs }; nothing until the challenge state has a rating
    def("C_PlayerInfo.GetPlayerMythicPlusRatingSummary", function(u)
        local r = type(u) == "string" and u:lower() == "player" and CM().rating
        if r then local o = copy(r); o.currentSeasonScore = o.currentSeasonScore or 0; o.runs = o.runs or {}; return o end
    end)
    -- MythicPlusInfoDocumentation: season availability is distinct from a challenge in progress.
    def("C_MythicPlus.IsMythicPlusActive", function() return CM().mythicPlusActive == true end)
    def("C_MythicPlus.GetCurrentSeason", function() return CM().season or -1 end)
    -- MythicPlusInfoDocumentation and ChallengesUI. The display season, reward
    -- season and milestone season can differ even when a run's season is known.
    do
        local function map(id) return CM().maps[id] or {} end
        local function display() return CM().displaySeason or CM().season end
        def("C_MythicPlus.GetCurrentUIDisplaySeason", display)
        def("C_MythicPlus.GetCurrentSeasonValues", function()
            local c = CM()
            return display() or -1, c.milestoneSeason or c.season or -1, c.rewardSeason or c.season or 0
        end)
        def("C_MythicPlus.GetSeasonBestMythicRatingFromThisExpansion", function()
            local score, best = CM().score or 0, CM().season or 0
            for season, points in pairs(CM().seasonScores or {}) do
                if points > score or (points == score and season > best) then score, best = points, season end
            end
            return score, best
        end)
        def("C_MythicPlus.GetSeasonTimesForMap", function(id) return copy(map(id).seasonTimes) end)
        local function rewards(level) return (CM().rewards or {})[level] or {} end
        local function nextWeekly(level)
            local current, nextLevel = rewards(level).weekly or 0
            for k, r in pairs(CM().rewards or {}) do
                if k > level and (r.weekly or 0) > current and (not nextLevel or k < nextLevel) then nextLevel = k end
            end
            return current, nextLevel
        end
        local function completedThisWeek(r)
            return r.completed and r.thisWeek and (not CM().season or not r.season or r.season == CM().season)
        end
        -- WeeklyRewardsDocumentation and Blizzard_WeeklyRewards. Opening a
        -- read-only preview does not start a chest interaction.
        do
            local function w() return CM().weekly or {} end
            local function api(name, fn) def("C_WeeklyRewards." .. name, fn) end
            local function canClaim()
                local x = w()
                return x.interaction == true and x.available == true and x.generated == true and x.claimable ~= false
            end
            api("CanClaimRewards", canClaim)
            api("HasInteraction", function() return w().interaction == true end)
            api("HasAvailableRewards", function() return w().available == true end)
            api("HasGeneratedRewards", function() return w().generated == true end)
            api("AreRewardsForCurrentRewardPeriod", function() return w().current == true end)
            api("IsWeeklyChestRetired", function() return w().retired == true end)
            api("ShouldShowRetirementMessage", function() return w().retirementMessage == "initial" end)
            api("ShouldShowFinalRetirementMessage", function() return w().retirementMessage == "final" end)
            api("CloseInteraction", function() w().interaction = false end)
            api("OnUIInteract", function()
                local x = w()
                if x.interaction and x.available and not x.generated then
                    x.generated = true
                    fire("WEEKLY_REWARDS_UPDATE")
                end
            end)
            api("ClaimReward", function(id)
                if not canClaim() or type(id) ~= "number" then return end
                local x = w()
                for _, row in ipairs(x.activities or {}) do
                    if row.claimID == id and #(row.rewards or {}) > 0 then
                        x.available, x.generated = false, false
                        for _, choice in ipairs(x.activities) do choice.claimID, choice.rewards = nil, {} end
                        fire("WEEKLY_REWARDS_UPDATE")
                        return
                    end
                end
            end)
            api("GetActivities", function(kind)
                local rows = {}
                for _, a in ipairs(w().activities or {}) do
                    if kind == nil or a.type == kind then
                        local row = copy(a)
                        row.rewards = row.rewards or {}
                        rows[#rows + 1] = row
                    end
                end
                return rows
            end)
            api("GetActivityEncounterInfo", function(kind, index)
                local rows = ((w().encounters or {})[kind] or {})[index]
                if rows then return copy(rows) end
            end)
            api("GetDifficultyIDForActivityTier", function(tier)
                local id = (w().difficulty or {})[tier]
                if id then return id end
            end)
            api("GetExampleRewardItemHyperlinks", function(id)
                local pair = (w().examples or {})[id]
                if pair then return pair[1], pair[2] end
            end)
            api("GetItemHyperlink", function(id)
                local link = (w().items or {})[id]
                if link then return link end
            end)
            api("GetSortedProgressForActivity", function(kind, combine)
                return copy(combine and (w().combined or {})[kind] or (w().progress or {})[kind] or {})
            end)
            api("GetConquestWeeklyProgress", function()
                local row = copy(w().conquest or {})
                for _, k in ipairs({ "progress", "maxProgress", "displayType", "unlocksCompleted", "maxUnlocks" }) do
                    row[k] = row[k] or 0
                end
                return row
            end)
            api("GetNextActivitiesIncrease", function(tier, level)
                local row = ((w().increases or {})[tier] or {})[level]
                if row then return true, row.tier, row.level, row.itemLevel end
                return false, nil, nil, nil
            end)
            api("GetNextMythicPlusIncrease", function(level)
                if not rewards(level).weekly then return false, nil, nil end
                local _, higher = nextWeekly(level)
                return true, higher, rewards(higher).weekly
            end)
            api("GetNumCompletedDungeonRuns", function()
                local count = 0
                for _, r in ipairs(CM().history or {}) do
                    if completedThisWeek(r) then count = count + 1 end
                end
                return w().heroic or 0, w().mythic or 0, count
            end)
        end

        local function weekly(field, id)
            local best
            for _, r in ipairs(CM().history or {}) do
                if ((field == "lastWeek" and r.completed and r.lastWeek) or (field == "thisWeek" and completedThisWeek(r)))
                    and r.level and (not id or r.mapChallengeModeID == id)
                    and (not best or r.level > best.level or (r.level == best.level and (r.durationSec or math.huge) < (best.durationSec or math.huge))) then
                    best = r
                end
            end
            return best
        end
        def("C_MythicPlus.GetWeeklyBestForMap", function(id)
            local r = weekly("thisWeek", id)
            if r then return r.durationSec, r.level, copy(r.completionDate), copy(r.affixIDs or {}), copy(r.members or {}), r.dungeonScore or r.runScore or 0 end
        end)
        def("C_MythicPlus.GetLastWeeklyBestInformation", function()
            local r = weekly("lastWeek")
            if r then return r.mapChallengeModeID, r.level end
        end)
        def("C_MythicPlus.GetEndOfRunGearSequenceLevel", function(level) return rewards(level).sequence end)
        def("C_MythicPlus.GetRewardLevelFromKeystoneLevel", function(level)
            local r = rewards(level)
            return r.keystone or r.weekly
        end)
        def("C_MythicPlus.GetRewardLevelForDifficultyLevel", function(level)
            local r = rewards(level)
            return r.weekly, r.endOfRun
        end)
        def("C_MythicPlus.GetWeeklyChestRewardLevel", function()
            local level = (weekly("thisWeek") or {}).level or 0
            local current, nextLevel = nextWeekly(level)
            return level, current, rewards(nextLevel).weekly or 0, nextLevel or 0
        end)
        def("C_MythicPlus.RequestRewards", function() CM().rewardsRequested = true end)
        def("C_ChallengeMode.IsChallengeModeEnabled", function() return CM().enabled == true end)
        def("C_ChallengeMode.GetStartTime", function() return (CM().active or {}).startTime or 0 end)
        def("C_ChallengeMode.GetLeaverPenaltyWarningTimeLeft", function()
            return math.max(0, math.ceil(((CM().active or {}).warningEndsAt or 0) - now()))
        end)
        def("C_ChallengeMode.GetChallengeGuildBestTimeInfo", function(id) return copy(map(id).guildBest) end)
        def("C_ChallengeMode.GetChallengeRealmBestTimeInfo", function(id) return copy(map(id).realmBest) end)
        def("C_ChallengeMode.GetChallengeBestTime", function(id)
            local m = map(id)
            if m.guildBest or m.realmBest then return (m.guildBest or {}).durationMs, (m.realmBest or {}).durationMs end
        end)
        def("C_ChallengeMode.GetNumMedals", function(id)
            local m = map(id)
            return m.numMedals or #(m.medalRewards or m.times or {})
        end)
        local function medalRows(id, medal) return (map(id).medalRewards or {})[medal] or {} end
        def("C_ChallengeMode.GetNumChallengeMapRewards", function(id, medal) return #medalRows(id, medal) end)
        def("C_ChallengeMode.GetChallengeMapRewardInfo", function(id, medal, index)
            -- Mists ChallengesUI uses one-based medals and subtracts one from the reward button index.
            local r = medalRows(id, medal)[index + 1]
            if r then return r.itemID, r.name, r.iconID, r.quantity, r.isCurrency == true end
        end)
        def("C_ChallengeMode.RequestChallengeModeLeaderboard", function(id, mode, page)
            local rows = ((map(id).leaderboards or {})[mode] or {})[page]
            if rows then fire("CHALLENGE_MODE_LEADERBOARD_RESULT", id, mode, page, copy(rows)) end
        end)
    end
    def("C_MythicPlus.GetCurrentAffixes", function() if CM().currentAffixes then return copy(CM().currentAffixes) end end)
    def("C_MythicPlus.GetRunHistory", function(previous, incomplete, seasonOnly)
        local runs = {}
        for _, r in ipairs(CM().history or {}) do
            if (previous or r.thisWeek) and (incomplete or r.completed) and (not seasonOnly or r.season == CM().season) then
                runs[#runs + 1] = copy(r)
            end
        end
        return runs
    end)
    def("C_MythicPlus.GetSeasonBestForMap", function(id)
        local m = CM().maps[id] or {}
        return copy(m.inTime), copy(m.overtime)
    end)
    def("C_MythicPlus.GetSeasonBestAffixScoreInfoForMap", function(id)
        local m = CM().maps[id]
        if m and m.affixScores and m.bestOverallScore then return copy(m.affixScores), m.bestOverallScore end
    end)
    def("C_MythicPlus.RequestMapInfo", function() fire("CHALLENGE_MODE_MAPS_UPDATE") end)
    def("C_MythicPlus.RequestCurrentAffixes", function() fire("MYTHIC_PLUS_CURRENT_AFFIX_UPDATE") end)
    def("C_ChallengeMode.RequestLeaders", function(id)
        if CM().maps[id] then fire("CHALLENGE_MODE_LEADERS_UPDATE") end
    end)
    def("C_ChallengeMode.GetGuildLeaders", function() if CM().guildLeaders then return copy(CM().guildLeaders) end end)
    def("C_ChallengeMode.GetMapScoreInfo", function() if CM().mapScores then return copy(CM().mapScores) end end)
    def("C_ChallengeMode.GetChallengeCompletionInfo", function() return copy(CM().completion) end)
    def("C_ChallengeMode.GetChallengeModeMapTimes", function(id) return copy((CM().maps[id] or {}).times or {}) end)
    def("C_ChallengeMode.GetPowerLevelDamageHealthMod", function(level)
        local mod = (CM().modifiers or {})[level]
        if mod then return mod.damage, mod.health end
    end)
    def("C_ChallengeMode.GetDeathCount", function()
        local a = CM().active
        if a then return a.deaths or 0, a.timeLost or 0 end
    end)
    -- The owned challenge ID indexes GetMapUIInfo. Its mapID identifies the actual instance.
    do
        local function instanceID(k)
            local map = k and CM().maps[k.mapID]
            return map and map.mapID
        end
        local function usable(k)
            local instance = C() and C().instance
            return k and k.mapID and not d["C_ChallengeMode.IsChallengeModeActive"]()
                and (not instance or not instance.instanceID or not instanceID(k) or instanceID(k) == instance.instanceID)
        end
        def("C_MythicPlus.GetOwnedKeystoneMapID", function()
            local id = instanceID(S.keystone)
            if id then return id end
        end)
        def("C_ChallengeMode.CanUseKeystoneInCurrentMap", function(loc)
            local item, kind = itemAt(loc)
            local k = S.keystone
            return item ~= nil and kind == "bag" and k ~= nil and item.id == k.itemID and instanceID(k) ~= nil
                and C().instance ~= nil and C().instance.instanceID ~= nil and usable(k)
        end)
        -- ChallengesKeystoneFrameMixin:OnHide closes the receptacle and clears its contents separately.
        def("C_ChallengeMode.CloseKeystoneFrame", function() CM().frameOpen = false end)
        def("C_ChallengeMode.SlotKeystone", function()
            local k = S.keystone
            if CM().frameOpen ~= false and usable(k) and not CM().slotted then
                CM().slotted = copy(k)
                fire("CHALLENGE_MODE_KEYSTONE_SLOTTED", k.mapID)
            end
        end)
        def("C_ChallengeMode.ClearKeystone", function() CM().slotted = nil end)
        def("C_ChallengeMode.RemoveKeystone", function()
            if not CM().slotted then return false end
            CM().slotted = nil
            return true
        end)
        def("C_ChallengeMode.StartChallengeMode", function()
            local c = CM()
            if c.frameOpen == false or not usable(c.slotted) then return false end
            c.active, c.slotted, c.completion = c.slotted, nil, nil
            fire("CHALLENGE_MODE_START", c.active.mapID)
            return true
        end)
        def("C_ChallengeMode.IsChallengeModeResettable", function()
            return d["C_ChallengeMode.IsChallengeModeActive"]() and CM().resettable ~= false
        end)
        def("C_ChallengeMode.Reset", function()
            if not d["C_ChallengeMode.IsChallengeModeResettable"]() then return end
            local active = CM().active
            S.challengeMode, CM().active = false, nil
            if active then fire("CHALLENGE_MODE_RESET", active.mapID) end
        end)
    end

    -- ===== Azerite, scenarios, Battle.net =====
    local function azeriteLocation(a) return a and (a.location or { bagID = a.bagID or 0, slotIndex = a.slotIndex or 1 }) or nil end
    def("C_AzeriteItem.FindActiveAzeriteItem", function() return azeriteLocation(S.azerite) end)
    def("C_AzeriteItem.IsAzeriteItemAtMaxLevel", function() local a = S.azerite; return a and (a.level or 0) >= (a.maxLevel or 50) or false end)
    def("C_AzeriteItem.GetAzeriteItemXPInfo", function() local a = S.azerite; if a then return a.xp or 0, a.totalLevelXP or 0 end end)
    def("C_AzeriteItem.GetPowerLevel", function() local a = S.azerite; if a then return a.level or 0 end end)
    def("C_AzeriteItem.IsAzeriteItemEnabled", function() local a = S.azerite; return a and a.enabled ~= false or false end)
    do
        -- AzeriteItem and AzeriteEmpoweredItem documentation. Preview data
        -- belongs to the item ID, but selections travel with the physical item.
        local setAzerite = capi.areas.azerite
        local activeItem
        local function eventLocation(loc)
            local kind, a, b = locOf(loc)
            if kind == "bag" and type(a) == "number" and a % 1 == 0 and nonnegativeInteger(b) and b > 0 then
                return _G.ItemLocation:CreateFromBagAndSlot(a, b)
            end
            if kind == "equip" and nonnegativeInteger(a) and a > 0 then
                return _G.ItemLocation:CreateFromEquipmentSlot(a)
            end
        end
        capi.areas.azerite = function(v)
            if v == false then activeItem = nil; return setAzerite(v) end
            assert(type(v) == "table" and (v.xp == nil or nonnegativeInteger(v.xp))
                and (v.level == nil or nonnegativeInteger(v.level)), "azerite needs valid xp and level or false")
            local unlocked = {}
            if v.unlockedEmpoweredItemsInfo ~= nil then
                checkedList(v.unlockedEmpoweredItemsInfo, function(row)
                    return type(row) == "table" and nonnegativeInteger(row.tierIndex) and row.tierIndex > 0
                        and eventLocation(row.unlockedItem) ~= nil
                end, "azerite.unlockedEmpoweredItemsInfo needs item locations and tier indices")
                for i, row in ipairs(v.unlockedEmpoweredItemsInfo) do
                    unlocked[i] = { unlockedItem = eventLocation(row.unlockedItem), tierIndex = row.tierIndex }
                end
            end
            local before, previous = S.azerite, activeItem
            local loc = eventLocation(azeriteLocation(v))
            activeItem = v.enabled ~= false and itemAt(loc) or nil
            if activeItem and v.itemID ~= nil and v.itemID ~= activeItem.id then activeItem = nil end
            local events = setAzerite(v)
            if not before or not activeItem or activeItem ~= previous then return events end
            if before.xp ~= nil and v.xp ~= nil and before.xp ~= v.xp then
                events[#events + 1] = { "AZERITE_ITEM_EXPERIENCE_CHANGED", loc, before.xp, v.xp, n = 4 }
            end
            if before.level ~= nil and v.level ~= nil and before.level ~= v.level then
                events[#events + 1] = { "AZERITE_ITEM_POWER_LEVEL_CHANGED", eventLocation(loc), before.level, v.level,
                    unlocked, activeItem.id, n = 6 }
            end
            return events
        end
        local function az() return S.azerite or {} end
        local function heart(loc)
            if not S.azerite then return false end
            local kind, slot, index = locOf(loc)
            local ak, as, ai = locOf(d["C_AzeriteItem.FindActiveAzeriteItem"]())
            return kind ~= nil and kind == ak and slot == as and index == ai
        end
        def("C_AzeriteItem.HasActiveAzeriteItem", function() return not not S.azerite end)
        def("C_AzeriteItem.IsAzeriteItem", heart)
        def("C_AzeriteItem.GetUnlimitedPowerLevel", function(loc)
            if heart(loc) then return az().unlimitedLevel or az().level or 0 end
        end)
        def("C_AzeriteItem.IsUnlimitedLevelingUnlocked", function() return az().unlimitedUnlocked == true end)
        def("C_AzeriteItem.IsAzeriteItemByID", function(info)
            local id = itemId(info)
            local item = itemAt(d["C_AzeriteItem.FindActiveAzeriteItem"]())
            return id ~= nil and id == (az().itemID or (item and item.id))
        end)
        local function emp(name, fn) def("C_AzeriteEmpoweredItem." .. name, fn) end
        local function catalog(id)
            local data = (az().empoweredItems or {})[itemId(id)]
            if data == true then return {} end
            return data
        end
        local function tiers(id, class)
            local data = catalog(id) or {}
            return (data.classTiers or {})[class or az().classID] or data.tiers or {}
        end
        local function piece(loc)
            local item = itemAt(loc)
            if item and catalog(item.id) then return item end
        end
        local function power(id) return (az().powers or {})[id] end
        local function available(id, spec)
            local p = power(id)
            if not p then return false end
            if not p.specs then return true end
            for _, s in ipairs(p.specs) do if s.specID == spec then return true end end
            return false
        end
        local function choice(loc, wanted)
            local item = piece(loc)
            if not item or item.locked or az().enabled == false or az().canSelect == false then return end
            for _, t in ipairs(tiers(item.id)) do
                if (t.unlockLevel or 0) <= (az().level or 0) then
                    local selected, found = false, false
                    for _, id in ipairs(t.azeritePowerIDs or {}) do
                        if (item.selectedPowers or {})[id] then selected = true end
                        if wanted == nil or wanted == id then found = true end
                    end
                    if not selected and found then return item end
                end
            end
        end
        emp("IsAzeriteEmpoweredItemByID", function(id) return not not catalog(id) end)
        emp("IsAzeriteEmpoweredItem", function(loc) return piece(loc) ~= nil end)
        emp("IsHeartOfAzerothEquipped", function() return heart({ equipmentSlotIndex = 2 }) end)
        emp("IsAzeritePreviewSourceDisplayable", function(id, class) return #tiers(id, class) > 0 end)
        emp("GetAllTierInfoByItemID", function(id, class) return copy(tiers(id, class)) end)
        emp("GetAllTierInfo", function(loc) return copy(tiers((piece(loc) or {}).id)) end)
        emp("GetPowerInfo", function(id)
            local p = power(id)
            if p then return { azeritePowerID = id, spellID = p.spellID } end
        end)
        emp("GetPowerText", function(loc, id, level)
            local row = ((power(id) or {}).text or {})[level]
            if piece(loc) and row then return copy(row) end
        end)
        emp("GetSpecsForPower", function(id)
            local p = power(id)
            if p and p.specs then return copy(p.specs) end
        end)
        emp("IsPowerAvailableForSpec", available)
        emp("HasBeenViewed", function(loc) return (piece(loc) or {}).azeriteViewed == true end)
        emp("SetHasBeenViewed", function(loc)
            local item = piece(loc)
            if item then item.azeriteViewed = true end
        end)
        emp("IsPowerSelected", function(loc, id) return ((piece(loc) or {}).selectedPowers or {})[id] == true end)
        emp("CanSelectPower", function(loc, id) return id ~= nil and choice(loc, id) ~= nil end)
        emp("HasAnyUnselectedPowers", function(loc) return choice(loc) ~= nil end)
        emp("SelectPower", function(loc, id)
            local item = id and choice(loc, id)
            if not item then return false end
            item.selectedPowers = item.selectedPowers or {}
            item.selectedPowers[id] = true
            fire("AZERITE_EMPOWERED_ITEM_SELECTION_UPDATED", loc)
            return true
        end)
        emp("GetAzeriteEmpoweredItemRespecCost", function() return az().respecCost or 0 end)
        emp("ConfirmAzeriteEmpoweredItemRespec", function(loc)
            local item = piece(loc)
            if item and not item.locked and az().canRespec and next(item.selectedPowers or {}) then
                item.selectedPowers = {}
                fire("AZERITE_EMPOWERED_ITEM_SELECTION_UPDATED", loc)
            end
        end)
        -- Blizzard_AzeriteEssenceUI uses milestone IDs for queries, slot
        -- numbers for activation events, and a separate pending cursor.
        local function api(name, fn) def("C_AzeriteEssence." .. name, fn) end
        local function find(rows, id)
            for _, row in ipairs(rows or {}) do if row.ID == id then return row end end
        end
        local function milestone(id) return find(az().milestones, id) end
        local function count(usable)
            local n = 0
            for _, row in ipairs(az().essences or {}) do
                if row.unlocked and (not usable or row.valid) then n = n + 1 end
            end
            return n
        end
        local function slotted(id) return (az().slotted or {})[id] end
        local function permitted() return az().enabled ~= false and az().canActivate ~= false end
        local function canActivate(id, mid)
            local e, m = find(az().essences, id), milestone(mid)
            return permitted() and e ~= nil and e.unlocked == true and e.valid == true and m ~= nil
                and m.slot ~= nil and m.unlocked == true and slotted(mid) ~= id
        end
        local function pending(id)
            if not S.azerite or az().pendingEssence == id then return end
            az().pendingEssence = id
            fire("PENDING_AZERITE_ESSENCE_CHANGED", id)
        end
        api("GetMilestoneInfo", function(id)
            local m = milestone(id)
            if m then return copy(m) end
        end)
        api("GetMilestoneSpell", function(id)
            local spell = (az().milestoneSpells or {})[id]
            if spell then return spell end
        end)
        api("GetEssenceHyperlink", function(id, rank) return ((az().essenceLinks or {})[id] or {})[rank] or "" end)
        api("GetNumUnlockedEssences", function() return count(false) end)
        api("GetNumUsableEssences", function() return count(true) end)
        api("IsAtForge", function() return az().atForge == true end)
        api("CloseForge", function()
            if az().atForge then az().atForge = false; pending(nil); fire("AZERITE_ESSENCE_FORGE_CLOSE") end
        end)
        api("UnlockMilestone", function(id)
            local m = milestone(id)
            if m and m.canUnlock and not m.unlocked and (m.requiredLevel or 0) <= (az().level or 0) then
                m.unlocked, m.canUnlock = true, false
                fire("AZERITE_ESSENCE_MILESTONE_UNLOCKED", id)
                fire("AZERITE_ESSENCE_UPDATE")
            end
        end)
        api("SetPendingActivationEssence", function(id) if find(az().essences, id) then pending(id) end end)
        api("ClearPendingActivationEssence", function() pending(nil) end)
        api("GetPendingActivationEssence", function() return az().pendingEssence or 0 end)
        api("HasPendingActivationEssence", function() return az().pendingEssence ~= nil end)
        api("HasNeverActivatedAnyEssences", function() return not az().activated and not next(az().slotted or {}) end)
        api("CanActivateEssence", canActivate)
        api("CanDeactivateEssence", function(mid) return permitted() and slotted(mid) ~= nil end)
        api("ActivateEssence", function(id, mid)
            local m = milestone(mid)
            if not m or not m.slot then return end
            if not canActivate(id, mid) then fire("AZERITE_ESSENCE_ACTIVATION_FAILED", m.slot, id); return end
            local a = az()
            a.slotted, a.activated = a.slotted or {}, true
            for other, active in pairs(a.slotted) do if active == id then a.slotted[other] = nil end end
            a.slotted[mid] = id
            pending(nil)
            fire("AZERITE_ESSENCE_ACTIVATED", m.slot, id)
            fire("AZERITE_ESSENCE_UPDATE")
        end)
        def("C_AzeriteEssence.CanOpenUI", function()
            local a = S.azerite
            return a and a.enabled ~= false and a.canOpenUI == true or false
        end)
        def("C_AzeriteEssence.GetEssences", function() if S.azerite then return copy(S.azerite.essences or {}) end end)
        def("C_AzeriteEssence.GetMilestones", function() if S.azerite then return copy(S.azerite.milestones or {}) end end)
        def("C_AzeriteEssence.GetEssenceInfo", function(id)
            for _, e in ipairs((S.azerite or {}).essences or {}) do if e.ID == id then return copy(e) end end
        end)
        def("C_AzeriteEssence.GetMilestoneEssence", function(id)
            local essence = ((S.azerite or {}).slotted or {})[id]
            if essence then return essence end
        end)
    end

    -- Expansion-specific character data. Catalogs are ordered, while learned ranks are keyed by ID.
    area("progression", nil, {})
    if client == "forever" then
        local setProgression = capi.areas.progression
        local function checkLevels(levels)
            if levels == nil then return end
            assert(type(levels) == "table", "level squish needs a level map")
            for before, after in pairs(levels) do
                assert(nonnegativeInteger(before) and nonnegativeInteger(after), "level squish needs nonnegative levels")
            end
        end
        -- RemixArtifactUIDocumentation and RemixArtifactFrameMixin:OnHide.
        -- Closing the selection does not change the equipped slots or camera catalog.
        local function checkRemix(r)
            local function id(v) return nonnegativeInteger(v) and v > 0 end
            assert(type(r) == "table" and (r.slots == nil or type(r.slots) == "table")
                and (r.appearances == nil or type(r.appearances) == "table"), "remixArtifact needs a snapshot")
            for slot, enabled in pairs(r.slots or {}) do
                assert(id(slot) and type(enabled) == "boolean", "remixArtifact needs boolean slots")
            end
            for key, a in pairs(r.appearances or {}) do
                assert(id(key) and type(a) == "table" and id(a.uiCameraID)
                    and (a.altHandUICameraID == nil or id(a.altHandUICameraID)), "remixArtifact needs camera IDs")
            end
            local c = r.current
            if c == nil then return end
            assert(type(c) == "table" and id(c.itemID) and id(c.artifactAppearanceID)
                and nonnegativeInteger(c.appearanceModID) and type(c.altOnTop) == "boolean", "remixArtifact needs item details")
            for _, key in ipairs({ "altItemID", "itemAppearanceID", "altItemAppearanceID", "specIndex", "traitTreeID" }) do
                assert(c[key] == nil or id(c[key]), "remixArtifact needs a positive " .. key)
            end
            local a = c.art
            assert(a == nil or type(a) == "table" and type(a.textureKit) == "string" and type(a.titleName) == "string"
                and nonnegativeInteger(a.uiModelSceneID) and nonnegativeInteger(a.spellVisualKitID), "remixArtifact needs art details")
        end
        local function remix(name, read)
            local path = "C_RemixArtifactUI." .. name
            def(path, function(...)
                local r = S.progression.remixArtifact
                if r then return read(r, r.current, ...) end
                if st.onDefault then st.onDefault(path, ...) end
                if name == "GetArtifactItemInfo" then return 0, nil, 0, 0, nil, nil, false end
                if name == "GetAppearanceInfoByID" then return 0, nil end
            end)
        end
        remix("GetCurrArtifactItemID", function(_, c) return c and c.itemID end)
        remix("GetCurrItemSpecIndex", function(_, c) return c and c.specIndex end)
        remix("GetCurrTraitTreeID", function(_, c) return c and c.traitTreeID end)
        remix("GetArtifactItemInfo", function(_, c)
            if c then return c.itemID, c.altItemID, c.artifactAppearanceID, c.appearanceModID,
                c.itemAppearanceID, c.altItemAppearanceID, c.altOnTop end
        end)
        remix("GetArtifactArtInfo", function(_, c) if c and c.art then return copy(c.art) end end)
        remix("GetAppearanceInfoByID", function(r, _, id)
            local a = r.appearances and r.appearances[id]
            if a then return a.uiCameraID, a.altHandUICameraID end
        end)
        remix("ItemInSlotIsRemixArtifact", function(r, _, slot) return r.slots ~= nil and r.slots[slot] == true end)
        remix("ClearRemixArtifactItem", function(r) r.current = nil end)
        capi.areas.progression = function(v)
            if v == false then return setProgression(v) end
            assert(type(v) == "table", "progression needs a table or false")
            assert(v.showIslandsWeeklyPOI == nil or type(v.showIslandsWeeklyPOI) == "boolean",
                "progression.showIslandsWeeklyPOI needs a boolean")
            assert(v.activeTimerunningSeasonID == nil or nonnegativeInteger(v.activeTimerunningSeasonID),
                "progression.activeTimerunningSeasonID needs a nonnegative season ID")
            if v.remixArtifact ~= nil then checkRemix(v.remixArtifact) end
            local squish = v.levelSquish
            if squish ~= nil then
                assert(type(squish) == "table" and (squish.followersByCap == nil or type(squish.followersByCap) == "table"),
                    "level squish needs player and follower conversions")
                checkLevels(squish.player)
                for cap, levels in pairs(squish.followersByCap or {}) do
                    assert(nonnegativeInteger(cap), "level squish needs a nonnegative follower cap")
                    checkLevels(levels)
                end
            end
            local choice
            for _, covenant in ipairs(v.covenants or {}) do
                if covenant.ID == v.covenantID and nonnegativeInteger(covenant.ID) and covenant.ID > 0 then choice = covenant.ID end
                if covenant.callings ~= nil then
                    assert(type(covenant.callings) == "table", "covenant callings need BountyInfo by slot")
                    for slot, row in pairs(covenant.callings) do
                        assert(nonnegativeInteger(slot) and slot > 0 and type(row) == "table"
                            and nonnegativeInteger(row.questID) and row.questID > 0 and nonnegativeInteger(row.factionID)
                            and nonnegativeInteger(row.icon) and nonnegativeInteger(row.numObjectives)
                            and (row.turninRequirementText == nil or type(row.turninRequirementText) == "string"),
                            "covenant callings need BountyInfo by slot")
                    end
                end
            end
            local previous = S.progression.covenantID
            local events = setProgression(v)
            if choice and previous ~= choice then events[#events+1] = { "COVENANT_CHOSEN", choice, n = 2 } end
            return events
        end
        -- TimerunningUtil reads the client feature season independently of the player's season.
        def("C_TimerunningUI.GetActiveTimerunningSeasonID", function()
            return S.progression.activeTimerunningSeasonID or 0
        end)
        def("C_LevelSquish.ConvertPlayerLevel", function(level)
            return ((S.progression.levelSquish or {}).player or {})[level]
        end)
        def("C_LevelSquish.ConvertFollowerLevel", function(level, cap)
            local conversions = (S.progression.levelSquish or {}).followersByCap or {}
            return (conversions[cap] or {})[level]
        end)
        -- PartyPoseUIDocumentation returns a record by pose ID or by map ID.
        -- The panels query extra action availability separately from the button label.
        local function findPartyPose(field, id)
            local rows = S.progression.partyPoses
            if type(id) ~= "number" or type(rows) ~= "table" then return end
            local found
            for _, row in ipairs(rows) do
                if type(row) == "table" and type(row.partyPoseID) == "number"
                    and type(row.mapID) == "number" and row[field] == id then
                    if found then return end
                    found = row
                end
            end
            return found
        end
        local function partyPoseInfo(field, id)
            local row = copy(findPartyPose(field, id))
            if row then
                row.hasExtraAction = nil
                return row
            end
        end
        def("C_PartyPose.GetPartyPoseInfoByID", function(id) return partyPoseInfo("partyPoseID", id) end)
        def("C_PartyPose.GetPartyPoseInfoByMapID", function(id) return partyPoseInfo("mapID", id) end)
        local function hasPartyPoseExtraAction(id)
            local row = findPartyPose("partyPoseID", id)
            return row ~= nil and row.hasExtraAction == true
        end
        def("C_PartyPose.HasExtraAction", hasPartyPoseExtraAction)
        def("C_PartyPose.ExtraAction", function(id)
            if hasPartyPoseExtraAction(id) then S.partyPoseExtraActionRequest = id end
        end)
        -- IslandsQueueUI sends a difficulty or its preview reward quest ID.
        local function islandDifficulty(field, id)
            if not nonnegativeInteger(id) or id == 0
                or not _G.C_PlayerInteractionManager.IsValidNPCInteraction(_G.Enum.PlayerInteractionType.IslandQueue) then
                return false
            end
            for _, row in ipairs(_G.C_IslandsQueue.GetIslandDifficultyInfo()) do
                if row[field] == id then return true end
            end
            return false
        end
        def("C_IslandsQueue.QueueForIsland", function(id)
            if islandDifficulty("difficultyId", id) then C().interaction.requestedDifficultyID = id end
        end)
        def("C_IslandsQueue.RequestPreloadRewardData", function(id)
            if islandDifficulty("previewRewardQuestId", id) then _G.C_TaskQuest.RequestPreloadRewardData(id) end
        end)
    end
    do
        def("PlayerGetTimerunningSeasonID", function() return S.progression.timerunningSeasonID end)
        def("PlayerIsTimerunning", function() return (S.progression.timerunningSeasonID or 0) > 0 end)
        def("C_IslandsQueue.GetIslandsWeeklyQuestID", function() return S.progression.islandsWeeklyQuestID end)
        def("ShouldShowIslandsWeeklyPOI", function() return S.progression.showIslandsWeeklyPOI == true end)
        local function artifact()
            local c = C()
            local item = c and c.equipment[16]
            if item and item.quality == 6 then return item.artifact or {}, item end
        end
        local function artifactInfo(a, item)
            if a then
                return item.id, a.altItemID, item.name, item.icon, a.xp or 0, a.pointsSpent or 0, item.quality,
                    a.artifactAppearanceID, a.appearanceModID, a.itemAppearanceID, a.altItemAppearanceID, a.altOnTop == true, a.tier or 0
            end
        end
        def("C_ArtifactUI.GetEquippedArtifactInfo", function() return artifactInfo(artifact()) end)
        def("C_ArtifactUI.IsEquippedArtifactMaxed", function()
            local a = artifact()
            return a and a.maxPoints and (a.pointsSpent or 0) >= a.maxPoints or false
        end)
        def("C_ArtifactUI.GetCostForPointAtRank", function(rank, tier)
            return ((S.progression.artifactCosts or {})[tier] or {})[rank] or 0
        end)
        -- ArtifactUIDocumentation and Blizzard_ArtifactUI. A preview can
        -- inspect a bag item while the equipped item remains unchanged.
        do
            local function api(k, f) def("C_ArtifactUI." .. k, f) end
            local function ui() return S.progression.artifactUI or {} end
            local function located(loc)
                local it = itemAt(loc)
                if it and it.quality == 6 then return it.artifact or {}, it end
            end
            local function view() return located(ui().location) end
            local function respec() return located(ui().respecLocation) end
            local function equipped()
                local _, it = view()
                local _, main = artifact()
                return it ~= nil and it == main
            end
            local function atForge() return ui().atForge == true end
            local function disabled() local _, it = view(); return it ~= nil and it.artifactDisabled == true end
            local function art(a) if a and a.art then return copy(a.art) end end
            api("IsArtifactItem", function(loc) return located(loc) ~= nil end)
            api("IsViewedArtifactEquipped", equipped)
            api("IsArtifactDisabled", disabled)
            api("IsAtForge", atForge)
            api("IsMaxedByRulesOrEffect", function() return (view() or {}).effectivelyMaxed == true end)
            api("GetArtifactInfo", function() return artifactInfo(view()) end)
            api("GetRespecArtifactInfo", function() return artifactInfo(respec()) end)
            api("GetArtifactItemID", function() local _, it = view(); if it then return it.id end end)
            api("GetEquippedArtifactItemID", function() local _, it = artifact(); if it then return it.id end end)
            api("GetArtifactTier", function() local a = view(); if a then return a.tier or 0 end; return nil end)
            api("GetArtifactArtInfo", function() return art(view()) end)
            api("GetEquippedArtifactArtInfo", function() return art(artifact()) end)
            api("GetRespecArtifactArtInfo", function() return art(respec()) end)
            api("GetNumObtainedArtifacts", function() return ui().obtained or (artifact() and 1 or 0) end)
            api("GetArtifactXPRewardTargetInfo", function(category)
                local target = (ui().targets or {})[category]
                if target then return target.name, target.icon end
            end)
            api("Clear", function()
                local u = ui()
                u.location, u.preview, u.atForge, u.camera, u.rotation = nil, nil, nil, nil, nil
            end)
            api("SetForgeCamera", function() if atForge() then ui().camera = true end end)
            api("ClearForgeCamera", function() ui().camera, ui().rotation = nil, nil end)
            api("GetForgeRotation", function() local r = ui().rotation or {}; return r[1] or 0, r[2] or 0, r[3] or 0 end)
            api("SetForgeRotation", function(x, y, z)
                if ui().camera and not ui().suppressRotation then ui().rotation = { x, y, z } end
            end)
            api("ShouldSuppressForgeRotation", function() return ui().suppressRotation == true end)
            local function sets() return (view() or {}).appearanceSets or {} end
            local function find(id)
                for _, set in ipairs(sets()) do
                    for _, row in ipairs(set.appearances or {}) do
                        if row.artifactAppearanceID == id then return row, set end
                    end
                end
            end
            local function appearance(r)
                if r then
                    local swatch = r.swatchColor or {}
                    return r.artifactAppearanceID, r.appearanceName, r.displayIndex, r.unlocked == true, r.failureDescription,
                        r.uiCameraID, r.altHandCameraID, swatch.r, swatch.g, swatch.b, r.modelOpacity, r.modelSaturation, r.obtainable == true
                end
            end
            api("GetNumAppearanceSets", function() return #sets() end)
            api("GetAppearanceSetInfo", function(i)
                local s = sets()[i]
                if s then return s.artifactAppearanceSetID, s.appearanceSetName, s.appearanceSetDescription, #(s.appearances or {}) end
            end)
            api("GetAppearanceInfo", function(i, j) return appearance(((sets()[i] or {}).appearances or {})[j]) end)
            api("GetAppearanceInfoByID", function(id)
                local row, set = find(id)
                if row then return set.artifactAppearanceSetID, appearance(row) end
            end)
            api("SetPreviewAppearance", function(id) if not id or find(id) then ui().preview = id end end)
            api("GetPreviewAppearance", function() return ui().preview end)
            api("SetAppearance", function(id)
                local row = find(id)
                if atForge() and row and row.unlocked and not disabled() then
                    view().artifactAppearanceID = id
                    fire("ARTIFACT_UPDATE", false)
                end
            end)
            local function cost(rank, tier) return ((S.progression.artifactCosts or {})[tier] or {})[rank] end
            local function total(start, n, tier)
                local sum = 0
                for rank = start - 1, start + n - 2 do
                    local value = cost(rank, tier)
                    if not value then return end
                    sum = sum + value
                end
                return sum
            end
            local function power(id) return ((view() or {}).powers or {})[id] end
            api("GetTotalPowerCost", total)
            api("GetPointsRemaining", function() return (view() or {}).xp or 0 end)
            api("GetTotalPurchasedRanks", function() return (view() or {}).pointsSpent or 0 end)
            api("GetPowers", function() local a = view(); if a then return copy(a.powerIDs or {}) end end)
            api("GetPowerInfo", function(id)
                local row, a = power(id), view()
                if row then
                    local p = copy(row)
                    p.cost = p.cost or cost(a.pointsSpent or 0, a.tier or 0)
                    return p
                end
            end)
            api("IsPowerKnown", function(id) return ((power(id) or {}).currentRank or 0) > 0 end)
            api("GetPowerLinks", function(id) return copy(((view() or {}).links or {})[id] or {}) end)
            api("GetPowerHyperlink", function(id) return ((view() or {}).hyperlinks or {})[id] or "" end)
            api("GetMetaPowerInfo", function()
                local m = (view() or {}).meta or {}
                return m.spellID or 0, m.powerCost or 0, m.currentRank or 0
            end)
            api("AddPower", function(id)
                local a, p = view(), power(id)
                if not p or disabled() or not equipped() or not atForge() or a.effectivelyMaxed or p.prereqsMet == false then return false end
                local spent, rank = a.pointsSpent or 0, p.currentRank or 0
                local price = p.cost or cost(spent, a.tier or 0)
                if not price or price > (a.xp or 0) or rank >= (p.maxRank or 1) or (a.maxPoints and spent >= a.maxPoints) then return false end
                a.xp, a.pointsSpent, p.currentRank = (a.xp or 0) - price, spent + 1, rank + 1
                fire("ARTIFACT_UPDATE", false)
                fire("ARTIFACT_XP_UPDATE")
                return true
            end)
            api("GetRespecCost", function() return ui().respecCost or 0 end)
            api("CheckRespecNPC", function() return respec() ~= nil and ui().respecNPC == true end)
            api("ConfirmRespec", function()
                local a = respec()
                if not a or not ui().respecNPC then return end
                local refund = total(1, a.pointsSpent or 0, a.tier or 0)
                if not refund then return end
                local balance = (a.xp or 0) + refund - (ui().respecCost or 0)
                if balance < 0 then return end
                for _, p in pairs(a.powers or {}) do p.currentRank = p.bonusRanks or 0 end
                a.xp, a.pointsSpent, ui().respecNPC = balance, 0, false
                fire("ARTIFACT_UPDATE", false)
                fire("ARTIFACT_XP_UPDATE")
            end)
            local function slots(a) return (a or {}).relicSlots or {} end
            local function count(a, unlocked)
                local n = 0
                for _, slot in ipairs(slots(a)) do if not unlocked or not slot.lockedReason then n = n + 1 end end
                return n
            end
            local function relic(id) return (ui().relics or {})[itemId(id)] end
            local function info(r) if r then return r.name, r.icon, r.slotTypeName, r.link end end
            local function installed(a, i) return relic((slots(a)[i] or {}).itemID) end
            local function matches(id, slot, unlocked)
                local r = relic(id)
                return r ~= nil and slot ~= nil and r.slotTypeName == slot.slotTypeName and (not unlocked or not slot.lockedReason)
            end
            local function cursor(i)
                local cur = C().cursor
                if cur and cur.type == "item" and cur.from and cur.from.bag and matches(cur.id, slots(view())[i], true) then
                    local it = st.character.cursorSource(cur, false)
                    if it and not it.locked and (cur.split or it.count or 1) == 1 then return cur end
                end
            end
            api("GetNumRelicSlots", function(only) return count(view(), only) end)
            api("GetEquippedArtifactNumRelicSlots", function(only) return count(artifact(), only) end)
            api("GetRelicInfo", function(i) return info(installed(view(), i)) end)
            api("GetEquippedArtifactRelicInfo", function(i) return info(installed(artifact(), i)) end)
            api("GetRelicInfoByItemID", function(id) return info(relic(id)) end)
            api("GetRelicSlotType", function(i) local slot = slots(view())[i]; if slot then return slot.slotTypeName end end)
            api("GetRelicLockedReason", function(i) return (slots(view())[i] or {}).lockedReason end)
            api("GetEquippedRelicLockedReason", function(i) return (slots(artifact())[i] or {}).lockedReason end)
            api("GetItemLevelIncreaseProvidedByRelic", function(id) local r = relic(id); if r then return r.itemLevelIncrease end end)
            api("GetPowersAffectedByRelic", function(i) return unpack((installed(view(), i) or {}).powerIDs or {}) end)
            api("GetPowersAffectedByRelicItemLink", function(id) return unpack((relic(id) or {}).powerIDs or {}) end)
            api("DoesEquippedArtifactHaveAnyRelicsSlotted", function()
                for _, slot in ipairs(slots(artifact())) do if slot.itemID then return true end end
                return false
            end)
            api("CanApplyArtifactRelic", function(id, only)
                for _, slot in ipairs(slots(artifact())) do if matches(id, slot, only) then return true end end
                return false
            end)
            api("CanApplyRelicItemIDToSlot", function(id, i) return matches(id, slots(view())[i], true) end)
            api("CanApplyRelicItemIDToEquippedArtifactSlot", function(id, i) return matches(id, slots(artifact())[i], true) end)
            api("CanApplyCursorRelicToSlot", function(i) return cursor(i) ~= nil end)
            api("ApplyCursorRelicToSlot", function(i)
                local cur = cursor(i)
                if not cur or not st.character.cursorSource(cur, true) then return end
                slots(view())[i].itemID, C().cursor = cur.id, nil
                S.locked[key("bag", cur.from.bag, cur.from.slot)] = nil
                fire("CURSOR_CHANGED")
                fire("BAG_UPDATE", cur.from.bag)
                fire("ARTIFACT_UPDATE", false)
            end)
        end
        -- Blizzard_StatusTrackingBar/Mainline/ArtifactBar.lua uses the number already spent as the rank.
        def("ArtifactBarGetNumArtifactTraitsPurchasableFromXP", function(spent, xp, tier)
            local cost = global("C_ArtifactUI.GetCostForPointAtRank")
            local rank, nextCost = spent, cost(spent, tier)
            while nextCost > 0 and xp >= nextCost do
                rank, xp = rank + 1, xp - nextCost
                nextCost = cost(rank, tier)
            end
            return rank - spent, xp, nextCost
        end)
        local function covenant(id)
            for _, row in ipairs(S.progression.covenants or {}) do if row.ID == id then return row end end
        end
        def("C_Covenants.GetActiveCovenantID", function() return S.progression.covenantID or 0 end)
        def("C_Covenants.GetCovenantIDs", function()
            local ids = {}
            for i, row in ipairs(S.progression.covenants or {}) do ids[i] = row.ID end
            return ids
        end)
        def("C_Covenants.GetCovenantData", function(id)
            local row = copy(covenant(id))
            if row then row.activeSoulbindID, row.callingsUnlocked, row.callings = nil, nil, nil; return row end
        end)
        def("C_CovenantCallings.AreCallingsUnlocked", function()
            return (covenant(S.progression.covenantID) or {}).callingsUnlocked == true
        end)
        if client == "forever" then
            -- The stock calling panel reads BountyInfo by slot, including holes.
            def("C_CovenantCallings.RequestCallings", function()
                local rows = (covenant(S.progression.covenantID) or {}).callings
                if rows then fire("COVENANT_CALLINGS_UPDATED", copy(rows)) end
            end)
            -- CovenantSanctumDocumentation and AnimaDiversionUIDocumentation.
            -- Keep these reads beside the existing Sanctum trait snapshot.
            local function record(v) return type(v) == "table" and v or {} end
            local function sanctum() return record(record((C() or {}).traits).covenantSanctum) end
            local function diversion() return record(sanctum().animaDiversion) end
            for name, field in pairs({
                CanAccessReservoir = "canAccessReservoir", CanDepositAnima = "canDepositAnima",
                HasMaximumRenown = "hasMaximumRenown", IsPlayerInRenownCatchUpMode = "renownCatchUp",
                IsWeeklyRenownCapped = "weeklyRenownCapped",
            }) do
                def("C_CovenantSanctumUI." .. name, function() return sanctum()[field] == true end)
            end
            def("C_CovenantSanctumUI.GetAnimaInfo", function()
                local anima = record(sanctum().anima)
                return anima.currencyID or 0, anima.maxDisplayableValue or 0
            end)
            def("C_CovenantSanctumUI.GetFeatures", function() return copy(record(sanctum().features)) end)
            def("C_CovenantSanctumUI.GetSoulCurrencies", function() return copy(record(sanctum().soulCurrencies)) end)
            def("C_CovenantSanctumUI.GetRenownLevel", function() return sanctum().renownLevel or 0 end)
            def("C_CovenantSanctumUI.GetRenownLevels", function(id)
                return copy(record(record(sanctum().renownLevels)[id]))
            end)
            def("C_CovenantSanctumUI.GetRenownRewardsForLevel", function(id, level)
                local rewards = record(record(sanctum().renownRewards)[id])
                return copy(record(rewards[level]))
            end)
            local function position(p)
                if type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" then
                    return _G.CreateVector2D(p.x, p.y)
                end
            end
            def("C_AnimaDiversion.GetOriginPosition", function() return position(diversion().originPosition) end)
            def("C_AnimaDiversion.GetTextureKit", function() return diversion().textureKit end)
            def("C_AnimaDiversion.GetReinforceProgress", function() return diversion().reinforceProgress or 0 end)
            def("C_AnimaDiversion.GetAnimaDiversionNodes", function()
                local nodes = {}
                for _, row in ipairs(record(diversion().nodes)) do
                    local point = position(record(row).normalizedPosition)
                    if point then
                        local node = copy(row)
                        node.normalizedPosition = point
                        nodes[#nodes + 1] = node
                    end
                end
                return nodes
            end)
            -- The confirmation handlers send a request. The fixture records the call only.
            def("C_AnimaDiversion.SelectAnimaNode", function(talentID, temporary)
                local snapshot = diversion()
                if snapshot.traceSelection ~= true then return end
                local isSecret = _G.issecretvalue
                if isSecret and (isSecret(talentID) or isSecret(temporary)) then return end
                if not nonnegativeInteger(talentID) or talentID == 0 or type(temporary) ~= "boolean" then return end
                for _, row in ipairs(record(snapshot.nodes)) do
                    local node = record(row)
                    if node.talentID == talentID and position(node.normalizedPosition) then
                        S.animaSelectionRequest = { talentID = talentID, temporary = temporary }
                        return
                    end
                end
            end)
        end
        def("C_Soulbinds.GetActiveSoulbindID", function()
            return (covenant(S.progression.covenantID) or {}).activeSoulbindID or 0
        end)
        def("C_Soulbinds.GetSoulbindData", function(id) return copy((S.progression.soulbinds or {})[id]) end)
        def("C_Soulbinds.GetConduitCollectionData", function(id) return copy((S.progression.conduits or {})[id]) end)
        def("C_Soulbinds.GetConduitSpellID", function(id, rank) return ((S.progression.conduitSpells or {})[id] or {})[rank] or 0 end)
        -- SoulbindsDocumentation and Blizzard_SoulbindsTree. A pending move
        -- changes the displayed socket but preserves its installed value until commit.
        do
            local function api(name, fn) def("C_Soulbinds." .. name, fn) end
            local function bind(id) return (S.progression.soulbinds or {})[id] end
            local function nodes(id) return ((bind(id) or {}).tree or {}).nodes or {} end
            local function node(id)
                for key in pairs(S.progression.soulbinds or {}) do
                    for _, n in ipairs(nodes(key)) do if n.ID == id then return n, key end end
                end
            end
            local function conduit(id) return (S.progression.conduits or {})[id] end
            local function forItem(id)
                if id then
                    for _, row in pairs(S.progression.conduits or {}) do
                        if row.conduitItemID == id then return row end
                    end
                end
            end
            local function canActivate(id)
                local b = bind(id)
                if not b or not b.unlocked or not covenant(S.progression.covenantID) or b.covenantID ~= S.progression.covenantID then
                    return false, b and b.playerConditionReason
                end
                return true, nil
            end
            api("CanActivateSoulbind", canActivate)
            api("ActivateSoulbind", function(id)
                local owner = covenant(S.progression.covenantID)
                if canActivate(id) and owner.activeSoulbindID ~= id then
                    owner.activeSoulbindID = id
                    fire("SOULBIND_ACTIVATED", id)
                end
            end)
            api("GetSpecsAssignedToSoulbind", function(id) return copy((S.progression.soulbindSpecs or {})[id] or {}) end)
            api("GetTree", function(id)
                for key, row in pairs(S.progression.soulbinds or {}) do
                    if (row.treeID or key) == id then return copy(row.tree) end
                end
            end)
            api("GetNode", function(id) return copy(node(id)) end)
            api("GetConduitCollection", function(kind)
                local rows = {}
                for _, row in pairs(S.progression.conduits or {}) do
                    if row.conduitType == kind then rows[#rows + 1] = copy(row) end
                end
                table.sort(rows, function(a, b) return (a.conduitID or 0) < (b.conduitID or 0) end)
                return rows
            end)
            api("GetConduitCollectionCount", function()
                local count = 0
                for _ in pairs(S.progression.conduits or {}) do count = count + 1 end
                return count
            end)
            api("GetConduitRank", function(id) return (conduit(id) or {}).conduitRank or 0 end)
            api("GetConduitHyperlink", function(id, rank) return ((S.progression.conduitLinks or {})[id] or {})[rank] or "" end)
            api("GetConduitQuality", function(id, rank) return ((S.progression.conduitQualities or {})[id] or {})[rank] or 0 end)
            api("IsItemConduitByItemInfo", function(info) return forItem(itemId(info)) ~= nil end)
            local function virtual(id) return conduit((S.progression.conduitVirtualIDs or {})[id]) end
            api("GetConduitCollectionDataByVirtualID", function(id) return copy(virtual(id)) end)
            api("GetConduitCollectionDataAtCursor", function()
                local cur = C() and C().cursor
                if cur and cur.type == "item" then return copy(virtual(cur.virtualID) or forItem(cur.id)) end
                if cur and cur.type == "conduit" then return copy(virtual(cur.id)) end
                return nil
            end)

            local function forge() return S.progression.soulbindForge == true end
            local function switch() return forge() or S.progression.soulbindSwitch == true end
            local function editable(id)
                local b = bind(id)
                return b ~= nil and b.unlocked ~= false and b.tree ~= nil and b.tree.editable == true
                    and (not b.covenantID or b.covenantID == S.progression.covenantID)
            end
            api("CanModifySoulbind", forge)
            api("CanSwitchActiveSoulbindTreeBranch", switch)
            api("SelectNode", function(id)
                local n, key = node(id)
                local state = _G.Enum.SoulbindNodeState
                if not n or not switch() or not editable(key) or n.state ~= state.Selectable and n.state ~= state.Unselected then return end
                for _, other in ipairs(nodes(key)) do
                    if other.row == n.row and other.state == state.Selected then
                        other.state = state.Unselected
                        fire("SOULBIND_NODE_UNLEARNED", other.ID)
                    end
                end
                n.state = state.Selected
                fire("SOULBIND_NODE_LEARNED", id)
                fire("SOULBIND_PATH_CHANGED")
            end)
            local function pending(id) return (S.progression.pendingConduits or {})[id] end
            local function installed(n) return n and n.conduitID or 0 end
            local function displayed(n) return n and pending(n.ID) or installed(n) end
            local function installing(n) return pending(n.ID) or 0 end
            local function removing(n) return pending(n.ID) ~= nil and installed(n) or 0 end
            local function find(key, cid, getter)
                if cid and cid > 0 then
                    for _, n in ipairs(nodes(key)) do if getter(n) == cid then return n.ID end end
                end
                return 0
            end
            for suffix, getter in pairs({ ActuallyInstalled = installed, AppearingInstalled = displayed,
                PendingInstall = installing, PendingUninstall = removing }) do
                api("FindNodeID" .. suffix, function(key, cid) return find(key, cid, getter) end)
            end
            api("GetConduitDisplayed", function(id) return displayed(node(id)) end)
            api("GetInstalledConduitID", function(id) return installed(node(id)) end)
            api("GetConduitIDPendingInstall", function(id) return pending(id) or 0 end)
            api("IsConduitInstalled", function(id) return installed(node(id)) > 0 end)
            api("IsConduitInstalledInSoulbind", function(key, cid) return find(key, cid, installed) > 0 end)
            api("IsNodePendingModify", function(id) return pending(id) ~= nil end)
            local function hasInstalled(key)
                for _, n in ipairs(nodes(key)) do if installed(n) > 0 then return true end end
                return false
            end
            api("HasAnyInstalledConduitInSoulbind", hasInstalled)
            api("CanResetConduitsInSoulbind", function(key)
                return forge() and editable(key) and hasInstalled(key), (bind(key) or {}).playerConditionReason
            end)
            api("HasAnyPendingConduits", function() return next(S.progression.pendingConduits or {}) ~= nil end)
            api("HasPendingConduitsInSoulbind", function(key)
                for _, n in ipairs(nodes(key)) do if pending(n.ID) ~= nil then return true end end
                return false
            end)
            api("IsUnselectedConduitPendingInSoulbind", function(key)
                for _, n in ipairs(nodes(key)) do
                    if pending(n.ID) ~= nil and n.state ~= _G.Enum.SoulbindNodeState.Selected then return true end
                end
                return false
            end)
            local function stage(id, value)
                if pending(id) == value then return end
                S.progression.pendingConduits = S.progression.pendingConduits or {}
                S.progression.pendingConduits[id] = value
                fire("SOULBIND_PENDING_CONDUIT_CHANGED", id, value or 0)
            end
            api("UnmodifyNode", function(id) stage(id, nil) end)
            api("ModifyNode", function(id, cid, action)
                local n, key = node(id)
                if not forge() or not editable(key) or n.conduitType == nil or n.state == _G.Enum.SoulbindNodeState.Unavailable then return end
                local tx = _G.Enum.SoulbindConduitTransactionType
                if action == tx.Uninstall then
                    if installed(n) == cid and cid > 0 then stage(id, 0) end
                elseif action == tx.Install then
                    local c = conduit(cid)
                    if not c or n.conduitType ~= c.conduitType and n.conduitType ~= _G.Enum.SoulbindConduitType.Flex then return end
                    if find(key, cid, displayed) == 0 and cid ~= installed(n) then stage(id, cid) end
                end
            end)
            api("CommitPendingConduitsInSoulbind", function(key)
                if not forge() or not editable(key) then return end
                local seen = {}
                for _, n in ipairs(nodes(key)) do
                    local cid = displayed(n)
                    if cid > 0 then
                        if seen[cid] or pending(n.ID) and not conduit(cid) then return end
                        seen[cid] = true
                    end
                end
                for _, n in ipairs(nodes(key)) do
                    local cid = pending(n.ID)
                    if cid ~= nil then
                        if installed(n) > 0 then
                            fire("SOULBIND_CONDUIT_UNINSTALLED", n.ID, { conduitID = n.conduitID, conduitRank = n.conduitRank or 0 })
                        end
                        n.conduitID, n.conduitRank = cid, (conduit(cid) or {}).conduitRank or 0
                        stage(n.ID, nil)
                        if cid > 0 then fire("SOULBIND_CONDUIT_INSTALLED", n.ID, { conduitID = cid, conduitRank = n.conduitRank }) end
                        fire("SOULBIND_NODE_UPDATED", n.ID)
                    end
                end
            end)
            api("CloseUI", function()
                if not forge() then return end
                S.progression.soulbindForge, S.progression.pendingConduits = false, nil
                fire("SOULBIND_FORGE_INTERACTION_ENDED")
            end)
        end
        def("C_PlayerInfo.CanPlayerEnterChromieTime", function() return S.progression.canEnterChromieTime == true end)
        def("C_PlayerInfo.IsPlayerInChromieTime", function()
            for _, option in ipairs(S.progression.chromieOptions or {}) do if option.alreadyOn then return true end end
            return false
        end)
        def("C_ChromieTime.GetChromieTimeExpansionOption", function(id)
            for _, option in ipairs(S.progression.chromieOptions or {}) do
                if option.id == id then return copy(option) end
            end
        end)
        def("C_ChromieTime.GetChromieTimeExpansionOptions", function() return copy(S.progression.chromieOptions or {}) end)
        def("C_ChromieTime.SelectChromieTimeOption", function(id)
            if not S.progression.canEnterChromieTime then return end
            local options = S.progression.chromieOptions or {}
            for _, option in ipairs(options) do
                if option.id == id then
                    for _, row in ipairs(options) do row.alreadyOn = row == option end
                    return
                end
            end
        end)
    end

    -- HouseEditorUIDocumentation. The legacy flags.houseEditor fixture remains
    -- usable without a housing service. Only an enabled, accessible house can edit.
    do
        local function house() return S.housing end
        local function inside() return house().enabled == true and house().inside == true end
        local function layout() return inside() and house().layout or {} end
        local function exterior() return inside() and house().exterior or {} end
        local function results() return _G.Enum.HousingResult end
        local function modes() return _G.Enum.HouseEditorMode end
        local function mode()
            if inside() and house().editorMode then return house().editorMode end
            return S.flags.houseEditor and modes().BasicDecor or modes().None
        end
        local function editing(which) return inside() and mode() == which end
        local function availability(which)
            local h, r = house(), results()
            if not h.enabled then return r.ServiceNotAvailable end
            if not h.inside then return r.NotInsideHouse end
            if h.editorAvailability then return h.editorAvailability end
            if h.visitor or h.editorReady == false then return r.PermissionDenied end
            if which ~= nil then
                local override = (h.modeResults or {})[which]
                if override then return override end
                if type(which) ~= "number" or which < 1 or which > modes().ExteriorCustomization or which % 1 ~= 0 then return r.GenericFailure end
                if which == modes().Layout and h.onPlot then return r.NotInsideHouse end
                if which == modes().ExteriorCustomization and not h.onPlot then return r.NotOnOwnedPlot end
            end
            return r.Success
        end
        local function change(which)
            local h, old = house(), mode()
            if which == old then return end
            if old == modes().Layout then d["C_HousingLayout.CancelActiveLayoutEditing"]() end
            if old == modes().ExteriorCustomization then d["C_HouseExterior.CancelActiveExteriorEditing"]() end
            h.selectedDecorGUID, h.hoveredDecorGUID, h.previewDecorGUID = nil, nil, nil
            h.editorMode, S.flags.houseEditor = which, nil
            fire("HOUSE_EDITOR_MODE_CHANGED", which)
        end
        local function activate(which)
            local result = availability(which)
            if result == results().Success then
                local failure = (house().modeFailures or {})[which]
                if failure then fire("HOUSE_EDITOR_MODE_CHANGE_FAILURE", failure) else change(which) end
            end
            return result
        end
        def("C_HouseEditor.IsHouseEditorActive", function() return mode() ~= modes().None end)
        def("C_HouseEditor.IsHouseEditorModeActive", function(which) return mode() ~= modes().None and mode() == which end)
        def("C_HouseEditor.GetActiveHouseEditorMode", mode)
        def("C_HouseEditor.GetHouseEditorAvailability", function() return availability() end)
        def("C_HouseEditor.GetHouseEditorModeAvailability", availability)
        def("C_HouseEditor.IsHouseEditorStatusAvailable", function() return inside() and house().editorReady ~= false end)
        def("C_HouseEditor.GetHouseEditorPlayerType", function()
            local t = _G.Enum.HouseEditorPlayerType
            return not inside() and t.None or house().visitor and t.Visitor or t.Owner
        end)
        def("C_HouseEditor.ActivateHouseEditorMode", activate)
        def("C_HouseEditor.EnterHouseEditor", function()
            if mode() ~= modes().None then return results().Success end
            return activate(house().defaultEditorMode or modes().BasicDecor)
        end)
        def("C_HouseEditor.LeaveHouseEditor", function() change(modes().None) end)

        -- HousingLayoutUIDocumentation distinguishes room records (floorplans)
        -- from installed rooms (GUIDs) and their component IDs.
        local function plan(id, code)
            if not editing(modes().Layout) then return end
            local l = layout()
            if id == l.floorplan and code == l.blueprintCode then return end
            l.floorplan, l.blueprintCode = id, code
            house().layout = l
            if client == "era" then fire("HOUSING_LAYOUT_FLOORPLAN_SELECTION_CHANGED", id ~= nil, id)
            else fire("HOUSING_LAYOUT_FLOORPLAN_SELECTION_CHANGED", id ~= nil, id, code) end
        end
        local function room(guid) return (layout().rooms or {})[guid] end
        local function installLayout()
            local function api(name, fn) def("C_HousingLayout." .. name, fn) end
            local function active() return editing(modes().Layout) end
            local function stats()
                local count, spent, lo, hi = 0, 0
                for _, r in pairs(layout().rooms or {}) do
                    local floor = r.floor or 0
                    count, spent = count + 1, spent + (r.cost or 0)
                    lo, hi = math.min(lo or floor, floor), math.max(hi or floor, floor)
                end
                return count, spent, lo or 0, hi or 0
            end
            local function base() return (room(layout().baseRoomGUID) or {}).floor or 0 end
            local function budget()
                if inside() and not house().visitor then return layout().budget or ((house().maxBudgets or {}).interior or {})[0] end
            end
            api("GetNumActiveRooms", function() return (stats()) end)
            api("GetRoomPlacementBudget", budget)
            api("HasRoomPlacementBudget", function() return budget() ~= nil end)
            api("GetSpentPlacementBudget", function()
                if inside() and not house().visitor then local _, spent = stats(); return spent end
            end)
            api("GetRoomPlayerIsIn", function() if inside() and not house().onPlot then return house().currentRoomGUID end end)
            api("IsBaseRoom", function(guid) return guid ~= nil and layout().baseRoomGUID == guid end)
            api("GetBaseRoomFloor", base)
            api("GetLowestOccupiedFloorIndex", function() local _, _, lo = stats(); return lo end)
            api("GetHighestOccupiedFloorIndex", function() local _, _, _, hi = stats(); return hi end)
            api("GetNumFloors", function()
                local n, _, lo, hi = stats()
                return layout().numFloors or (n == 0 and 0 or hi - lo + 1)
            end)
            api("AnyRoomsOnFloor", function(floor)
                for _, r in pairs(layout().rooms or {}) do if (r.floor or 0) == floor then return true end end
                return false
            end)
            api("GetViewedFloor", function() return layout().viewedFloor or base() end)
            local function canView(floor)
                local _, _, lo, hi = stats()
                local l = layout()
                return active() and type(floor) == "number" and floor % 1 == 0 and floor >= (l.minFloor or lo) and floor <= (l.maxFloor or hi)
            end
            api("CanSetViewedFloor", canView)
            api("SetViewedFloor", function(floor)
                if canView(floor) and floor ~= d["C_HousingLayout.GetViewedFloor"]() then
                    layout().viewedFloor = floor
                    fire("HOUSING_LAYOUT_VIEWED_FLOOR_CHANGED", floor)
                end
            end)
            api("HasStairs", function(id)
                local r = (layout().floorplans or {})[id]
                if r then return r.hasStairs == true end
                for _, placed in pairs(layout().rooms or {}) do if placed.roomID == id and placed.hasStairs then return true end end
                return false
            end)
            api("RoomHasStairs", function(guid)
                local r = room(guid)
                return r ~= nil and (r.hasStairs == true or d["C_HousingLayout.HasStairs"](r.roomID))
            end)
            api("GetSelectedStairwellRoomCount", function() return (room(layout().selectedRoomGUID) or {}).stairwellRoomCount or 0 end)
            api("ConfirmStairChoice", function(choice)
                local l = layout()
                if active() and l.pendingStair then l.stairChoice, l.pendingStair = choice, nil end
            end)
            api("GetSelectedRoom", function() if layout().selectedRoomGUID then return layout().selectedRoomGUID end end)
            api("GetSelectedDoor", function()
                local door = layout().selectedDoor
                if door then return door.componentID, door.roomGUID end
            end)
            api("GetSelectedFloorplan", function() return layout().floorplan end)
            api("GetSelectedBlueprintFloorplan", function()
                local l = layout()
                if l.blueprintCode then return l.floorplan, l.blueprintCode end
            end)
            for name, key in pairs({ Room = "selectedRoomGUID", Door = "selectedDoor", Floorplan = "floorplan", BlueprintFloorplan = "blueprintCode" }) do
                api("HasSelected" .. name, function() return layout()[key] ~= nil end)
            end
            api("HasAnySelections", function()
                local l = layout()
                return l.selectedRoomGUID ~= nil or l.selectedDoor ~= nil or l.floorplan ~= nil or l.draggedRoomGUID ~= nil
            end)
            api("SelectFloorplan", function(id) plan(id) end)
            api("DeselectFloorplan", function() plan(nil) end)
            local function deselect()
                local l = layout()
                if not active() then return end
                if l.selectedRoomGUID then l.selectedRoomGUID = nil; fire("HOUSING_LAYOUT_ROOM_SELECTION_CHANGED", false) end
                if l.selectedDoor then l.selectedDoor = nil; fire("HOUSING_LAYOUT_DOOR_SELECTION_CHANGED", false) end
            end
            api("DeselectRoomOrDoor", deselect)
            local function drag(guid)
                local l = layout()
                if active() and l.draggedRoomGUID ~= guid then
                    l.draggedRoomGUID = guid
                    fire("HOUSING_LAYOUT_DRAG_TARGET_CHANGED", guid ~= nil)
                end
            end
            api("StartDrag", function()
                local guid = layout().selectedRoomGUID
                if room(guid) and guid ~= layout().baseRoomGUID then drag(guid) end
            end)
            api("StopDrag", function() drag(nil) end)
            api("StopDraggingRoom", function() drag(nil) end)
            api("IsDraggingRoom", function()
                local l = layout()
                return l.draggedRoomGUID ~= nil, l.draggedRoomGUID ~= nil and l.accessibleDrag == true
            end)
            api("CancelActiveLayoutEditing", function() drag(nil); deselect(); plan(nil) end)
            local function door(guid, id) return ((room(guid) or {}).components or {})[id] end
            local function valid(guid, id, record)
                local c = door(guid, id)
                return c ~= nil and not c.blocked and not c.connectedRoomGUID and (not c.allowedRooms or c.allowedRooms[record] == true)
            end
            api("HasValidConnection", valid)
            local function unlink(c)
                local other = door(c.connectedRoomGUID, c.connectedComponentID)
                if other then other.connectedRoomGUID, other.connectedComponentID = nil, nil end
                c.connectedRoomGUID, c.connectedComponentID = nil, nil
            end
            api("MoveDraggedRoom", function(src, guid, dest)
                if not active() then return end
                local moving = layout().draggedRoomGUID
                local a, b = door(moving, src), door(guid, dest)
                if not a or moving == guid or not valid(guid, dest, room(moving).roomID) then fire("HOUSING_LAYOUT_ROOM_MOVE_INVALID"); return end
                unlink(a)
                a.connectedRoomGUID, a.connectedComponentID = guid, dest
                b.connectedRoomGUID, b.connectedComponentID = moving, src
                room(moving).floor = room(guid).floor or 0
                drag(nil)
                fire("HOUSING_LAYOUT_ROOM_MOVED")
            end)
            api("RemoveRoom", function(guid)
                local l, r = layout(), room(guid)
                if not active() or not r or guid == l.baseRoomGUID then return end
                if l.selectedRoomGUID == guid or (l.selectedDoor or {}).roomGUID == guid then deselect() end
                if l.draggedRoomGUID == guid then drag(nil) end
                for _, c in pairs(r.components or {}) do unlink(c) end
                for _, decor in pairs(house().decor or {}) do
                    if decor.roomGUID == guid then decor.roomGUID, decor.stored = nil, true end
                end
                if house().currentRoomGUID == guid then house().currentRoomGUID = l.baseRoomGUID end
                l.rooms[guid] = nil
                if not canView(l.viewedFloor) then l.viewedFloor = base() end
                fire("HOUSING_LAYOUT_ROOM_REMOVED")
            end)
            local function rotate(guid, left)
                local r = room(guid)
                if active() and r then
                    r.rotation = ((r.rotation or 0) + (left and -90 or 90)) % 360
                    fire("HOUSING_LAYOUT_ROOM_MOVED")
                end
            end
            api("RotateRoom", rotate)
            api("RotateFocusedRoom", function(left) rotate(layout().draggedRoomGUID or layout().selectedRoomGUID, left) end)
            api("MoveLayoutCamera", function(dir, pressed)
                if not active() then return end
                local l = layout()
                l.camera = l.camera or {}
                l.camera[dir] = pressed
            end)
            api("ZoomLayoutCamera", function(zoomIn)
                local l = layout()
                if not active() then return false end
                local level = (l.zoom or 0) + (zoomIn and 1 or -1)
                if level < (l.minZoom or 0) or level > (l.maxZoom or 10) then return false end
                l.zoom = level
                return true
            end)
        end
        installLayout()

        -- HouseExteriorConstantsDocumentation and HouseExteriorUIDocumentation.
        -- Store and Detach both clear the attachment, only Store returns decor.
        local function installExterior()
            local function api(name, fn) def("C_HouseExterior." .. name, fn) end
            local function active() return editing(modes().ExteriorCustomization) end
            local function point() return (exterior().points or {})[exterior().selectedPoint] end
            local function option(list, key, id)
                for _, o in ipairs(list or {}) do if o[key] == id then return o end end
            end
            local function debugInfo(guid) return copy((exterior().fixtures or {})[guid]) end
            api("GetFixtureDebugInfoForGUID", debugInfo)
            api("GetHoveredFixtureDebugInfo", function() return debugInfo(exterior().hoveredFixtureGUID) end)
            api("GetSelectedFixtureDebugInfo", function() return debugInfo((point() or {}).fixtureGUID) end)
            api("HasHoveredFixture", function() return exterior().hoveredFixtureGUID ~= nil end)
            api("HasSelectedFixturePoint", function() return point() ~= nil end)
            api("GetSelectedFixturePointInfo", function()
                local r = copy(point())
                if r then r.ownerHash = exterior().selectedPoint; return r end
            end)
            api("GetCoreFixtureOptionsInfo", function(kind) return copy((exterior().core or {})[kind]) end)
            api("GetCurrentHouseExteriorSize", function() return exterior().size end)
            api("GetCurrentHouseExteriorType", function()
                local x = exterior()
                if x.typeID then return x.typeID, (option(x.typeOptions, "houseExteriorTypeID", x.typeID) or {}).name end
            end)
            api("GetHouseExteriorSizeOptions", function()
                local x = exterior()
                if x.sizeOptions then return { selectedSize = x.size, options = copy(x.sizeOptions) } end
            end)
            api("GetHouseExteriorTypeOptions", function()
                local x = exterior()
                if x.typeOptions then return { selectedExteriorType = x.typeID, options = copy(x.typeOptions) } end
            end)
            api("CancelActiveExteriorEditing", function()
                local x = exterior()
                if not active() then return end
                if x.selectedPoint then x.selectedPoint = nil; fire("HOUSING_FIXTURE_POINT_SELECTION_CHANGED", false) end
                if x.hoveredFixtureGUID then x.hoveredFixtureGUID = nil; fire("HOUSING_FIXTURE_HOVER_CHANGED", false) end
            end)
            api("IsExteriorDecorHidden", function() return exterior().hidden == true end)
            api("SetExteriorDecorHidden", function(hidden)
                if active() and (exterior().hidden == true) ~= hidden then
                    exterior().hidden = hidden
                    fire("HOUSE_EXTERIOR_DECOR_HIDDEN_CHANGED", hidden)
                end
            end)
            local function attached(key, id, release, action)
                if not inside() or key and not id then return false end
                for _, decor in pairs(house().decor or {}) do
                    if not decor.stored and (decor.ownerHash or decor.coreFixtureType) and (not key or decor[key] == id) then
                        if not release then return true end
                        decor.ownerHash, decor.coreFixtureType = nil, nil
                        decor.stored = action ~= _G.Enum.HousingFixtureDecorAction.Detach
                    end
                end
                return false
            end
            api("IsAnyDecorAttachedToHouseExterior", function() return attached() end)
            api("IsAnyDecorAttachedToSelectedFixturePoint", function() return attached("ownerHash", exterior().selectedPoint) end)
            api("IsAnyDecorAttachedToCoreFixture", function(kind) return attached("coreFixtureType", kind) end)
            api("IsAnyDecorAttachedToDoor", function() return attached("coreFixtureType", _G.Enum.HousingFixtureType.Door) end)
            local function choose(size, id, action)
                if not active() then return end
                local x, r = exterior(), results()
                local key = size and "size" or "typeID"
                local o = option(size and x.sizeOptions or x.typeOptions, size and "size" or "houseExteriorTypeID", id)
                local result = r.Success
                if not o or o.isInvalid or o.isLocked then result = size and r.HouseExteriorSizeNotAvailable or r.HouseExteriorTypeNotFound
                elseif x[key] == id then result = size and r.HouseExteriorAlreadyThatSize or r.HouseExteriorAlreadyThatType
                else
                    attached(nil, nil, true, action)
                    x[key] = id
                end
                fire(size and "HOUSING_SET_EXTERIOR_HOUSE_SIZE_RESPONSE" or "HOUSING_SET_EXTERIOR_HOUSE_TYPE_RESPONSE", result)
            end
            api("SetHouseExteriorSize", function(id, action) choose(true, id, action) end)
            api("SetHouseExteriorType", function(id, action) choose(false, id, action) end)
            local function selectPoint(id, action)
                if not active() then return end
                local p, r = point(), results()
                local o = p and option(p.fixtureOptions, "fixtureID", id)
                local result = r.Success
                if not p or id and not o then result = r.FixtureNotFound
                elseif not id and not p.canSelectionBeRemoved then result = r.FixtureCantDeleteDoor
                elseif o and (o.isLocked or o.isInvalid) then result = r.UncollectedExteriorFixture
                elseif p.selectedFixtureID ~= id then
                    attached("ownerHash", exterior().selectedPoint, true, action)
                    p.selectedFixtureID, p.fixtureGUID = id, o and o.fixtureGUID
                end
                fire("HOUSING_SET_FIXTURE_RESPONSE", result)
            end
            api("SelectFixtureOption", selectPoint)
            api("RemoveFixtureFromSelectedPoint", function(action) selectPoint(nil, action) end)
            api("SelectCoreFixtureOption", function(id, action)
                if not active() then return end
                for kind, row in pairs(exterior().core or {}) do
                    local style = option(row.styleOptions, "fixtureID", id)
                    local o = style or option(row.currentStyleVariantOptions, "fixtureID", id)
                    if o and not o.isInvalid and not o.isLocked then
                        local key = style and "selectedStyleFixtureID" or "selectedVariantFixtureID"
                        if row[key] ~= id then
                            attached("coreFixtureType", kind, true, action)
                            row[key] = id
                            fire("HOUSING_CORE_FIXTURE_CHANGED", kind)
                        end
                        fire("HOUSING_SET_FIXTURE_RESPONSE", results().Success)
                        return
                    end
                end
                fire("HOUSING_SET_FIXTURE_RESPONSE", results().FixtureNotFound)
            end)
        end
        installExterior()

        -- HousingBlueprintUIDocumentation distinguishes a well-formed share code
        -- from a server record. Codes and hyperlinks are fixtures, never decoded.
        local function installBlueprints()
            local function api(name, fn) def("C_HousingBlueprint." .. name, fn) end
            local function data() return house().blueprints or {} end
            local function feature()
                if not house().enabled then return results().ServiceNotAvailable end
                return data().availability or results().Success
            end
            local function allowed(key)
                if feature() ~= results().Success then return feature() end
                if not inside() or house().visitor then return results().BlueprintLocationInvalid end
                return data()[key] or results().Success
            end
            local function location(kind)
                local types = _G.Enum.HousingBlueprintType
                if not inside() then return false end
                if kind == types.Exterior then return house().onPlot == true end
                return kind == types.House or (kind == types.Room or kind == types.Interior) and not house().onPlot
            end
            local function lookup(key, id)
                if id ~= nil then
                    for _, group in ipairs(data().groups or {}) do
                        for i, b in ipairs(group.entries or {}) do
                            if b[key] == id then return b, group.entries, i end
                        end
                    end
                end
            end
            local function codeType(code)
                return (data().codeTypes or {})[code] or (lookup("shareCode", code) or {}).blueprintType or _G.Enum.HousingBlueprintType.None
            end
            local function valid(code) return codeType(code) ~= _G.Enum.HousingBlueprintType.None end
            local function exportRoom(guid)
                local r = room(guid)
                return r ~= nil and r.exportable ~= false and allowed("exportResult") == results().Success
            end
            api("CanExportRoom", exportRoom)
            api("CanImportTypeFromCurrentLocation", location)
            api("CanExportTypeFromCurrentLocation", location)
            api("GetFeatureAvailability", feature)
            api("GetImportAvailability", function() return allowed("importResult") end)
            api("GetExportAvailability", function() return allowed("exportResult") end)
            api("GetBlueprintTypeForCode", codeType)
            api("IsShareCodeValid", valid)
            api("GetBlueprintHyperlink", function(code) return (data().links or {})[code] or "" end)
            api("UpdateBlueprintStringFromInput", function(input)
                local code = input:match("^%s*(.-)%s*$")
                for key, link in pairs(data().links or {}) do if code == link then return key end end
                if valid(code) then return code end
            end)
            api("RequestBlueprintCollection", function()
                if feature() ~= results().Success then fire("HOUSING_BLUEPRINT_COLLECTION_FAILURE", feature()); return end
                fire("HOUSING_BLUEPRINT_COLLECTION_RECEIVED", { groups = copy(data().groups or {}) })
            end)
            local function request(code, guid)
                -- Only the newest pending content request survives until delivery.
                for i = #S.queue, 1, -1 do
                    local event = S.queue[i][1]
                    if event == "HOUSING_BLUEPRINT_CONTENTS_RECEIVED" or event == "HOUSING_BLUEPRINT_CONTENTS_FAILURE" then table.remove(S.queue, i) end
                end
                local r = (data().contents or {})[code]
                if feature() ~= results().Success then fire("HOUSING_BLUEPRINT_CONTENTS_FAILURE", code, feature())
                elseif not r then fire("HOUSING_BLUEPRINT_CONTENTS_FAILURE", code, valid(code) and results().BlueprintNotFound or results().BlueprintCodeInvalid)
                else
                    local out = copy(r)
                    out.shareCode, out.targetHouseGUID = code, guid
                    fire("HOUSING_BLUEPRINT_CONTENTS_RECEIVED", out)
                end
            end
            api("RequestBlueprintContents", function(code) request(code, house().houseGUID) end)
            api("RequestBlueprintContentsForContext", request)
            local function validName(name) return type(name) == "string" and name:find("%S") end
            api("RenameBlueprint", function(id, name)
                local b = lookup("blueprintID", id)
                if feature() ~= results().Success then fire("HOUSING_BLUEPRINT_RENAME_FAILURE", id, feature())
                elseif not b then fire("HOUSING_BLUEPRINT_RENAME_FAILURE", id, results().BlueprintNotFound)
                elseif not validName(name) then fire("HOUSING_BLUEPRINT_RENAME_FAILURE", id, results().BlueprintNameInvalid)
                else b.name = name; fire("HOUSING_BLUEPRINT_RENAME_SUCCESS", id, name) end
            end)
            api("DeleteBlueprint", function(id)
                local b, entries, index = lookup("blueprintID", id)
                if feature() ~= results().Success then fire("HOUSING_BLUEPRINT_DELETE_FAILURE", id, feature())
                elseif not b then fire("HOUSING_BLUEPRINT_DELETE_FAILURE", id, results().BlueprintNotFound)
                else
                    table.remove(entries, index)
                    if data().contents then data().contents[b.shareCode] = nil end
                    fire("HOUSING_BLUEPRINT_DELETE_SUCCESS", id)
                end
            end)
            local function export(kind, name, guid)
                local x, r = data(), results()
                local result = allowed("exportResult")
                local nextRecord = x.nextExport
                if result == r.Success then
                    if not validName(name) then result = r.BlueprintNameInvalid
                    elseif not location(kind) then result = r.BlueprintTypeLocationInvalid
                    elseif guid and not exportRoom(guid) then result = r.RoomNotFound
                    elseif not nextRecord or not nextRecord.shareCode or not nextRecord.blueprintID then result = r.BlueprintGenericExportError end
                end
                if result ~= r.Success then fire("HOUSING_BLUEPRINT_EXPORT_FAILURE", result); return end
                x.groups = x.groups or {}
                x.groups[1] = x.groups[1] or { name = "", entries = {} }
                local rows = x.groups[1].entries
                nextRecord.name, nextRecord.blueprintType = name, kind
                if guid then nextRecord.roomID = room(guid).roomID end
                rows[#rows + 1], x.nextExport = nextRecord, nil
                fire("HOUSING_BLUEPRINT_EXPORT_SUCCESS", nextRecord.shareCode)
            end
            api("ExportBlueprint", export)
            api("ExportRoomBlueprint", function(name, guid) export(_G.Enum.HousingBlueprintType.Room, name, guid) end)
            local function import(code, roomOnly)
                local x, r = data(), results()
                local kind, content = codeType(code), (x.contents or {})[code]
                local result = allowed("importResult")
                local isRoom = kind == _G.Enum.HousingBlueprintType.Room
                if result == r.Success then
                    if not valid(code) then result = r.BlueprintCodeInvalid
                    elseif not content then result = r.BlueprintNotFound
                    elseif not location(kind) then result = r.BlueprintTypeLocationInvalid
                    elseif roomOnly and not isRoom then result = r.BlueprintTypeInvalid
                    elseif (content.blockingRequirementFlags or 0) ~= 0 then result = r.BlueprintRequirementsUnmet end
                end
                if result ~= r.Success then fire("HOUSING_BLUEPRINT_IMPORT_FAILURE", result); return end
                if isRoom then
                    local id = content.roomID or (lookup("shareCode", code) or {}).roomID
                    if not id or activate(modes().Layout) ~= r.Success or not editing(modes().Layout) then
                        fire("HOUSING_BLUEPRINT_IMPORT_FAILURE", r.BlueprintRoomPlacementRequired)
                        return
                    end
                    plan(id, code)
                    return
                end
                fire("HOUSING_BLUEPRINT_IMPORT_STARTED")
                if content.layout then house().layout = copy(content.layout) end
                if content.exterior then house().exterior = copy(content.exterior) end
                x.importedCode = code
                fire("HOUSING_BLUEPRINT_IMPORT_SUCCESS")
            end
            api("ImportBlueprint", function(code) import(code, false) end)
            api("StartImportRoomBlueprint", function(code) import(code, true) end)
        end
        if client == "forever" then installBlueprints() end
    end

    -- HousingUIDocumentation. Both house requests deliver event payloads.
    S.housing = {}
    capi.areas.housing = function(v)
        assert(v == false or type(v) == "table", "housing needs a table or false")
        local h = v == false and {} or copy(v)
        local item = h.acquiredItem
        if item ~= nil then
            assert(type(item) == "table" and nonnegativeInteger(item.itemType)
                and item.itemType <= _G.Enum.HousingItemToastTypeMeta.MaxValue
                and type(item.itemName) == "string" and item.itemName ~= ""
                and (item.icon == nil or nonnegativeInteger(item.icon)),
                "housing.acquiredItem needs a HousingItemToastType, itemName and optional icon file ID")
            h.acquiredItem = nil
        end
        S.housing = h
        if h.enabled == true and item then
            return { { "NEW_HOUSING_ITEM_ACQUIRED", item.itemType, item.itemName, item.icon, n = 4 } }
        end
        return {}
    end
    def("C_Housing.IsHousingServiceEnabled", function() return S.housing.enabled == true end)
    def("C_Housing.IsInsideHouseOrPlot", function() return S.housing.inside == true end)
    def("C_Housing.IsOnNeighborhoodMap", function() return S.housing.neighborhood == true end)
    def("C_Housing.GetTrackedHouseGuid", function() return S.housing.tracked end)
    def("C_Housing.GetHouseLevelFavorForLevel", function(level) return (S.housing.levels or {})[level] end)
    def("C_Housing.GetPlayerOwnedHouses", function()
        if S.housing.enabled then fire("PLAYER_HOUSE_LIST_UPDATED", copy(S.housing.owned or {})) end
    end)
    def("C_Housing.GetCurrentHouseLevelFavor", function(guid)
        local data = copy((S.housing.favor or {})[guid])
        if S.housing.enabled and data then
            data.houseGUID = guid
            fire("HOUSE_LEVEL_FAVOR_UPDATED", data)
        end
    end)
    -- HousingUI, HousingNeighborhoodUI and NeighborhoodInitiative documentation.
    -- A disabled service never accepts a request or emits a success event.
    do
        local function namespace(prefix)
            return function(name, fn, off)
                def(prefix .. name, function(...)
                    if S.housing.enabled == true then return fn(S.housing, ...) end
                    if off ~= nil then return copy(off) end
                end)
            end
        end
        local house = namespace("C_Housing.")
        local neighborhood = namespace("C_HousingNeighborhood.")
        local initiative = namespace("C_NeighborhoodInitiative.")
        local function find(rows, key, id)
            if id ~= nil then
                for index, row in ipairs(rows or {}) do if row[key] == id then return row, index end end
            end
        end
        local function district(h, guid) return find(h.neighborhoods, "neighborhoodGUID", guid or h.neighborhoodGUID) end
        local function plot(h, id, guid)
            local n = district(h, guid)
            if n then return find(n.plots, "plotID", id or h.plotID) end
        end
        local function owned(h, guid) return find(h.owned, "houseGUID", guid or h.houseGUID) end
        local function lookup(h, guid)
            local row = owned(h, guid)
            if row then return row end
            for _, list in pairs(h.others or {}) do
                row = find(list, "houseGUID", guid)
                if row then return row end
            end
        end
        local function current(h)
            if not h.inside then return end
            local row = lookup(h, h.houseGUID) or plot(h)
            if row or h.houseGUID then
                local info = copy(row or {})
                info.plotID, info.houseGUID = h.plotID or info.plotID, h.houseGUID or info.houseGUID
                info.neighborhoodGUID = h.neighborhoodGUID or info.neighborhoodGUID
                return info
            end
        end
        local function onPlot(h) return h.inside == true and h.onPlot == true end
        local function indoors(h) return h.inside == true and not h.onPlot end
        local function ownPlot(h)
            local p = plot(h)
            if p and p.ownerType == 3 then return true end
            for _, row in ipairs(h.owned or {}) do
                if h.plotID and row.plotID == h.plotID and row.neighborhoodGUID == h.neighborhoodGUID then return true end
            end
            return false
        end
        local function atHome(h) return indoors(h) and owned(h) ~= nil end
        house("IsInsideHouse", indoors, false)
        house("IsInsidePlot", onPlot, false)
        house("IsInsideOwnHouse", atHome, false)
        house("IsInsideOwnedHouse", atHome, false)
        house("IsInsideOwnedPlot", function(h) return onPlot(h) and ownPlot(h) end, false)
        house("IsInsideOwnedHouseOrPlot", function(h) return atHome(h) or (onPlot(h) and ownPlot(h)) end, false)
        house("GetCurrentHouseInfo", current)
        house("GetCurrentNeighborhoodGUID", function(h) return h.neighborhoodGUID end)
        house("RequestCurrentHouseInfo", function(h)
            local row = current(h)
            if row then fire("CURRENT_HOUSE_INFO_RECIEVED", row) end
        end)
        local function track(h, guid)
            if guid ~= h.tracked and (guid == nil or owned(h, guid)) then
                h.tracked = guid
                fire("TRACKED_HOUSE_CHANGED", guid)
            end
        end
        house("SetTrackedHouseGuid", track)
        house("GetOthersOwnedHouses", function(h, player, bnet)
            local lists = h.others or {}
            fire("VIEW_HOUSES_LIST_RECIEVED", copy(lists[player] or lists[bnet] or {}))
        end)
        house("GetMaxHouseLevel", function(h)
            local level = 0
            for k in pairs(h.levels or {}) do level = math.max(level, k) end
            return h.maxLevel or level
        end, 0)
        house("GetHouseLevelRewardsForLevel", function(h, level)
            local list = (h.rewards or {})[level]
            if list then fire("RECEIVED_HOUSE_LEVEL_REWARDS", level, copy(list)) end
        end)
        house("GetHousingAccessFlags", function(h) return (owned(h) or {}).accessFlags or h.accessFlags or 0 end, 0)
        house("GetCurrentHouseRefundAmount", function(h) return (owned(h) or {}).refundAmount or 0 end, 0)
        house("SaveHouseSettings", function(h, player, flags)
            local row = owned(h)
            if not row or type(flags) ~= "number" or flags < 0 then return end
            if h.characters and not find(h.characters, "playerGUID", player) then return end
            row.ownerGUID, row.accessFlags = player, flags
            fire("CURRENT_HOUSE_INFO_UPDATED", copy(row))
        end)
        house("RequestPlayerCharacterList", function(h)
            local _, index = find(h.characters, "playerGUID", (owned(h) or {}).ownerGUID or h.playerGUID)
            fire("PLAYER_CHARACTER_LIST_UPDATED", copy(h.characters or {}), index or 0)
        end)
        for name, key in pairs({ HasHousingExpansionAccess = "expansion", IsHousingMarketEnabled = "market",
            IsHousingMarketShopEnabled = "shop", IsHousingMarketCartFullRemoveEnabled = "cartFullRemove" }) do
            house(name, function(h) return h[key] == true end, false)
        end
        local function location(h)
            return { houseGUID = h.houseGUID, plotID = h.plotID, neighborhoodGUID = h.neighborhoodGUID,
                inside = h.inside, onPlot = h.onPlot, neighborhood = h.neighborhood }
        end
        local function enter(h, dest)
            local wasInside = h.inside
            if wasInside then d["C_HouseEditor.LeaveHouseEditor"]() end
            h.houseGUID, h.plotID, h.neighborhoodGUID = dest.houseGUID, dest.plotID, dest.neighborhoodGUID
            h.inside, h.onPlot, h.neighborhood = dest.inside, dest.onPlot, dest.neighborhood
            if wasInside then fire("HOUSE_PLOT_EXITED") end
            if h.inside then fire("HOUSE_PLOT_ENTERED") end
            fire("HOUSE_INFO_UPDATED")
        end
        local function travel(h, n, guid, id, visit)
            local row = lookup(h, guid)
            if not row or row.plotID ~= id or row.neighborhoodGUID ~= n or (not visit and not owned(h, guid)) then return end
            local cd = h.visitCooldown
            if visit and cd and cd.isEnabled and (cd.startTime or 0) + (cd.duration or 0) > now() then return end
            h.origin = visit and (h.origin or location(h)) or nil
            enter(h, { houseGUID = guid, plotID = id, neighborhoodGUID = n, inside = true, neighborhood = false })
        end
        house("TeleportHome", function(h, n, guid, id) travel(h, n, guid, id, false) end)
        house("VisitHouse", function(h, n, guid, id) travel(h, n, guid, id, true) end)
        house("GetVisitCooldownInfo", function(h) return copy(h.visitCooldown or {}) end, {})
        house("ReturnAfterVisitingHouse", function(h)
            if h.origin then enter(h, h.origin); h.origin = nil end
        end)
        neighborhood("CanReturnAfterVisitingHouse", function(h) return h.origin ~= nil end, false)
        house("LeaveHouse", function(h)
            if indoors(h) then
                d["C_HouseEditor.LeaveHouseEditor"]()
                h.onPlot, h.neighborhood, h.currentRoomGUID = true, true, nil
                fire("HOUSE_INFO_UPDATED")
            end
        end)
        house("ResetHouse", function(h, scope)
            local row = owned(h)
            if row and atHome(h) then
                row.resetScope = scope
                fire("HOUSE_RESET_COMPLETED")
            else fire("HOUSE_RESET_FAILED", _G.Enum.HousingResult.GenericFailure) end
        end)
        house("RelinquishHouse", function(h, guid)
            local row, index = owned(h, guid)
            if not guid or not row then return end
            local p = plot(h, row.plotID, row.neighborhoodGUID)
            if p then p.ownerType, p.ownerName = 0, nil end
            table.remove(h.owned, index)
            if guid == h.tracked then track(h, nil) end
            if guid == h.houseGUID then
                d["C_HouseEditor.LeaveHouseEditor"]()
                h.houseGUID, h.inside, h.onPlot, h.currentRoomGUID = nil, false, false, nil
            end
            fire("PLAYER_HOUSE_LIST_UPDATED", copy(h.owned))
            fire("NEIGHBORHOOD_MAP_DATA_UPDATED")
        end)
        house("StartTutorial", function(h)
            h.tutorialStarted = true
        end)

        -- Finder and cornerstone use the same neighborhood and plot records.
        local function public(n)
            if not n then return end
            local out = copy(n)
            out.plots, out.roster, out.invites = nil, nil, nil
            return out
        end
        local function suffix(h, guid) return (district(h, guid) or {}).textureSuffix or "" end
        house("GetNeighborhoodTextureSuffix", suffix, "")
        neighborhood("GetCurrentNeighborhoodTextureSuffix", suffix, "")
        house("GetUIMapIDForNeighborhood", function(h, guid) return (district(h, guid) or {}).uiMapID end)
        house("DoesFactionMatchNeighborhood", function(h, guid)
            local n = district(h, guid)
            return n ~= nil and (not n.faction or n.faction == h.faction)
        end, false)
        house("CanTakeReportScreenshot", function(h, id)
            if not district(h) then return 3 end
            local p = plot(h, id)
            return p and (p.screenshotReason or 0) or 1
        end, 4)
        house("HouseFinderRequestNeighborhoods", function(h)
            local list = {}
            for _, n in ipairs(h.neighborhoods or {}) do if not n.ignored then list[#list + 1] = public(n) end end
            fire("NEIGHBORHOOD_LIST_UPDATED", 0, list)
        end)
        house("HouseFinderIgnoreNeighborhood", function(h, guid)
            local n = district(h, guid)
            if n then n.ignored = true end
            fire("IGNORE_NEIGHBORHOOD_RESPONSE", n ~= nil, guid)
        end)
        house("HouseFinderDeclineNeighborhoodInvitation", function(h)
            fire("DECLINE_NEIGHBORHOOD_INVITATION_RESPONSE", h.invitation ~= nil)
            h.invitation = nil
        end)
        house("RequestHouseFinderNeighborhoodData", function(h, guid, name)
            local n = district(h, guid) or find(h.neighborhoods, "neighborhoodName", name)
            if n then
                h.finderGUID = n.neighborhoodGUID
                fire("HOUSE_FINDER_NEIGHBORHOOD_DATA_RECIEVED", copy(n.plots or {}))
            end
        end)
        house("OnHouseFinderClickPlot", function(h, id)
            if plot(h, id, h.finderGUID) then h.selectedPlot = id end
        end)
        for name, key in pairs({ SearchBNetFriendNeighborhoods = "name", SearchBNetFriendNeighborhoodsByID = "bnetID" }) do
            house(name, function(h, value)
                local friend = find(h.friends, key, value)
                if friend then fire("B_NET_NEIGHBORHOOD_LIST_UPDATED", 0, copy(friend.neighborhoods or {})) end
                return friend ~= nil
            end, false)
        end
        neighborhood("GetNeighborhoodMapData", function(h) return copy((district(h) or {}).plots or {}) end, {})
        neighborhood("GetNeighborhoodName", function(h) return (district(h) or {}).neighborhoodName or "" end, "")
        neighborhood("GetNeighborhoodPlotName", function(h, id) return (plot(h, id) or {}).plotName or "" end, "")
        neighborhood("GetCornerstoneNeighborhoodInfo", function(h) return public(district(h)) end)
        neighborhood("GetCornerstoneHouseInfo", function(h)
            local p, n = plot(h), district(h)
            if p then
                local row = copy(p)
                row.neighborhoodGUID, row.neighborhoodName = h.neighborhoodGUID, n.neighborhoodName
                return row
            end
        end)
        neighborhood("GetCornerstonePurchaseMode", function(h) return h.purchaseMode or 0 end, 0)
        neighborhood("GetPreviousHouseIdentifier", function(h) return h.previousHouseIdentifier or "" end, "")
        neighborhood("GetDiscountedMovePrice", function(h) return h.movePrice or 0 end, 0)
        neighborhood("GetMoveCooldownTime", function(h) return h.moveCooldown or 0 end, 0)
        neighborhood("IsPlotOwnedByPlayer", ownPlot, false)
        neighborhood("IsPlayerInOtherPlayersPlot", function(h)
            local p = plot(h)
            return onPlot(h) and p ~= nil and (p.ownerType or 0) > 0 and not ownPlot(h)
        end, false)
        local function available(p)
            return p and (p.ownerType or 0) == 0 and not p.ownerName and not p.plotReserved
        end
        local function permission(h, n, p)
            if not h.expansion then return 4 end
            if not n or not p then return 3 end
            if n.faction and n.faction ~= h.faction then return 1 end
            if not available(p) and not p.reservedByPlayer then return 5 end
            return n.purchaseReason or 0
        end
        neighborhood("IsPlotAvailableForPurchase", function(h) return not not available(plot(h)) end, false)
        neighborhood("HasPermissionToPurchase", function(h) return permission(h, district(h), plot(h)) end, 4)
        house("HouseFinderRequestReservationAndPort", function(h, guid, id)
            local n, p = district(h, guid), plot(h, id, guid)
            if permission(h, n, p) ~= 0 then fire("HOUSE_RESERVATION_RESPONSE_RECIEVED", _G.Enum.HousingResult.GenericFailure); return end
            p.plotReserved, p.reservedByPlayer = true, true
            enter(h, { neighborhoodGUID = guid, plotID = p.plotID, inside = true, onPlot = true, neighborhood = true })
            fire("HOUSE_RESERVATION_RESPONSE_RECIEVED", 0)
        end)
        local function purchase(h, moving)
            local n, p = district(h), plot(h)
            local row = moving and h.previousHouseGUID and owned(h, h.previousHouseGUID)
            if permission(h, n, p) ~= 0 or (moving and (not row or (h.moveCooldown or 0) > 0))
                or (not moving and (not p.houseGUID or owned(h, p.houseGUID))) then
                fire("PURCHASE_PLOT_RESULT", _G.Enum.HousingResult.GenericFailure)
                return
            end
            if moving then
                local old = plot(h, row.plotID, row.neighborhoodGUID)
                if old then old.ownerName, old.ownerType, old.houseGUID = nil, 0, nil end
            else
                row = { houseGUID = p.houseGUID }
                h.owned = h.owned or {}
                h.owned[#h.owned + 1] = row
            end
            row.neighborhoodGUID, row.neighborhoodName, row.plotID = n.neighborhoodGUID, n.neighborhoodName, p.plotID
            p.ownerType, p.ownerName, p.houseGUID, p.plotReserved, p.reservedByPlayer = 3, h.playerName, row.houseGUID, nil, nil
            h.houseGUID = row.houseGUID
            fire("PURCHASE_PLOT_RESULT", 0)
            fire("NEIGHBORHOOD_MAP_DATA_UPDATED")
            fire("PLAYER_HOUSE_LIST_UPDATED", copy(h.owned))
        end
        neighborhood("TryPurchasePlot", function(h) purchase(h, false) end)
        neighborhood("TryMoveHouse", function(h) purchase(h, true) end)
        neighborhood("OnCornerstoneClosed", function(h)
            if not h.cornerstoneClosed then h.cornerstoneClosed = true; fire("CLOSE_PLOT_CORNERSTONE") end
        end)

        -- Roster changes and invitation responses use the GUID and the name,
        -- respectively. ResidentType is Resident=0, Manager=1, Owner=2.
        local function owner(h)
            local n = district(h)
            return n ~= nil and h.playerGUID ~= nil and n.ownerGUID == h.playerGUID
        end
        local function manager(h)
            local me = find((district(h) or {}).roster, "playerGUID", h.playerGUID)
            return owner(h) or (me ~= nil and me.residentType == 1)
        end
        neighborhood("IsNeighborhoodOwner", owner, false)
        neighborhood("IsNeighborhoodManager", manager, false)
        neighborhood("RequestNeighborhoodInfo", function(h)
            local n = district(h)
            if n then fire("NEIGHBORHOOD_INFO_UPDATED", public(n)) end
        end)
        neighborhood("RequestNeighborhoodRoster", function(h)
            local n = district(h)
            if n then h.boardOpen = true; fire("UPDATE_BULLETIN_BOARD_ROSTER", public(n), copy(n.roster or {})) end
        end)
        neighborhood("OnBulletinBoardClosed", function(h) h.boardOpen = false end)
        neighborhood("RequestPendingNeighborhoodInvites", function(h)
            if manager(h) then fire("PENDING_NEIGHBORHOOD_INVITES_RECIEVED", 0, copy(district(h).invites or {}))
            else fire("PENDING_NEIGHBORHOOD_INVITES_RECIEVED", 4) end
        end)
        local function invite(h, name, cancel)
            local n = district(h)
            if not manager(h) then return 4 end
            if type(name) ~= "string" or not name:find("%S") then return 9 end
            if find(n.roster, "residentName", name) then return 11 end
            n.invites = n.invites or {}
            for i, entry in ipairs(n.invites) do
                if name == entry then
                    if not cancel then return 6 end
                    table.remove(n.invites, i)
                    return 0
                end
            end
            if cancel then return 9 end
            n.invites[#n.invites + 1] = name
            return 0
        end
        neighborhood("InvitePlayerToNeighborhood", function(h, name) fire("NEIGHBORHOOD_INVITE_RESPONSE", invite(h, name, false)) end)
        neighborhood("CancelInviteToNeighborhood", function(h, name)
            fire("CANCEL_NEIGHBORHOOD_INVITE_RESPONSE", invite(h, name, true), name)
        end)
        local function role(n, guid, kind)
            local member = find(n.roster, "playerGUID", guid)
            if member and member.residentType ~= kind then
                member.residentType = kind
                fire("UPDATE_BULLETIN_BOARD_MEMBER_TYPE", guid, kind)
            end
        end
        for name, kind in pairs({ PromoteToManager = 1, DemoteToResident = 0 }) do
            neighborhood(name, function(h, guid)
                if owner(h) and guid ~= h.playerGUID then role(district(h), guid, kind) end
            end)
        end
        neighborhood("TryEvictPlayer", function(h, id)
            if not manager(h) then return end
            local n, p = district(h), plot(h, id)
            local member, index = find(n.roster, "plotID", id)
            if not member or member.playerGUID == h.playerGUID or member.playerGUID == n.ownerGUID then return end
            if member.residentType == 1 and not owner(h) then return end
            table.remove(n.roster, index)
            if p then p.ownerType, p.ownerName = 0, nil end
            fire("UPDATE_BULLETIN_BOARD_ROSTER", public(n), copy(n.roster))
            fire("NEIGHBORHOOD_MAP_DATA_UPDATED")
        end)
        neighborhood("TransferNeighborhoodOwnership", function(h, guid)
            local n = district(h)
            if owner(h) and guid ~= h.playerGUID and find(n.roster, "playerGUID", guid) then n.transferTo = guid end
        end)
        house("AcceptNeighborhoodOwnership", function(h)
            local n = district(h)
            if n and n.transferTo and n.transferTo == h.playerGUID then
                role(n, n.ownerGUID, 0)
                role(n, h.playerGUID, 2)
                n.ownerGUID, n.transferTo = h.playerGUID, nil
                fire("NEIGHBORHOOD_INFO_UPDATED", public(n))
            end
        end)
        house("DeclineNeighborhoodOwnership", function(h)
            local n = district(h)
            if n and n.transferTo == h.playerGUID then n.transferTo = nil end
        end)
        local function valid(h, name)
            return type(name) == "string" and name:find("%S") ~= nil and not find(h.neighborhoods, "neighborhoodName", name)
                and not (h.invalidNames or {})[name]
        end
        house("ValidateNeighborhoodName", function(h, name) fire("NEIGHBORHOOD_NAME_VALIDATED", valid(h, name)) end)
        house("ValidateCreateGuildNeighborhoodSize", function(h) fire("NEIGHBORHOOD_GUILD_SIZE_VALIDATED", h.guildSizeValid == true) end)
        house("TryRenameNeighborhood", function(h, name)
            if not owner(h) or not valid(h, name) then return end
            district(h).neighborhoodName = name
            for _, row in ipairs(h.owned or {}) do if row.neighborhoodGUID == h.neighborhoodGUID then row.neighborhoodName = name end end
            fire("NEIGHBORHOOD_NAME_UPDATED", h.neighborhoodGUID, name)
        end)
        local function create(h, n, name, kind)
            if not n or not n.neighborhoodGUID or district(h, n.neighborhoodGUID) or not valid(h, name) or not h.playerGUID then
                fire("CREATE_NEIGHBORHOOD_RESULT", _G.Enum.HousingResult.GenericFailure)
                return
            end
            n.ownerGUID, n.neighborhoodName, n.neighborhoodOwnerType = h.playerGUID, name, kind
            h.neighborhoods = h.neighborhoods or {}
            h.neighborhoods[#h.neighborhoods + 1] = n
            fire("CREATE_NEIGHBORHOOD_RESULT", 0, name)
            return true
        end
        house("CreateGuildNeighborhood", function(h, name)
            create(h, h.guildSizeValid and h.guildNeighborhood, name, 1)
        end)
        local function editable(h)
            return h.charter ~= nil and h.charter.ownerGUID == h.playerGUID and h.playerGUID ~= nil and not h.charter.locked
        end
        house("CanEditCharter", editable, false)
        house("CreateNeighborhoodCharter", function(h, name)
            if not valid(h, name) or not h.playerGUID or not h.charter or h.charter.ownerGUID then return end
            local c = h.charter
            c.neighborhoodName, c.ownerGUID, c.signatures = name, h.playerGUID, {}
            fire("OPEN_NEIGHBORHOOD_CHARTER", public(c), {}, c.requiredSignatures or 0)
        end)
        house("EditNeighborhoodCharter", function(h, name)
            if editable(h) and valid(h, name) then h.charter.neighborhoodName = name end
        end)
        house("OnRequestSignatureClicked", function(h)
            if editable(h) then fire("OPEN_NEIGHBORHOOD_CHARTER_SIGNATURE_REQUEST", public(h.charter)) end
        end)
        house("OnSignCharterClicked", function(h, guid)
            local c = h.charter
            if not c or c.ownerGUID ~= guid or h.playerGUID == guid or not h.playerGUID or c.locked then return end
            c.signatures = c.signatures or {}
            local signature = h.playerName or h.playerGUID
            for _, value in ipairs(c.signatures) do if value == signature then return end end
            c.signatures[#c.signatures + 1] = signature
            fire("ADD_NEIGHBORHOOD_CHARTER_SIGNATURE", signature)
        end)
        house("OnCharterConfirmationAccepted", function(h)
            local c = h.charter
            if not editable(h) or #(c.signatures or {}) < (c.requiredSignatures or 0) then return end
            if create(h, copy(c), c.neighborhoodName, 2) then h.charter = nil end
        end)
        for name, event in pairs({ OnCharterConfirmationClosed = "CLOSE_CHARTER_CONFIRMATION_UI",
            OnCreateCharterNeighborhoodClosed = "CLOSE_CREATE_CHARTER_NEIGHBORHOOD_UI",
            OnCreateGuildNeighborhoodClosed = "CLOSE_CREATE_GUILD_NEIGHBORHOOD_UI" }) do
            house(name, function(h) h.closedPanel = name; fire(event) end)
        end

        -- A dashboard may preview a different neighborhood. The objective
        -- tracker only reads tracked tasks from the active neighborhood.
        local function settings(h) return h.initiative or {} end
        local function enabled(h) return settings(h).enabled == true end
        local function level(h) return settings(h).requiredLevel or 0 end
        local function meets(h)
            return enabled(h) and (settings(h).level or _G.UnitLevel("player") or 0) >= level(h)
        end
        local function access(h) return meets(h) and settings(h).access ~= false end
        local function active(h) return settings(h).active end
        local function viewing(h) return settings(h).viewing or active(h) end
        local function cycle(h, guid)
            if enabled(h) then return (settings(h).neighborhoods or {})[guid or viewing(h)] end
        end
        local function task(h, id) return find((cycle(h) or {}).tasks, "ID", id) end
        initiative("IsInitiativeEnabled", enabled, false)
        initiative("PlayerHasInitiativeAccess", access, false)
        initiative("PlayerMeetsRequiredLevel", meets, false)
        initiative("GetRequiredLevel", level, 0)
        initiative("GetActiveNeighborhood", active)
        initiative("IsViewingActiveNeighborhood", function(h) return active(h) ~= nil and active(h) == viewing(h) end, false)
        initiative("IsPlayerInNeighborhoodGroup", function(h) return enabled(h) and settings(h).inGroup == true end, false)
        initiative("GetAvailableHouseXP", function(h) return access(h) and settings(h).availableXP or 0 end, 0)
        initiative("SetViewingNeighborhood", function(h, guid)
            if cycle(h, guid) then settings(h).viewing = guid end
        end)
        initiative("SetActiveNeighborhood", function(h, guid)
            if access(h) and cycle(h, guid) and active(h) ~= guid then
                settings(h).active = guid
                fire("INITIATIVE_TASKS_TRACKED_UPDATED")
                fire("NEIGHBORHOOD_INITIATIVE_UPDATED")
            end
        end)
        local function snapshot(h, row)
            if row then
                local data = copy(row)
                data.neighborhoodGUID = viewing(h)
                return data
            end
        end
        initiative("GetNeighborhoodInitiativeInfo", function(h) return snapshot(h, cycle(h)) end)
        local function log(h) return (settings(h).logs or {})[viewing(h)] end
        initiative("GetInitiativeActivityLogInfo", function(h) return snapshot(h, log(h)) end)
        initiative("RequestInitiativeActivityLog", function(h)
            local row = log(h)
            if access(h) and row then row.isLoaded = true; fire("INITIATIVE_ACTIVITY_LOG_UPDATED") end
        end)
        initiative("RequestNeighborhoodInitiativeInfo", function(h)
            local row = cycle(h)
            if row then row.isLoaded = true; fire("NEIGHBORHOOD_INITIATIVE_UPDATED") end
        end)
        initiative("GetInitiativeTaskInfo", function(h, id) return copy(task(h, id)) end)
        initiative("GetInitiativeTaskChatLink", function(h, id) return (task(h, id) or {}).link end)
        initiative("GetInitiativeTaskRewardScaling", function(h, id, amount)
            return math.floor(amount * ((task(h, id) or {}).rewardScale or 1))
        end, 0)
        initiative("GetTrackedInitiativeTasks", function(h)
            local ids = {}
            if active(h) then
                for _, t in ipairs((cycle(h, active(h)) or {}).tasks or {}) do if t.tracked then ids[#ids + 1] = t.ID end end
            end
            return { trackedIDs = ids }
        end, { trackedIDs = {} })
        for name, flag in pairs({ AddTrackedInitiativeTask = true, RemoveTrackedInitiativeTask = false }) do
            initiative(name, function(h, id)
                local t = task(h, id)
                if access(h) and active(h) == viewing(h) and t and (not not t.tracked) ~= flag then
                    t.tracked = flag
                    fire("INITIATIVE_TASKS_TRACKED_LIST_CHANGED", id, flag)
                    fire("INITIATIVE_TASKS_TRACKED_UPDATED")
                end
            end)
        end
    end
    -- HousingCatalogUI, HousingDecorUI and editor mode documentation. Disabled
    -- service reads an empty snapshot. Record IDs are scoped by entry type.
    do
        local c, d, b, e, m, i, cleanup = {}, {}, {}, {}, {}, {}, {}
        local function house() return S.housing.enabled and S.housing or {} end
        local function catalog() return house().catalog or {} end
        local function inside() return house().inside == true end
        local function editing(mode) return inside() and (mode and house().editorMode == mode or not mode and (house().editorMode or 0) > 0) end
        local function contains(ids, id)
            for _, v in ipairs(ids or {}) do if v == id then return true end end
            return false
        end
        local function entries() return catalog().entries or {} end
        local function decor() return house().decor or {} end
        local function entry(id, kind)
            if type(id) == "table" then kind, id = id.entryType, id.recordID end
            for _, row in pairs(entries()) do
                if row.recordID == id and (row.entryType or 1) == (kind or 1) then return row end
            end
        end
        local function variants(row)
            if not row then return {} end
            if not row.variants then
                row.variants = { { variantIdentifier = 0, numStored = row.totalNumStored or 0, dyeSlots = row.dyeSlots, exempt = row.exempt } }
            end
            return row.variants
        end
        local function variantKey(v) return v.variantIdentifier or v.subtypeIdentifier or (v.entryVariantID or {}).variantIdentifier or 0 end
        local function identifier(row, v)
            return { entryType = row.entryType or 1, recordID = row.recordID, variantIdentifier = variantKey(v) }
        end
        local function variant(id)
            local row = entry(id)
            for _, v in ipairs(variants(row)) do if variantKey(v) == variantKey(id) then return v, row end end
        end
        -- A variant's anonymous stack and individually identified instances are
        -- separate. Returning a placed GUID to storage keeps its dye choices.
        local function instances(row, v, stored)
            local ids = {}
            if (row.entryType or 1) == 1 then
                for guid, obj in pairs(decor()) do
                    if obj.decorID == row.recordID and not obj.preview and (obj.stored == true) == stored and
                        (not v or variantKey(obj) == variantKey(v)) then ids[#ids + 1] = guid end
                end
            end
            table.sort(ids)
            return ids
        end
        local function count(row, v) return (v.numStored or 0) + #instances(row, v, true) end
        local function destroyable(row, v)
            if row.exempt or v.exempt or row.isUniqueTrophy then return 0 end
            return math.min(v.destroyableInstanceCount or row.destroyableInstanceCount or math.huge, count(row, v))
        end
        local function info(row)
            if not row then return end
            local out = copy(row)
            out.variants, out.entryType, out.totalNumStored, out.destroyableInstanceCount = nil, row.entryType or 1, 0, 0
            out.totalNumPlaced = #instances(row, nil, false)
            for _, v in ipairs(variants(row)) do
                out.totalNumStored = out.totalNumStored + count(row, v)
                out.destroyableInstanceCount = out.destroyableInstanceCount + destroyable(row, v)
            end
            return out
        end
        c.GetCatalogEntryInfo = function(id) return info(entry(id)) end
        c.GetCatalogEntryInfoByRecordID = function(kind, id) return info(entry(id, kind)) end
        c.GetCatalogEntryInfoByItem = function(item)
            local id = tonumber(item) or tonumber(tostring(item):match("item:(%d+)"))
            for _, row in pairs(entries()) do if id and row.itemID == id or item and row.name == item then return info(row) end end
        end
        c.GetCatalogEntryDebugInfoForID = function(id) local row = entry(id); return row and copy(row.debugInfo) end
        c.GetCatalogEntryRefundTimeStampByRecordID = function(kind, id) local row = entry(id, kind); return row and row.refundTimeStamp end
        c.GetCatalogEntryVariantInfo = function(id)
            local v, row = variant(id)
            if v then return { entryVariantID = identifier(row, v), numStored = count(row, v), dyeSlots = copy(v.dyeSlots or {}) } end
        end
        c.GetAllVariantInfosForEntry = function(id)
            local row, out = entry(id), {}
            for _, v in ipairs(variants(row)) do out[#out + 1] = c.GetCatalogEntryVariantInfo(identifier(row, v)) end
            return out
        end
        c.GetDecorMaxOwnedCount = function() return catalog().maxOwned or 0 end
        c.GetDecorTotalOwnedCount = function()
            local total, exempt = 0, 0
            for _, row in pairs(entries()) do
                if (row.entryType or 1) == 1 then
                    for _, v in ipairs(variants(row)) do
                        local n = count(row, v)
                        total = total + n
                        if v.exempt or row.exempt or row.isUniqueTrophy then exempt = exempt + n end
                    end
                end
            end
            return total, exempt
        end
        c.GetDestroyableInstanceCount = function(id) local v, row = variant(id); return v and destroyable(row, v) or 0 end
        c.CanDestroyEntry = function(id) return c.GetDestroyableInstanceCount(id) > 0 end
        c.DestroyEntry = function(id, all)
            local v, row = variant(id)
            if not v or not c.CanDestroyEntry(id) then return end
            local n = all and destroyable(row, v) or 1
            local loose = math.min(n, v.numStored or 0)
            v.numStored = (v.numStored or 0) - loose
            local ids = instances(row, v, true)
            for j = 1, n - loose do decor()[ids[j]] = nil end
            fire("HOUSING_STORAGE_UPDATED")
        end
        local function category(group, field, id)
            local row = copy((catalog()[group] or {})[id])
            if not row then return end
            row.ID, row.anyStoredEntries = id, false
            for _, item in pairs(entries()) do
                if contains(item[field], id) and info(item).totalNumStored > 0 then row.anyStoredEntries = true; break end
            end
            return row
        end
        c.GetCatalogCategoryInfo = function(id) return category("categories", "categoryIDs", id) end
        c.GetCatalogSubcategoryInfo = function(id) return category("subcategories", "subcategoryIDs", id) end
        c.GetCatalogCategoryAndSubcategoryNames = function(id)
            local sub = c.GetCatalogSubcategoryInfo(id)
            if sub then local parent = c.GetCatalogCategoryInfo(sub.parentCategoryID); return parent and parent.name, sub.name end
        end
        local function categories(group, getter, params)
            local out, rows = {}, catalog()[group] or {}
            params = params or {}
            for id, row in pairs(rows) do
                if (not params.withStoredEntriesOnly or getter(id).anyStoredEntries) and
                    (not params.editorModeContext or not row.editorModes or contains(row.editorModes, params.editorModeContext)) and
                    (group ~= "categories" or id ~= 17 or params.includeFeaturedCategory) then out[#out + 1] = id end
            end
            table.sort(out, function(a, b) return (rows[a].orderIndex or a) < (rows[b].orderIndex or b) end)
            return out
        end
        c.SearchCatalogCategories = function(params) return categories("categories", c.GetCatalogCategoryInfo, params) end
        c.SearchCatalogSubcategories = function(params) return categories("subcategories", c.GetCatalogSubcategoryInfo, params) end
        c.GetAllFilterTagGroups = function() return copy(catalog().tagGroups or {}) end
        -- HousingCatalogSearcherAPI. Results are snapshots. Each searcher has
        -- independent filters and a synchronous completion callback.
        c.CreateCatalogSearcher = function()
            if not house().enabled then return end
            local q, results, total, tags = {}, {}, 0, {}
            local filters = { SearchText = "", SortType = 0, Collected = true, Uncollected = true, AllowedIndoors = true, AllowedOutdoors = true }
            local function matches(row, v, n)
                local f = filters
                if not (row.name or ""):lower():find(f.SearchText:lower(), 1, true) then return false end
                if f.FilteredCategoryID and f.FilteredCategoryID ~= 18 and not contains(row.categoryIDs, f.FilteredCategoryID) then return false end
                if f.FilteredSubcategoryID and not contains(row.subcategoryIDs, f.FilteredSubcategoryID) then return false end
                if f.EditorModeContext and row.editorModes and not contains(row.editorModes, f.EditorModeContext) then return false end
                if f.StoredOnly and n == 0 or f.CustomizableOnly and not row.canCustomize or f.BaseVariantOnly and variantKey(v) ~= 0 then return false end
                if f.FirstAcquisitionBonusOnly and not row.firstAcquisitionBonus then return false end
                if not (f.AllowedIndoors and row.isAllowedIndoors ~= false or f.AllowedOutdoors and row.isAllowedOutdoors ~= false) then return false end
                for _, group in pairs(tags) do
                    for id, active in pairs(group) do if not active and (row.dataTagsByID or {})[id] then return false end end
                end
                local owned = n + #instances(row, v, false) > 0
                return owned and f.Collected or not owned and f.Uncollected
            end
            local function search(all)
                local out, n = {}, 0
                for _, row in pairs(entries()) do
                    for _, v in ipairs(variants(row)) do
                        local stored = count(row, v)
                        if all or matches(row, v, stored) then
                            out[#out + 1] = identifier(row, v)
                            n = n + stored + #instances(row, v, false)
                        end
                    end
                end
                table.sort(out, function(a, b)
                    local x, y = entry(a), entry(b)
                    local k = filters.SortType == 1 and "name" or "dateAdded"
                    if x[k] and y[k] and x[k] ~= y[k] then return x[k] < y[k] end
                    if a.entryType ~= b.entryType then return a.entryType < b.entryType end
                    if a.recordID ~= b.recordID then return a.recordID < b.recordID end
                    return a.variantIdentifier < b.variantIdentifier
                end)
                return out, n
            end
            function q:RunSearch()
                results, total = search(false)
                if self.callback then self.callback() end
            end
            function q:SetResultsUpdatedCallback(fn) self.callback = fn end
            function q:SetAutoUpdateOnParamChanges(value) self.auto = value end
            function q:IsSearchInProgress() return false end
            function q:GetAllSearchItems() return (search(true)) end
            function q:GetNumSearchItems() return #self:GetAllSearchItems() end
            function q:GetCatalogSearchResults() return copy(results) end
            function q:GetSearchCount() return total end
            for _, key in ipairs({ "SearchText", "SortType", "EditorModeContext", "FilteredCategoryID", "FilteredSubcategoryID",
                "Collected", "Uncollected", "AllowedIndoors", "AllowedOutdoors", "StoredOnly", "CustomizableOnly", "BaseVariantOnly", "FirstAcquisitionBonusOnly" }) do
                q["Set" .. key] = function(self, value) filters[key] = value; if self.auto then self:RunSearch() end end
                q["Get" .. key] = function() return filters[key] end
                q["Is" .. key .. "Active"] = function() return filters[key] == true end
                q["Toggle" .. key] = function(self) self["Set" .. key](self, not filters[key]) end
            end
            function q:GetFilterTagStatus(group, id) return (tags[group] or {})[id] ~= false end
            function q:SetFilterTagStatus(group, id, value)
                tags[group] = tags[group] or {}
                tags[group][id] = value
                if self.auto then self:RunSearch() end
            end
            function q:ToggleFilterTag(group, id) self:SetFilterTagStatus(group, id, not self:GetFilterTagStatus(group, id)) end
            function q:SetAllInFilterTagGroup(group, value)
                for _, g in ipairs(c.GetAllFilterTagGroups()) do
                    if g.groupID == group then
                        tags[group] = {}
                        for _, tag in ipairs(g.tags) do tags[group][tag.tagID] = value end
                    end
                end
                if self.auto then self:RunSearch() end
            end
            return q
        end

        local function placed(guid)
            local obj = decor()[guid]
            if inside() and obj and not obj.stored then return obj end
        end
        local function selected() return placed(house().selectedDecorGUID) end
        local function hovered() return placed(house().hoveredDecorGUID) end
        local function unselect(guid)
            local h = house()
            if guid == h.selectedDecorGUID then h.selectedDecorGUID, h.dyes, h.movement = nil, nil, nil end
            if guid == h.hoveredDecorGUID then h.hoveredDecorGUID = nil end
        end
        local function changed() fire("HOUSING_STORAGE_UPDATED"); fire("HOUSING_NUM_DECOR_PLACED_CHANGED") end
        local function cart()
            local cat = catalog()
            cat.previewCart = cat.previewCart or {}
            return cat.previewCart
        end
        c.GetCartSizeLimit = function() return catalog().cartSizeLimit or 0 end
        c.GetBundleInfo = function(id) return copy((catalog().bundles or {})[id]) end
        c.GetMarketInfoForDecor = function(id) return copy((catalog().market or {})[id]) end
        c.GetFeaturedBundles = function() return copy(catalog().featuredBundles or {}) end
        c.GetFeaturedSmallProducts = function() return copy(catalog().featuredProducts or {}) end
        c.HasFeaturedEntries = function() return #c.GetFeaturedBundles() + #c.GetFeaturedSmallProducts() > 0 end
        c.GetFeaturedDecor = function()
            local out = c.GetFeaturedSmallProducts()
            for _, product in ipairs(out) do
                local id = product.entryVariantID
                if id then id.subtypeIdentifier, id.entrySubtype, product.entryID = id.variantIdentifier, 1, id end
            end
            return out
        end
        c.IsPreviewCartItemShown = function(guid) local v = cart()[guid]; return v ~= nil and v.shown ~= false end
        c.SetPreviewCartItemShown = function(guid, shown) if cart()[guid] then cart()[guid].shown = shown end end
        c.DeletePreviewCartDecor = function(guid)
            if not cart()[guid] then return end
            cart()[guid] = nil
            if decor()[guid] and decor()[guid].preview then decor()[guid] = nil; unselect(guid) end
            if house().previewDecorGUID == guid then house().previewDecorGUID = nil end
            fire("HOUSING_DECOR_PREVIEW_LIST_UPDATED")
        end
        c.PromotePreviewDecor = function(id, guid)
            local obj = placed(guid)
            if not obj or not obj.preview or obj.decorID ~= id then return false end
            local v = variant({ recordID = id, entryType = 1, variantIdentifier = variantKey(obj) })
            if not v or (v.numStored or 0) < 1 then return false end
            v.numStored, obj.preview = v.numStored - 1, nil
            c.DeletePreviewCartDecor(guid)
            changed()
            return true
        end
        c.HousingMarketActionAddToCart = function(id, preview)
            local cat = catalog()
            cat.cart = cat.cart or {}
            if #cat.cart < c.GetCartSizeLimit() then cat.cart[#cat.cart + 1] = { productID = id, withPreview = preview } end
        end
        c.HousingMarketActionRemoveFromCart = function(id)
            for k, p in ipairs(catalog().cart or {}) do if p.productID == id then table.remove(catalog().cart, k); break end end
            for guid, p in pairs(cart()) do if p.productID == id then c.DeletePreviewCartDecor(guid) end end
        end
        c.HousingMarketActionClearCart = function()
            catalog().cart = {}
            for guid in pairs(cart()) do c.DeletePreviewCartDecor(guid) end
        end
        c.HousingMarketActionViewBundle = function(id) catalog().viewBundle = id end
        c.HousingMarketActionViewInStore = function(id) catalog().viewProduct = id end
        c.RequestHousingMarketInfoRefresh = function() if house().enabled then catalog().refreshRequested = true end end
        c.RequestHousingMarketRefundInfo = function() if house().enabled then catalog().refundRequested = true end end
        d.GetDecorName = function(id) local row = entry(id); return row and row.name end
        d.GetDecorIcon = function(id) local row = entry(id); return row and (row.iconTexture or row.icon) end
        d.GetDecorHyperlink = function(id) local row = entry(id); return row and row.hyperLink end
        d.GetDecorCanAttachPet = function(id) local row = entry(id); return row ~= nil and row.canAttachPet == true end
        d.GetDecorInstanceInfoForGUID = function(guid)
            local obj = placed(guid)
            if not obj then return end
            local row, out = entry(obj.decorID) or {}, copy(obj)
            out.decorGUID, out.name = guid, obj.name or row.name
            for _, k in ipairs({ "isAllowedIndoors", "isAllowedOutdoors", "canAttachPet", "size", "dataTagsByID", "dyeSlots" }) do
                if out[k] == nil then out[k] = copy(row[k]) end
            end
            if out.canBeCustomized == nil then out.canBeCustomized = row.canCustomize end
            return out
        end
        d.GetDecorDebugInfoForGUID = function(guid) local obj = placed(guid); return obj and copy(obj.debugInfo) end
        d.GetSelectedDecorDebugInfo = function() return d.GetDecorDebugInfoForGUID(house().selectedDecorGUID) end
        d.GetHoveredDecorDebugInfo = function() return d.GetDecorDebugInfoForGUID(house().hoveredDecorGUID) end
        d.GetSelectedDecorInfo = function() return d.GetDecorInstanceInfoForGUID(house().selectedDecorGUID) end
        d.GetHoveredDecorInfo = function() return d.GetDecorInstanceInfoForGUID(house().hoveredDecorGUID) end
        d.IsDecorSelected = function() return selected() ~= nil end
        d.IsHoveringDecor = function() return hovered() ~= nil end
        d.IsHouseExteriorHovered = function() return inside() and house().exteriorHovered == true end
        d.IsHouseExteriorDoorHovered = function() return inside() and house().doorHovered == true end
        d.GetAllPlacedDecor = function()
            local out = {}
            for guid, obj in pairs(decor()) do
                if placed(guid) and not obj.preview then out[#out + 1] = { decorGUID = guid, name = obj.name or d.GetDecorName(obj.decorID) } end
            end
            table.sort(out, function(a, b) return a.decorGUID < b.decorGUID end)
            return out
        end
        d.GetNumDecorPlaced = function() return #d.GetAllPlacedDecor() end
        d.GetNumPreviewDecor = function()
            local n = 0
            for guid, obj in pairs(decor()) do if placed(guid) and obj.preview then n = n + 1 end end
            return n
        end
        d.AnyDecorPlacedInRoom = function(room)
            for guid, obj in pairs(decor()) do if placed(guid) and not obj.preview and obj.roomGUID == room then return true end end
            return false
        end
        d.SetPlacedDecorEntrySelected = function(guid, value)
            local h = house()
            if not editing() or not placed(guid) or not value and h.selectedDecorGUID ~= guid then return end
            h.selectedDecorGUID, h.dyes, h.movement = value and guid or nil, nil, nil
        end
        d.SetPlacedDecorEntryHovered = function(guid, value)
            if placed(guid) and (value or house().hoveredDecorGUID == guid) then house().hoveredDecorGUID = value and guid or nil end
        end
        d.RemovePlacedDecorEntry = function(guid)
            local obj = placed(guid)
            if not editing() or not obj or obj.isLocked or obj.canBeRemoved == false then return end
            if obj.preview then c.DeletePreviewCartDecor(guid); return end
            obj.stored, obj.roomGUID = true, nil
            unselect(guid)
            fire("HOUSING_DECOR_REMOVED", guid)
            changed()
        end
        d.RemoveSelectedDecor = function() d.RemovePlacedDecorEntry(house().selectedDecorGUID) end
        local function owned() return inside() and house().houseGUID ~= nil and house().ownsCurrentHouse ~= false end
        d.GetAllMaxPlacementBudgets = function()
            if not owned() then return end
            local max = house().maxBudgets or {}
            local indoor = copy(max.interior or {})
            indoor[0] = (house().layout or {}).budget or indoor[0]
            return indoor, copy(max.exterior or {})
        end
        d.GetAllSpentPlacementBudgets = function()
            if not owned() then return end
            local indoor, outdoor = { [0] = 0, 0, 0 }, { 0, 0 }
            for _, room in pairs((house().layout or {}).rooms or {}) do indoor[0] = indoor[0] + (room.cost or 0) end
            for guid, obj in pairs(decor()) do
                if placed(guid) and not obj.preview then
                    local spent = obj.outdoors and outdoor or indoor
                    spent[1] = spent[1] + (obj.placementCost or (entry(obj.decorID) or {}).placementCost or 0)
                    if obj.petID then spent[2] = spent[2] + 1 end
                end
            end
            return indoor, outdoor
        end
        local function budget(fn, key)
            local indoor, outdoor = fn()
            if indoor then return (house().onPlot and outdoor or indoor)[key] end
        end
        d.GetMaxPlacementBudget = function() return budget(d.GetAllMaxPlacementBudgets, 1) end
        d.GetMaxPetPlacementBudget = function() return budget(d.GetAllMaxPlacementBudgets, 2) end
        d.GetSpentPlacementBudget = function() return budget(d.GetAllSpentPlacementBudgets, 1) end
        d.GetSpentPetPlacementBudget = function() return budget(d.GetAllSpentPlacementBudgets, 2) end
        d.HasMaxPlacementBudget = function() return d.GetMaxPlacementBudget() ~= nil end
        d.GetDecorAssignedPetName = function(guid)
            local obj = placed(guid)
            return obj and (house().pets or {})[obj.petID]
        end
        local function flag(key, event, mode)
            return function(value)
                if editing(mode) and house()[key] ~= value then house()[key] = value; fire(event, value) end
            end
        end
        d.SetGridVisible = flag("gridVisible", "HOUSING_DECOR_GRID_VISIBILITY_STATUS_CHANGED")
        d.IsGridVisible = function() return inside() and house().gridVisible == true end
        local preview = flag("previewState", "HOUSING_DECOR_PREVIEW_STATE_CHANGED")
        d.EnterPreviewState = function() preview(true) end
        d.ExitPreviewState = function() preview(false) end
        d.IsPreviewState = function() return inside() and house().previewState == true end
        d.IsModeDisabledForPreviewState = function(mode) return contains(house().disabledPreviewModes, mode) end
        d.CancelActiveEditing = function()
            local h = house()
            h.pendingDecor, h.movement, h.exteriorRotation, h.dyes = nil, nil, nil, nil
        end
        d.CommitDecorMovement = function()
            local obj = selected()
            if not editing() or not obj or obj.isLocked then return end
            for key, value in pairs(house().movement or {}) do obj[key] = value end
            house().movement = nil
        end
        b.SetFreePlaceEnabled = flag("freePlace", "HOUSING_DECOR_FREE_PLACE_STATUS_CHANGED", 1)
        b.SetGridSnapEnabled = flag("gridSnap", "HOUSING_DECOR_GRID_SNAP_STATUS_CHANGED", 1)
        b.IsGridSnapEnabled = function() return inside() and house().gridSnap == true end
        b.IsFreePlaceEnabled = function() return inside() and house().freePlace == true end
        b.IsHouseExteriorSelected = function() return inside() and house().exteriorSelected == true end
        b.IsPlacingNewDecor = function() return editing(1) and house().pendingDecor ~= nil end
        local function fits(row)
            local max = d.GetMaxPlacementBudget()
            return editing(1) and row and (row.entryType or 1) == 1 and
                (house().onPlot and row.isAllowedOutdoors ~= false or not house().onPlot and row.isAllowedIndoors ~= false) and
                (not max or d.GetSpentPlacementBudget() + (row.placementCost or 0) <= max)
        end
        b.StartPlacingNewDecor = function(id)
            local v, row = variant(id)
            if v and fits(row) and count(row, v) > 0 then house().pendingDecor = { id = identifier(row, v) } end
        end
        b.StartPlacingPreviewDecor = function(id, bundle)
            if fits(entry(id)) then house().pendingDecor = { id = { recordID = id, entryType = 1 }, preview = true, bundle = bundle } end
        end
        b.FinishPlacingNewDecor = function()
            local h, pending = house(), house().pendingDecor
            if not pending then return end
            local row = entry(pending.id)
            if not fits(row) then return end
            h.decor = h.decor or {}
            local guid, obj
            if not pending.preview then
                local v = variant(pending.id)
                if not v or count(row, v) == 0 then return end
                guid = instances(row, v, true)[1]
                if guid then obj = h.decor[guid]
                else
                    v.numStored = v.numStored - 1
                    obj = { variantIdentifier = variantKey(v), dyeSlots = copy(v.dyeSlots) }
                end
            else obj = { preview = true } end
            if not guid then
                repeat h.sequence = (h.sequence or 0) + 1; guid = "Decor-" .. h.sequence until not h.decor[guid]
            end
            obj.decorID, obj.stored, obj.outdoors, obj.roomGUID = row.recordID, false, h.onPlot, h.currentRoomGUID
            h.decor[guid], h.pendingDecor = obj, nil
            if pending.preview then
                h.previewDecorGUID = guid
                cart()[guid] = { decorGUID = guid, decorID = row.recordID, bundleCatalogShopProductID = pending.bundle,
                    productID = (c.GetMarketInfoForDecor(row.recordID) or {}).productID }
            end
            d.SetPlacedDecorEntrySelected(guid, true)
            changed()
        end
        b.RotateDecor = function(amount)
            local obj = selected()
            if not editing(1) or not obj or obj.isLocked then return end
            local h = house()
            h.movement = h.movement or {}
            h.movement.rotation = ((h.movement.rotation or obj.rotation or 0) + amount) % 360
        end
        b.RotateHouseExterior = function(amount)
            local h = house()
            if editing(1) and h.exteriorSelected and h.exterior then h.exteriorRotation = ((h.exteriorRotation or h.exterior.rotation or 0) + amount) % 360 end
        end
        b.CommitHouseExteriorPosition = function()
            local h = house()
            if editing() and h.exterior and h.exteriorRotation then h.exterior.rotation, h.exteriorRotation = h.exteriorRotation, nil end
        end

        e.GetPrecisionSubmodeRestriction = function(mode)
            if not editing(2) then return 1 end
            if mode == 2 and house().exteriorSelected then return 2 end
            if mode == 2 and selected() and selected().isWMO then return 3 end
            return 0
        end
        e.GetPrecisionSubmode = function() if editing(2) then return house().precisionSubmode or 0 end end
        e.SetPrecisionSubmode = function(mode)
            if e.GetPrecisionSubmodeRestriction(mode) == 0 and mode >= 0 and mode <= 2 then
                house().precisionSubmode = mode
                fire("HOUSING_DECOR_PRECISION_SUBMODE_CHANGED", mode)
            end
        end
        e.SelectNextRotationAxis = function() if editing(2) then house().rotationAxis = ((house().rotationAxis or 0) + 1) % 3 end end
        e.ResetPrecisionChanges = function(current)
            local h = house()
            if not editing(2) or not h.movement then return end
            if current then h.movement[({ [0] = "position", "rotation", "scale" })[e.GetPrecisionSubmode()]] = nil
            else h.movement = nil end
        end
        e.SetPrecisionIncrementingActive = function(kind, active)
            local h, obj = house(), selected()
            if not editing(2) or not obj or obj.isLocked then return end
            h.incrementing = h.incrementing or {}
            if not active then h.incrementing[kind] = nil; return end
            if h.incrementing[kind] then return end
            h.incrementing[kind] = true
            h.movement = h.movement or {}
            local change, step = h.movement, h.precisionStep or 1
            local axis = ({ [1] = "x", [2] = "x", [4] = "y", [8] = "y", [16] = "z", [32] = "z" })[kind]
            if axis then
                local pos = change.position or copy(obj.position or {})
                pos[axis] = (pos[axis] or 0) + ((kind == 1 or kind == 8 or kind == 32) and -step or step)
                change.position = pos
            elseif kind == 64 or kind == 128 then
                change.rotation = ((change.rotation or obj.rotation or 0) + (kind == 64 and -step or step)) % 360
            elseif (kind == 256 or kind == 512) and e.GetPrecisionSubmodeRestriction(2) == 0 then
                change.scale = math.max(0, (change.scale or obj.scale or 1) + (kind == 256 and step or -step))
            end
        end
        i.EnterInspectMode = function()
            if inside() then house().inspecting = true; fire("HOUSING_INSPECT_MODE_STATE_UPDATED") end
        end
        i.ExitInspectMode = function()
            if house().inspecting then house().inspecting = nil; fire("HOUSING_INSPECT_MODE_STATE_UPDATED") end
        end
        i.IsInInspectMode = function() return inside() and house().inspecting == true end
        i.IsHoveringDecor = function() return i.IsInInspectMode() and d.IsHoveringDecor() end
        i.GetHoveredDecorGUID = function() if i.IsHoveringDecor() then return house().hoveredDecorGUID end end
        local function recent(key, id)
            local h = house()
            h[key] = h[key] or {}
            for k, v in ipairs(h[key]) do if v == id then table.remove(h[key], k); break end end
            table.insert(h[key], 1, id)
        end
        m.GetRecentlyUsedDyes = function() return copy(house().recentDyes or {}) end
        m.GetRecentlyUsedThemeSets = function() return copy(house().recentThemes or {}) end
        m.GetRecentlyUsedWallpapers = function() return copy(house().recentWallpapers or {}) end
        m.ApplyDyeToSelectedDecor = function(slot, color)
            local obj = d.GetSelectedDecorInfo()
            if not editing(4) or not obj or obj.isLocked or obj.canBeCustomized == false then return end
            for _, v in ipairs(obj.dyeSlots or {}) do
                if v.ID == slot then
                    local h = house()
                    h.dyes = h.dyes or {}
                    if color == v.dyeColorID then h.dyes[slot] = nil
                    else h.dyes[slot] = { dyeSlotID = slot, dyeColorID = color } end
                    return
                end
            end
        end
        m.ClearDyesForSelectedDecor = function() house().dyes = nil end
        m.GetPreviewDyesOnSelectedDecor = function()
            local out = {}
            for _, v in ipairs((d.GetSelectedDecorInfo() or {}).dyeSlots or {}) do
                local dye = (house().dyes or {})[v.ID]
                if dye then out[#out + 1] = copy(dye) end
            end
            return out
        end
        local function dyes(clear)
            local n = 0
            for _, v in ipairs(m.GetPreviewDyesOnSelectedDecor()) do if (v.dyeColorID == nil) == clear then n = n + 1 end end
            return n
        end
        m.GetNumDyesToRemoveOnSelectedDecor = function() return dyes(true) end
        m.GetNumDyesToSpendOnSelectedDecor = function() return dyes(false) end
        m.CommitDyesForSelectedDecor = function()
            local h, obj = house(), selected()
            if not editing(4) or not obj or obj.isLocked or #m.GetPreviewDyesOnSelectedDecor() == 0 then return false end
            obj.dyeSlots = d.GetSelectedDecorInfo().dyeSlots
            for _, v in ipairs(obj.dyeSlots) do
                local dye = h.dyes[v.ID]
                if dye then
                    v.dyeColorID, v.dyeColorName = dye.dyeColorID, nil
                    if dye.dyeColorID then recent("recentDyes", dye.dyeColorID) end
                end
            end
            h.dyes = nil
            fire("HOUSING_DECOR_CUSTOMIZATION_CHANGED", h.selectedDecorGUID)
            return true
        end
        m.GetSelectedDecorPetInfo = function() local obj = selected(); if obj then return obj.petID, obj.petBehavior end end
        m.ApplyPetToSelectedDecor = function(id, behavior)
            local obj = selected()
            if not editing(4) or not obj or obj.isLocked or not d.GetSelectedDecorInfo().canAttachPet then return end
            local max = d.GetMaxPetPlacementBudget()
            if id and not obj.petID and max and d.GetSpentPetPlacementBudget() >= max then return end
            obj.petID, obj.petBehavior = id, id and behavior or nil
            fire("HOUSING_DECOR_CUSTOMIZATION_CHANGED", house().selectedDecorGUID)
        end
        local function components(guid)
            local h = house()
            local room = ((h.layout or {}).rooms or {})[guid or h.currentRoomGUID]
            return inside() and room and room.components or {}
        end
        local function component(id)
            local row = copy(components()[id])
            if row then row.componentID, row.roomGUID = id, house().currentRoomGUID end
            return row
        end
        m.GetSelectedRoomComponentInfo = function() return component(house().selectedComponentID) end
        m.GetHoveredRoomComponentInfo = function() return component(house().hoveredComponentID) end
        m.IsRoomComponentSelected = function() return m.GetSelectedRoomComponentInfo() ~= nil end
        m.IsHoveringRoomComponent = function() return m.GetHoveredRoomComponentInfo() ~= nil end
        m.ClearTargetRoomComponent = function() house().selectedComponentID = nil end
        m.GetThemeSetInfo = function(id) return (house().themes or {})[id] end
        m.GetWallpapersForRoomComponentType = function(kind) return copy((house().wallpapers or {})[kind] or {}) end
        m.RoomComponentSupportsVariant = function(id, value)
            local row = components()[id]
            return row ~= nil and contains(row.variants, value)
        end
        m.RoomConnectionSupportsDoorType = function(guid, id, value)
            local row = components(guid)[id]
            return row ~= nil and contains(row.doorTypes, value)
        end
        m.SetRoomComponentCeilingType = function(guid, id, value)
            local row = components(guid)[id]
            if editing(4) and row and row.type == 3 and row.canBeCustomized ~= false and
                (not row.variants or contains(row.variants, value)) then row.ceilingType = value end
        end
        m.SetRoomComponentDoorType = function(guid, id, value)
            if editing(4) and m.RoomConnectionSupportsDoorType(guid, id, value) then components(guid)[id].doorType = value end
        end
        local function apply(id, all, wallpaper)
            if not editing(4) then return end
            for key, row in pairs(components()) do
                if row.canBeCustomized ~= false and (all and (not wallpaper or row.type == 1 or row.type == 6) or not all and key == house().selectedComponentID) then
                    if wallpaper then
                        row.currentRoomComponentTextureRecID = id
                        recent("recentWallpapers", id)
                    elseif not row.availableThemeSets or contains(row.availableThemeSets, id) then
                        row.currentThemeSet = id
                        recent("recentThemes", id)
                    end
                end
            end
        end
        m.ApplyThemeToRoom = function(id) apply(id, true, false) end
        m.ApplyThemeToSelectedRoomComponent = function(id) apply(id, false, false) end
        m.ApplyWallpaperToAllWalls = function(id) apply(id, true, true) end
        m.ApplyWallpaperToSelectedRoomComponent = function(id) apply(id, false, true) end
        local function share(target, names)
            for key in names:gmatch("%S+") do target[key] = d[key] end
        end
        for _, target in ipairs({ b, e, m }) do share(target, "CancelActiveEditing GetHoveredDecorInfo GetSelectedDecorInfo IsDecorSelected IsHoveringDecor") end
        for _, target in ipairs({ b, e }) do share(target, "CommitDecorMovement IsGridVisible IsHouseExteriorHovered RemoveSelectedDecor SetGridVisible") end
        e.IsHouseExteriorSelected, e.CommitHouseExteriorPosition = b.IsHouseExteriorSelected, b.CommitHouseExteriorPosition
        share(m, "IsHouseExteriorDoorHovered")
        share(cleanup, "GetHoveredDecorInfo IsHoveringDecor RemoveSelectedDecor")
        for suffix, methods in pairs({ Catalog = c, Decor = d, BasicMode = b, ExpertMode = e, InspectMode = i, CustomizeMode = m, CleanupMode = cleanup }) do
            for name, fn in pairs(methods) do def("C_Housing" .. suffix .. "." .. name, fn) end
        end
    end
    -- DelvesUI and DelvesDifficultyPicker. A party can have an active tier
    -- without the player being inside the instance or viewing its entrance.
    do
        area("delves", nil, {})
        local function api(name, fn) def("C_DelvesUI." .. name, fn) end
        local function entrance() return S.delves.entrance or {} end
        local function companion(id) return (S.delves.companions or {})[id or S.delves.companionID] or {} end
        local function active() return (S.scenario or {}).delve == true or S.delves.activeTier ~= nil end
        if client == "forever" then
            local setDelves = capi.areas.delves
            local function eligibleMembers(record)
                local members = {}
                for unit, eligible in pairs(record.eligible or {}) do
                    if eligible == true then members[unit] = true end
                end
                return members
            end
            capi.areas.delves = function(value)
                if value ~= false and (type(value) ~= "table"
                    or (value.activeTier ~= nil and type(value.activeTier) ~= "table")
                    or (value.eligible ~= nil and type(value.eligible) ~= "table")) then
                    error("delves needs a table with optional activeTier and eligible tables, or false", 0)
                end
                local previous, wasActive = S.delves, active()
                local events = setDelves(value)
                if not sameValue(previous.activeTier, S.delves.activeTier)
                    or ((wasActive or active()) and not sameValue(eligibleMembers(previous), eligibleMembers(S.delves))) then
                    events[#events + 1] = { "ACTIVE_DELVE_DATA_UPDATE", n = 1 }
                end
                return events
            end
        end
        api("HasActiveDelve", active)
        api("GetActiveDelveTier", function() return copy(S.delves.activeTier) end)
        api("HasActiveLair", function() return S.delves.activeLair ~= nil end)
        api("HasActiveLFGLair", function() return (S.delves.activeLair or {}).queueAsLFG == true end)
        api("IsInLair", function() return S.delves.inLair == true end)
        api("IsEligibleForActiveDelveRewards", function(unit)
            return active() and (S.delves.eligible or {})[unit] == true
        end)
        api("GetWorldTierDifficultyForActivePlayer", function()
            return S.delves.worldDifficulty or _G.Enum.WorldTierDifficulty.Normal
        end)
        api("GetCurrentDelvesSeasonNumber", function() return S.delves.season or 0 end)
        api("GetDelvesFactionForSeason", function() return S.delves.factionID or 0 end)
        api("GetDelvesAffixSpellsForSeason", function() return copy(S.delves.affixSpellIDs or {}) end)
        api("GetDelvesMinRequiredLevel", function() return S.delves.minRequiredLevel end)
        api("GetDelveEntranceBackgroundWidgetSetID", function() return entrance().backgroundWidgetSetID or 0 end)
        api("GetDelveEntranceDescriptionString", function() return entrance().description end)
        api("GetDelveEntranceHeaderString", function() return entrance().header end)
        api("GetDelveEntranceTitleString", function() return entrance().title end)
        api("GetDelveEntranceMapID", function() return entrance().mapID or 0 end)
        api("GetDelveEntranceTiers", function() return copy(entrance().tiers or {}) end)
        api("GetTieredEntranceType", function() return entrance().type or _G.Enum.TieredEntranceType.Invalid end)
        api("GetTieredEntranceOptionalAffixTraitTreeID", function() return entrance().affixTreeID end)
        api("GetTieredEntrancePDEID", function() return entrance().pdeID or 0 end)
        local function tier(number)
            for _, row in ipairs(entrance().tiers or {}) do
                if row.tier == number then return row end
            end
        end
        local function enabled(row)
            if not row or not row.unlocked then return false, row and row.lockedReason end
            if row.enabled == false then return false, row.failureReason end
            return true, nil
        end
        api("IsDelveEntranceTierEnabled", function(number) return enabled(tier(number)) end)
        api("RequestPartyEligibilityForDelveTiers", function(mapID)
            for _, member in ipairs((S.delves.party or {})[mapID] or {}) do
                fire("PARTY_ELIGIBILITY_FOR_DELVE_TIERS_CHANGED", member.playerName, member.maxEligibleLevel)
            end
        end)
        api("SelectDelveEntranceTier", function(number)
            local row = tier(number)
            if not enabled(row) then return end
            local kind, types = entrance().type, _G.Enum.TieredEntranceType
            if kind == types.WorldTier then
                S.delves.worldDifficulty = number
                return
            elseif kind == types.Lairs then
                S.delves.activeLair = copy(row)
            elseif kind == types.Delve then
                S.delves.activeTier = copy(row)
            else
                return
            end
            fire("WALK_IN_DATA_UPDATE")
        end)
        api("GetCompanionInfoForActivePlayer", function() return S.delves.companionID or 0 end)
        api("GetPlayerCompanionPDEID", function(id)
            local value = companion(id).pdeID
            if value then return value end
        end)
        for name, field in pairs({ CreatureDisplayInfo = "creatureDisplayInfoID", Faction = "factionID",
            FlavorNode = "flavorNodeID", ModelScene = "modelSceneID", RoleNode = "roleNodeID", TraitTree = "treeID" }) do
            api("Get" .. name .. "ForCompanion", function(id) return companion(id)[field] or 0 end)
        end
        api("GetLockedTextForCompanion", function(id) return companion(id).lockedText or "" end)
        api("GetFlavorNodeNameForCompanion", function(id) return companion(id).flavorNodeName or "" end)
        api("GetCurioNodeForCompanion", function(kind, id) return (companion(id).curioNodes or {})[kind] or 0 end)
        api("GetRoleSubtreeForCompanion", function(role, id) return (companion(id).roleSubtrees or {})[role] or 0 end)
        api("IsTraitTreeForCompanion", function(id)
            for _, row in pairs(S.delves.companions or {}) do
                if row.treeID and row.treeID == id then return true end
            end
            return false
        end)
        api("GetCurioLink", function(spell, rarity)
            return ((S.delves.curioLinks or {})[spell] or {})[rarity] or ""
        end)
        api("GetCurioRarityByTraitCondAccountElementID", function(id) return (S.delves.rarities or {})[id] end)
        api("GetUnseenCuriosBySlotType", function(slot, owned)
            local unseen, seen = {}, (S.delves.seen or {})[slot] or {}
            for _, id in ipairs(owned) do if not seen[id] then unseen[#unseen + 1] = id end end
            return unseen
        end)
        api("SaveSeenCuriosBySlotType", function(slot, owned)
            local h = S.delves
            h.seen = h.seen or {}
            h.seen[slot] = h.seen[slot] or {}
            for _, id in ipairs(owned) do h.seen[slot][id] = true end
        end)
        local function preview(id, context) return ((S.delves.previews or {})[id] or {})[context] or {} end
        def("C_Item.GetDelvePreviewItemLink", function(id, context) return preview(id, context).link end)
        def("C_Item.GetDelvePreviewItemQuality", function(id, context) return preview(id, context).quality or 0 end)
        def("C_AreaPoiInfo.GetDelvesForMap", function(id)
            local map = (((C() or {}).location or {}).maps or {})[id] or {}
            local ids = {}
            for _, poi in ipairs(map.pois or {}) do
                if poi.delve then ids[#ids + 1] = poi.areaPoiID end
            end
            return ids
        end)
    end
    -- ScenarioInfoDocumentation. The historical flat fixture describes the current step.
    -- A step ID is independent of stage order, including for optional bonus objectives.
    do
        local function scenarioInfo()
            local s = S.scenario
            if not s then return end
            return { name = s.name, scenarioID = s.scenarioID, currentStage = s.currentStage or 1, numStages = s.numStages or 1,
                flags = s.flags or 0, isComplete = s.isComplete == true or s.completed == true, xp = s.xp or 0, money = s.money or 0,
                type = s.type, area = s.area, uiTextureKit = s.uiTextureKit }
        end
        def("C_ScenarioInfo.GetScenarioInfo", scenarioInfo)
        def("C_ScenarioInfo.GetJailersTowerTypeString", function(runType)
            return ((S.scenario or {}).jailersTowerTypeNames or {})[runType]
        end)
        if client == "forever" then
            local function tower() return (S.scenario or {}).jailersTower end
            def("IsInJailersTower", function()
                return tower() ~= nil or ((C() or {}).instance or {}).jailersTower == true
            end)
            def("GetJailersTowerLevel", function() return (tower() or {}).level or 0 end)
            def("IsOnGroundFloorInJailersTower", function() return (tower() or {}).groundFloor == true end)
            def("IsJailersTowerLayerTimeLocked", function(layer) return ((tower() or {}).lockedLayers or {})[layer] end)
        end
        local setScenario = capi.areas.scenario
        local function finite(n) return type(n) == "number" and math.abs(n) < math.huge end
        local function criteriaByID(s)
            local rows, bonus = {}, {}
            local function add(list, isBonus)
                if type(list) ~= "table" then return end
                for _, row in ipairs(list) do
                    if type(row) == "table" and finite(row.criteriaID) then
                        rows[row.criteriaID], bonus[row.criteriaID] = row, isBonus
                    end
                end
            end
            add(s.criteria)
            if type(s.steps) == "table" then
                for _, step in pairs(s.steps) do
                    if type(step) == "table" then add(step.criteria, step.isBonusStep == true) end
                end
            end
            return rows, bonus
        end
        local function pois(s) return type(s) == "table" and s.iconsByMap or {} end
        local function activeSpells(s)
            local step = type(s.steps) == "table" and s.steps[s.stepID or s.currentStage or 1]
            return type(step) == "table" and step.spells or {}
        end
        local function tieredSpells(s)
            if s and s.tieredEntrance == true then return s.tieredEntranceSpells end
        end
        local function applyScenario(v, old)
            local events = setScenario(v)
            if not sameValue(pois(old), pois(v)) then
                events[#events + 1] = { "SCENARIO_POI_UPDATE", n = 1 }
            end
            return events
        end
        capi.areas.scenario = function(v)
            local old = S.scenario
            if type(v) ~= "table" then return applyScenario(v, old) end
            local names = v.jailersTowerTypeNames
            if names ~= nil then
                assert(type(names) == "table", "scenario.jailersTowerTypeNames needs a run type map")
                for id, name in pairs(names) do
                    assert(nonnegativeInteger(id) and id <= _G.Enum.JailersTowerTypeMeta.MaxValue and type(name) == "string",
                        "scenario.jailersTowerTypeNames needs a run type map")
                end
            end
            local tower = v.jailersTower
            if client == "forever" and tower ~= nil then
                assert(type(tower) == "table" and (tower.level == nil or nonnegativeInteger(tower.level))
                    and (tower.groundFloor == nil or type(tower.groundFloor) == "boolean")
                    and (tower.lockedLayers == nil or type(tower.lockedLayers) == "table"),
                    "scenario.jailersTower needs a level, groundFloor flag or locked layers")
                for layer, reason in pairs(tower.lockedLayers or {}) do
                    assert(nonnegativeInteger(layer) and layer > 0 and type(reason) == "string",
                        "scenario.jailersTower.lockedLayers needs text by layer")
                end
            end
            local info = v.displayInfo
            if info ~= nil then
                assert(type(info) == "table", "scenario.displayInfo needs a table")
                local color = info.themeColor
                assert(color == nil or type(color) == "table" and finite(color.r) and finite(color.g) and finite(color.b),
                    "scenario themeColor needs RGB values")
                assert(info.startSoundKitID == nil or finite(info.startSoundKitID), "scenario startSoundKitID needs a number")
            end
            if v.iconsByMap ~= nil then
                assert(type(v.iconsByMap) == "table", "scenario.iconsByMap needs a map of icon lists")
                for id, icons in pairs(v.iconsByMap) do
                    assert(finite(id) and id > 0 and id % 1 == 0 and type(icons) == "table", "scenario icons need a map ID")
                    local count = 0
                    for i, icon in pairs(icons) do
                        count = count + 1
                        assert(finite(i) and i % 1 == 0 and i > 0 and i <= #icons and type(icon) == "table"
                            and finite(icon.x) and finite(icon.y) and type(icon.atlas) == "string" and type(icon.description) == "string",
                            "scenario icons need a list of x, y, atlas and description records")
                    end
                    assert(count == #icons, "scenario icons need consecutive indices")
                end
            end
            assert(v.tieredEntrance == nil or type(v.tieredEntrance) == "boolean",
                "scenario.tieredEntrance needs a boolean")
            local spells = v.tieredEntranceSpells
            if spells ~= nil then
                assert(type(spells) == "table", "scenario.tieredEntranceSpells needs a list of spell IDs")
                local count = 0
                for index, id in pairs(spells) do
                    assert(finite(index) and index >= 1 and index <= #spells and index % 1 == 0
                        and finite(id) and id > 0 and id % 1 == 0, "scenario.tieredEntranceSpells needs a list of spell IDs")
                    count = count + 1
                end
                assert(count == #spells, "scenario.tieredEntranceSpells needs a list of spell IDs")
            end
            local events = applyScenario(v, old)
            if type(old) == "table" and old.scenarioID == v.scenarioID
                and (v.scenarioID ~= nil or old.name == v.name) then
                if (v.stepID or v.currentStage or 1) ~= (old.stepID or old.currentStage or 1) then
                    events[1] = { "SCENARIO_UPDATE", true, n = 2 }
                elseif not sameValue(activeSpells(old), activeSpells(v))
                    or not sameValue(tieredSpells(old), tieredSpells(v)) then
                    events[#events + 1] = { "SCENARIO_SPELL_UPDATE", n = 1 }
                end
                local previous, changed = criteriaByID(old), {}
                local current, bonus = criteriaByID(v)
                for id, row in pairs(current) do
                    if not sameValue(previous[id], row) then changed[#changed + 1] = id end
                end
                table.sort(changed)
                for _, id in ipairs(changed) do
                    events[#events + 1] = { "SCENARIO_CRITERIA_UPDATE", id, n = 2 }
                    -- BonusObjectiveTracker resolves the criteria ID against its bonus steps.
                    if client == "forever" and bonus[id] and previous[id] and previous[id].completed ~= true and current[id].completed == true then
                        events[#events + 1] = { "CRITERIA_COMPLETE", id, n = 2 }
                    end
                end
                if (v.isComplete == true or v.completed == true) and old.isComplete ~= true and old.completed ~= true then
                    events[#events + 1] = { "SCENARIO_COMPLETED", v.rewardQuestID, v.xp, v.money, n = 4 }
                end
            end
            return events
        end
        def("C_ScenarioInfo.GetDisplayInfo", function()
            local info = (S.scenario or {}).displayInfo
            if not info then return end
            local color = info.themeColor
            return { startSoundKitID = info.startSoundKitID,
                themeColor = color and _G.CreateColor(color.r, color.g, color.b, 1) }
        end)
        def("C_ScenarioInfo.IsTieredEntranceScenario", function()
            return (S.scenario or {}).tieredEntrance == true
        end)
        def("C_ScenarioInfo.GetTieredEntranceActiveSpells", function()
            return copy((tieredSpells(S.scenario)))
        end)
        def("C_ScenarioInfo.GetScenarioIconInfo", function(mapID)
            local icons = ((S.scenario or {}).iconsByMap or {})[mapID]
            if icons then return copy(icons) end
            if client == "era" then return {} end
        end)
        def("C_Scenario.IsInScenario", function()
            local c = C()
            return not not S.scenario or (c and c.instance or {}).type == "scenario"
        end)
        local function bonuses()
            local ids = {}
            for id, row in pairs((S.scenario or {}).steps or {}) do
                if row.isBonusStep then ids[#ids + 1] = id end
            end
            table.sort(ids)
            return ids
        end
        def("C_Scenario.GetBonusSteps", bonuses)
        def("C_Scenario.GetBonusStepRewardQuestID", function(id)
            local row = ((S.scenario or {}).steps or {})[id]
            if row and row.isBonusStep then return row.rewardQuestID end
        end)
        def("C_Scenario.GetSupersededObjectives", function() return copy((S.scenario or {}).supersededObjectives or {}) end)
        def("C_Scenario.GetProvingGroundsInfo", function()
            local p = (S.scenario or {}).provingGrounds
            if p then return p.difficultyID, p.wave, p.maxWave, p.duration end
        end)
        def("C_Scenario.ShouldShowCriteria", function() return (S.scenario or {}).showCriteria == true end)
        def("C_Scenario.TreatScenarioAsDungeon", function() return (S.scenario or {}).asDungeon == true end)
        def("C_Scenario.GetInfo", function()
            local i, s = scenarioInfo(), S.scenario
            if i then
                local hasBonus = s.hasBonusStep == true or (s.hasBonusStep == nil and #bonuses() > 0)
                return i.name, i.currentStage, i.numStages, i.flags, hasBonus, s.isBonusStepComplete == true,
                    i.isComplete, i.xp, i.money, i.type, i.area, i.uiTextureKit, i.scenarioID
            end
        end)
        local function step(id)
            local s = S.scenario
            if not s then return end
            local current = s.stepID or s.currentStage or 1
            id = id or current
            local t = s.steps and s.steps[id]
            if not t and id ~= current then return end
            t = t or {}
            return t, id, t.criteria or (id == current and s.criteria) or {}
        end
        def("C_ScenarioInfo.GetScenarioStepInfo", function(id)
            local t, key, criteria = step(id)
            if not t then return end
            local info = copy(t)
            info.stepID, info.numCriteria, info.criteria = key, t.numCriteria or #criteria, nil
            info.spells, info.stepFailed, info.isBonusStep = info.spells or {}, t.stepFailed == true, t.isBonusStep == true
            info.isForCurrentStepOnly, info.shouldShowBonusObjective = t.isForCurrentStepOnly == true, t.shouldShowBonusObjective == true
            return info
        end)
        -- BonusObjectiveTracker passes a step ID, independent of the stage number.
        def("C_Scenario.GetStepInfo", function(id)
            local s = S.scenario
            if not s then return end
            if not id and not s.steps then
                -- Preserve the original summary tuple for legacy flat fixtures.
                local i = scenarioInfo()
                return i.name, i.currentStage, i.numStages, i.flags, s.hasBonusStep == true, s.isBonusStepComplete == true, i.isComplete, i.xp, i.money
            end
            local row = d["C_ScenarioInfo.GetScenarioStepInfo"](id)
            if row then
                return row.title, row.description, row.numCriteria, row.stepFailed, row.isBonusStep, row.isForCurrentStepOnly,
                    row.shouldShowBonusObjective, #row.spells, row.spells, row.weightedProgress, row.rewardQuestID or 0, row.widgetSetID
            end
        end)
        local function criterion(id, index)
            local _, _, list = step(id)
            local row = list and list[tonumber(index)]
            if row then return copy(row) end
        end
        def("C_ScenarioInfo.GetCriteriaInfoByStep", criterion)
        def("C_ScenarioInfo.GetCriteriaInfo", function(i) return criterion(nil, i) or nil end)
        def("C_ScenarioInfo.GetUnitCriteriaProgressValues", function(unit)
            local s = S.scenario
            local p = s and s.unitProgress and s.unitProgress[unit]
            if p then return p.actualValue, p.percentValue, p.percentValueString end
        end)
    end

    -- Opt-in trace of calls only. There is no telemetry transport or delivery result.
    capi.areas.telemetryRequests = function(value)
        assert(value == false or (type(value) == "table" and next(value) == nil),
            "telemetryRequests needs an empty table or false")
        S.telemetryRequests = value ~= false and {} or nil
    end
    local function traceTelemetry(path, hasAchievementID)
        def(path, function(id)
            local requests = S.telemetryRequests
            if not requests then return end
            if hasAchievementID then
                if (_G.issecretvalue and _G.issecretvalue(id)) or type(id) ~= "number" then return end
                requests[#requests + 1] = { api = path, achievementID = id }
            else
                requests[#requests + 1] = { api = path }
            end
        end)
    end
    traceTelemetry("C_AchievementTelemetry.LinkAchievementInClub", true)
    traceTelemetry("C_AchievementTelemetry.LinkAchievementInWhisper", true)
    traceTelemetry("C_AchievementTelemetry.ShowAchievements")
    def("C_BehavioralMessaging.SendNotificationReceipt", function(dbId, openTimeSeconds, readTimeSeconds)
        local requests = S.telemetryRequests
        if not requests or type(dbId) == "nil" then return end
        local isSecret = _G.issecretvalue
        if isSecret and (isSecret(dbId) or isSecret(openTimeSeconds) or isSecret(readTimeSeconds)) then return end
        if type(openTimeSeconds) ~= "number" or type(readTimeSeconds) ~= "number" then return end
        -- The notification ID is opaque and unnecessary for checking the receipt timing.
        requests[#requests + 1] = {
            api = "C_BehavioralMessaging.SendNotificationReceipt",
            openTimeSeconds = openTimeSeconds,
            readTimeSeconds = readTimeSeconds,
        }
    end)
    if client == "forever" then
        traceTelemetry("C_SplashScreen.SendSplashScreenActionLaunchedTelem")
        traceTelemetry("C_SplashScreen.SendSplashScreenCloseTelem")
        traceTelemetry("C_ExpansionTrial.OnTrialLevelUpDialogClicked")
        traceTelemetry("C_ExpansionTrial.OnTrialLevelUpDialogShown")
        def("C_Tutorial.SendTutorialStartButtonTelem", function(skipTutorial)
            local requests = S.telemetryRequests
            if not requests or type(skipTutorial) ~= "boolean"
                or (_G.issecretvalue and _G.issecretvalue(skipTutorial)) then return end
            requests[#requests + 1] = { api = "C_Tutorial.SendTutorialStartButtonTelem", skipTutorial = skipTutorial }
        end)
    end

    def("GetAchievementNumRewards", function(id)
        local achievements = (C() or {}).achievements or {}
        local row = type(id) == "number" and achievements[id]
        if type(row) ~= "table" then return 0 end
        local count = row.numRewards
        if type(count) == "number" and count >= 0 and count % 1 == 0 then return count end
        return type(row.rewardItemID) == "number" and row.rewardItemID > 0 and 1 or 0
    end)

    -- Blizzard_UIWidgetManager.lua: a snapshot refresh enumerates the set, while a single
    -- Stock ScriptedAnimationEffects replaces numeric enums with callbacks in place.
    do
        area("scriptedAnimations", client == "forever" and "SCRIPTED_ANIMATIONS_UPDATE", {})
        local set = capi.areas.scriptedAnimations
        local function integer(n, low, high)
            return type(n) == "number" and n % 1 == 0 and n >= low and n <= high
        end
        capi.areas.scriptedAnimations = function(rows)
            if rows == false then return set(rows) end
            assert(type(rows) == "table", "scriptedAnimations needs a list")
            local ids, count = {}, 0
            for i, row in pairs(rows) do
                count = count + 1
                assert(integer(i, 1, #rows) and type(row) == "table" and integer(row.id, 1, math.huge)
                    and not ids[row.id], "scriptedAnimations needs a list of distinct positive IDs")
                assert(integer(row.trajectory, 0, 6), "scriptedAnimations needs a trajectory")
                for _, key in ipairs({"startBehavior", "finishBehavior"}) do
                    assert(row[key] == nil or integer(row[key], 0, 5), "invalid scripted animation behavior")
                end
                ids[row.id] = true
            end
            assert(count == #rows, "scriptedAnimations needs consecutive indices")
            return set(rows)
        end
        def("C_ScriptedAnimations.GetAllScriptedAnimationEffects", function() return copy(S.scriptedAnimations) end)
    end

    -- UIGenericWidgetDisplayDocumentation declares the show event only. The
    -- Blizzard buttons hide locally on Close and keep the display up on Acknowledge.
    do
        local function close()
            S.genericWidgetDisplay, S.genericWidgetDisplayAcknowledged = nil, nil
        end
        capi.areas.genericWidgetDisplay = function(info)
            if info == false then close(); return {} end
            assert(type(info) == "table", "genericWidgetDisplay needs display info or false")
            for _, key in ipairs({ "frameWidth", "frameHeight" }) do
                local value = info[key]
                assert(type(value) == "number" and math.abs(value) < math.huge, "genericWidgetDisplay needs a finite " .. key)
            end
            assert(info.uiWidgetSetID == nil or type(info.uiWidgetSetID) == "number",
                "genericWidgetDisplay uiWidgetSetID must be a number")
            for _, key in ipairs({ "title", "uiTextureKit", "extraButtonText", "closeButtonText" }) do
                assert(info[key] == nil or type(info[key]) == "string", "genericWidgetDisplay " .. key .. " must be a string")
            end
            S.genericWidgetDisplay, S.genericWidgetDisplayAcknowledged = copy(info), nil
            return { { "GENERIC_WIDGET_DISPLAY_SHOW", copy(info), n = 2 } }
        end
        def("C_GenericWidgetDisplay.Close", close)
        def("C_GenericWidgetDisplay.Acknowledge", function()
            if S.genericWidgetDisplay then S.genericWidgetDisplayAcknowledged = true end
        end)
    end

    -- UPDATE_UI_WIDGET carries only UIWidgetInfo and the consumer reads the typed payload.
    do
        S.uiWidgets = {}
        local processingUnit
        local tokens, guids = {}, {}
        local function metadata(w)
            return { widgetID = w.widgetID, widgetSetID = w.widgetSetID, widgetType = w.widgetType, unitToken = w.unitToken }
        end
        capi.areas.uiWidgets = function(v)
            local rows = v == false and {} or copy(v)
            if type(rows) ~= "table" then error("uiWidgets expects a widget or a list of widgets", 0) end
            local single = rows.widgetID ~= nil
            if not single then
                if (rows.sets ~= nil and type(rows.sets) ~= "table") or (rows.setIDs ~= nil and type(rows.setIDs) ~= "table") then
                    error("uiWidgets sets and setIDs must be tables", 0)
                end
                for id, layout in pairs(rows.sets or {}) do
                    if type(id) ~= "number" or type(layout) ~= "table" then error("uiWidgets sets needs layouts by numeric ID", 0) end
                end
                for _, id in pairs(rows.setIDs or {}) do
                    if type(id) ~= "number" then error("uiWidgets setIDs needs numeric IDs", 0) end
                end
            end
            local ids = {}
            for _, w in ipairs(single and { rows } or rows) do
                if type(w) ~= "table" or type(w.widgetID) ~= "number" or type(w.widgetSetID) ~= "number" or type(w.widgetType) ~= "number"
                    or ids[w.widgetID] or type(w.visualization) ~= "table" then
                    error("uiWidgets needs unique widgetID, widgetSetID, widgetType and a visualization table", 0)
                end
                if w.unitVisualizations ~= nil then
                    if type(w.unitVisualizations) ~= "table" then error("uiWidgets unitVisualizations expects a table", 0) end
                    for unit, data in pairs(w.unitVisualizations) do
                        if type(unit) ~= "string" or type(data) ~= "table" then error("uiWidgets needs visualization tables by unit", 0) end
                    end
                end
                ids[w.widgetID] = true
            end
            if not single then
                S.uiWidgets = rows
                return { { "UPDATE_ALL_UI_WIDGETS", n = 1 } }
            end
            local index = #S.uiWidgets + 1
            for i, w in ipairs(S.uiWidgets) do if w.widgetID == rows.widgetID then index = i; break end end
            S.uiWidgets[index] = rows
            -- Only opt-in unit payloads use subscriptions. Plain patches are explicit events.
            if rows.unitVisualizations and rows.unitToken and not (rows.isGuid and guids or tokens)[rows.unitToken] then return {} end
            return { { "UPDATE_UI_WIDGET", metadata(rows), n = 2 } }
        end
        -- CTProbe 1.15.9.71313 and 1.60.1.71346. Anchor IDs exist even when the set has no active widgets.
        for anchor, id in pairs({ BelowMinimap = 2, ObjectiveTracker = 240, PowerBar = 283, TopCenter = 1 }) do
            def("C_UIWidgetManager.Get" .. anchor .. "WidgetSetID", function()
                return (S.uiWidgets.setIDs or {})[anchor] or id
            end)
        end
        def("C_UIWidgetManager.GetWidgetSetInfo", function(id)
            local layout = (S.uiWidgets.sets or {})[id]
            if layout then return copy(layout) end
            for _, w in ipairs(S.uiWidgets) do
                if w.widgetSetID == id then return { layoutDirection = 0, verticalPadding = 0 } end
            end
            return nil
        end)
        def("C_UIWidgetManager.RegisterUnitForWidgetUpdates", function(unit, isGuid)
            local registrations = isGuid and guids or tokens
            registrations[unit] = (registrations[unit] or 0) + 1
        end)
        def("C_UIWidgetManager.UnregisterUnitForWidgetUpdates", function(unit, isGuid)
            local registrations = isGuid and guids or tokens
            local count = registrations[unit] or 0
            registrations[unit] = count > 1 and count - 1 or nil
        end)
        local function selectUnit(unit) processingUnit = unit end
        def("C_UIWidgetManager.SetProcessingUnit", selectUnit)
        def("C_UIWidgetManager.SetProcessingUnitGuid", selectUnit)
        def("C_UIWidgetManager.GetAllWidgetsBySetID", function(setID)
            local out = {}
            for _, w in ipairs(S.uiWidgets) do if w.widgetSetID == setID then out[#out + 1] = metadata(w) end end
            return out
        end)
        -- UIWidgetManagerSharedDocumentation: UIWidgetVisualizationType on both clients.
        local function visualization(kind)
            return function(id)
                for _, w in ipairs(S.uiWidgets) do
                    if w.widgetID == id and w.widgetType == kind then
                        return copy(w.unitVisualizations and w.unitVisualizations[processingUnit] or w.visualization)
                    end
                end
                return nil
            end
        end
        local methods = st.surface.namespaces.C_UIWidgetManager or {}
        for name, kind in pairs(_G.Enum.UIWidgetVisualizationType or {}) do
            local getter = "Get" .. name .. "WidgetVisualizationInfo"
            if not methods[getter] then getter = "Get" .. name .. "VisualizationInfo" end
            if methods[getter] then def("C_UIWidgetManager." .. getter, visualization(kind)) end
        end
    end
    def("C_BattleNet.SendWhisper", function(id, text)
        for _, a in ipairs(((C() or {}).social or {}).bnet or {}) do -- the Battle.net friends of the character's social area
            if a.bnetAccountID == id then S.whispers[#S.whispers + 1] = { id = id, text = text }; return true end
        end
        return false
    end)

    -- Deprecated_BattleNet.lua forwards without returning the result.
    def("BNSendWhisper", function(id, text) d["C_BattleNet.SendWhisper"](id, text) end)

    -- ===== maps: the harvested tree and the areas a test names =====
    local maps = (env.data or {}).maps or {}
    -- WM_DebugDataProvider consumes snapshots of pins only on a GM client.
    do
        local function normalizedPosition(x, y)
            return type(x) == "number" and type(y) == "number" and x >= 0 and x <= 1 and y >= 0 and y <= 1
        end
        local function hasPosition(row)
            local p = type(row) == "table" and row.position
            return type(p) == "table" and normalizedPosition(p.x, p.y)
        end
        local function debugObject(row)
            return hasPosition(row) and nonnegativeInteger(row.index)
                and nonnegativeInteger(row.size) and row.size >= 1 and row.size <= 4
                and type(row.name) == "string"
        end
        local function portLocation(row)
            return hasPosition(row)
                and (type(row.atlasName) == "string" or nonnegativeInteger(row.textureIndex))
        end
        capi.areas.mapDebug = function(snapshot)
            if snapshot == false then snapshot = {} end
            assert(type(snapshot) == "table", "mapDebug needs a map ID table")
            for id, map in pairs(snapshot) do
                assert(nonnegativeInteger(id) and id > 0 and type(map) == "table", "mapDebug needs a map ID table")
                if map.objects ~= nil then
                    checkedList(map.objects, debugObject, "mapDebug.objects needs debug object pins")
                end
                if map.portLocations ~= nil then
                    checkedList(map.portLocations, portLocation, "mapDebug.portLocations needs POI pins")
                end
            end
            S.mapDebug = copy(snapshot)
        end
        local function isDebugGM()
            local player = (C() or {}).player
            return player and player.gmClient == true
        end
        local function pins(mapID, key)
            if not isDebugGM() or not nonnegativeInteger(mapID) then return end
            local map = S.mapDebug and S.mapDebug[mapID]
            local rows = map and copy(map[key])
            if not rows then return end
            for _, row in ipairs(rows) do
                row.position = _G.CreateVector2D(row.position.x, row.position.y)
            end
            return rows
        end
        def("C_Debug.GetMapDebugObjects", function(id) return pins(id, "objects") end)
        def("C_Debug.GetAllPortLocsForMap", function(id) return pins(id, "portLocations") end)
        -- Keep the fixture-local request. The map and player never move.
        def("C_Debug.TeleportToMapLocation", function(mapID, x, y)
            if isDebugGM() and S.mapDebug and S.mapDebug[mapID] and normalizedPosition(x, y) then
                S.mapDebugRequest = { kind = "location", mapID = mapID, x = x, y = y }
            end
        end)
        def("C_Debug.TeleportToMapDebugObject", function(index)
            if not isDebugGM() or not S.mapDebug or not nonnegativeInteger(index) then return end
            local mapID
            for id, map in pairs(S.mapDebug) do
                for _, object in ipairs(map.objects or {}) do
                    if object.index == index then
                        if mapID then return end
                        mapID = id
                    end
                end
            end
            if mapID then S.mapDebugRequest = { kind = "object", mapID = mapID, index = index } end
        end)
    end
    def("C_Map.GetAreaInfo", function(id) return S.areas[id] end)
    def("C_Map.GetMapGroupID", function(mapID) local m = maps[mapID]; return S.mapGroups[mapID] or (m and m.group) or nil end)
    def("C_Map.GetMapGroupMembersInfo", function(group)
        local out = {}
        for id, m in pairs(maps) do
            local g = S.mapGroups[id] or m.group
            if g == group then out[#out + 1] = { mapID = id, name = m.name, relativeHeightIndex = m.groupIndex or 0 } end
        end
        for id, g in pairs(S.mapGroups) do
            if g == group and not maps[id] then out[#out + 1] = { mapID = id, relativeHeightIndex = 0 } end
        end
        if #out == 0 then return nil end
        -- the order of the floors (relativeHeightIndex), then the map id (the order tests/fake_recorded.lua chose for the CTProbe v17 maps)
        table.sort(out, function(a, b) if a.relativeHeightIndex ~= b.relativeHeightIndex then return a.relativeHeightIndex < b.relativeHeightIndex end return a.mapID < b.mapID end)
        return out
    end)
    -- A waypoint goes on a world, continent or zone map of the tree (UIMapType 1, 2 and 3), not on an orphan map (6) or an id with no map. Measured by
    -- CTProbe on Forever 1.60.1.71309 (gap M3): 52 of 2,500 ids answer true, one world map, 4 continents and 47 zones; the 3 orphan maps and the unknown ids
    -- answer false. A micro map (5) is not in the harvest: it stays allowed (unmeasured, chosen, gap M3); Era has no row.
    local function canWaypoint(id) local m = maps[id]; return m ~= nil and (m.mapType == 1 or m.mapType == 2 or m.mapType == 3 or m.mapType == 5) end
    def("C_Map.CanSetUserWaypointOnMap", canWaypoint)
    def("C_Map.SetUserWaypoint", function(p)
        if type(p) ~= "table" or not canWaypoint(p.uiMapID) then return false end
        S.waypoint = copy(p); fire("USER_WAYPOINT_UPDATED"); return true
    end)
    def("C_Map.HasUserWaypoint", function() return S.waypoint ~= nil end)
    def("C_Map.ClearUserWaypoint", function()
        if not S.waypoint then return end
        S.waypoint = nil
        local c = C()
        if c and c.supertrack and c.supertrack.userWaypoint then global("C_SuperTrack.SetSuperTrackedUserWaypoint")(false) end
        fire("USER_WAYPOINT_UPDATED")
    end)
    def("C_Map.GetUserWaypoint", function() return copy(S.waypoint) end)

    -- ===== settings, reload, edit mode, party, guild, chat =====
    def("C_SettingsUtil.NotifySettingsLoaded", function() event("SETTINGS_LOADED") end)
    def("C_SettingsUtil.OpenSettingsPanel", function(category, element)
        S.settingsPanel = { category = category, element = element }
        event("SETTINGS_PANEL_OPEN", category, element)
    end)
    def("C_UI.Reload", function() S.reloadRequested = true end)
    if client == "forever" then def("UIReload", d["C_UI.Reload"]) end
    -- Replay opaque client strings. Never interpret an import or invent a game encoding.
    def("C_EditMode.ConvertStringToLayoutInfo", function(text)
        local layouts = S.editMode.layoutStrings
        if layouts and layouts[text] then return copy(layouts[text]) end
        if st.onChosen then st.onChosen("C_EditMode.ConvertStringToLayoutInfo") end
    end)
    def("C_EditMode.ConvertLayoutInfoToString", function(info)
        local found
        for text, layout in pairs(S.editMode.layoutStrings or {}) do
            -- Compare down to the setting values inside each system.
            if tCompare(layout, info, 5) then
                if found then found = nil; break end
                found = text
            end
        end
        if not found and st.onChosen then st.onChosen("C_EditMode.ConvertLayoutInfoToString") end
        return found or ""
    end)
    def("C_EditMode.IsValidLayoutName", function(name)
        -- Both layout dialogs cap names at 30 letters. Additional client filters are fixture supplied.
        return type(name) == "string" and name:find("%S") ~= nil and not name:find("%z")
            and #(name:gsub("[\128-\191]", "")) <= 30 and not (S.editMode.rejectedNames or {})[name]
    end)
    def("C_EditMode.OnEditModeExit", function() S.editMode.exits = (S.editMode.exits or 0) + 1 end)
    local before = global("C_EditMode.GetLayouts")
    def("C_EditMode.GetLayouts", function()
        local r = before and before() or { layouts = {}, activeLayout = 1 }
        if S.editMode.layouts then r.layouts = copy(S.editMode.layouts) end
        if S.editMode.active then r.activeLayout = S.editMode.active end
        return r
    end)
    def("C_EditMode.SetActiveLayout", function(i)
        S.editMode.active = i
        fire("EDIT_MODE_LAYOUTS_UPDATED", d["C_EditMode.GetLayouts"](), false)
    end)
    def("C_EditMode.SaveLayouts", function(info)
        if type(info) ~= "table" then return end
        S.editMode.layouts = copy(info.layouts or {})
        S.editMode.active = info.activeLayout or S.editMode.active
        fire("EDIT_MODE_LAYOUTS_UPDATED", d["C_EditMode.GetLayouts"](), false)
    end)
    -- EditModeManager saves the revised list before reporting deletion.
    def("C_EditMode.GetAccountSettings", function() return copy(S.editMode.accountSettings or {}) end)
    def("C_EditMode.SetAccountSetting", function(setting, value)
        local rows = S.editMode.accountSettings or {}
        S.editMode.accountSettings = rows
        for _, row in ipairs(rows) do
            if row.setting == setting then row.value = value; return end
        end
        rows[#rows + 1] = { setting = setting, value = value }
    end)
    def("C_EditMode.GetEditModeDefaultLayout", function() return S.editMode.defaultLayout or 1 end)
    def("C_EditMode.OnLayoutDeleted", function(index) S.editMode.deleted = index end)
    def("C_EditMode.OnLayoutAdded", function(index, activate, imported)
        S.editMode.added, S.editMode.imported = index, imported
        if activate then S.editMode.active = index end
    end)

    area("cooldownViewer", nil, {})
    do
        local setViewer = capi.areas.cooldownViewer
        local overrides
        capi.areas.cooldownViewer = function(rows)
            if rows == false then
                overrides = nil
                return setViewer(rows)
            end
            if type(rows) ~= "table" then error("cooldownViewer needs a table or false", 0) end
            local current = {}
            for _, row in pairs(rows) do
                if type(row) ~= "table" then error("cooldownViewer needs cooldown records", 0) end
                if row.overrideSpellID ~= nil then
                    local base, override = row.spellID, row.overrideSpellID
                    if type(base) ~= "number" or base <= 0 or base % 1 ~= 0 or type(override) ~= "number"
                        or override <= 0 or override % 1 ~= 0 or (current[base] and current[base] ~= override) then
                        error("cooldownViewer needs one positive override spell ID per base spell ID", 0)
                    end
                    current[base] = override
                end
            end
            local previous = overrides
            local events = setViewer(rows)
            overrides = current
            if not previous then return { { "COOLDOWN_VIEWER_DATA_LOADED", n = 1 } } end
            local changed = {}
            for base, override in pairs(current) do
                if previous[base] ~= override then changed[#changed + 1] = base end
            end
            for base in pairs(previous) do
                if current[base] == nil then changed[#changed + 1] = base end
            end
            table.sort(changed)
            for _, base in ipairs(changed) do
                events[#events + 1] = { "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED", base, current[base], n = 3 }
            end
            return events
        end
        -- A hotfix replaces the catalog before the settings data provider refreshes.
        capi.areas.cooldownViewerHotfix = function(rows)
            if type(rows) ~= "table" then error("cooldownViewerHotfix needs a cooldown catalog", 0) end
            if sameValue(S.cooldownViewer, rows) then return {} end
            local events = capi.areas.cooldownViewer(rows)
            events[#events + 1] = { "COOLDOWN_VIEWER_TABLE_HOTFIXED", n = 1 }
            return events
        end
    end
    if client == "forever" then
        -- GroupBuffFilter uses the static spell key, display rank and flags as distinct values.
        area("cooldownGroupBuffItems", nil, {})
        def("C_CooldownViewer.GetGroupBuffItems", function() return copy(S.cooldownGroupBuffItems) end)
    end
    def("C_CooldownViewer.GetLayoutData", function() return S.cooldownLayout or "" end)
    def("C_CooldownViewer.SetLayoutData", function(data) S.cooldownLayout = data end)
    def("C_CooldownViewer.GetCooldownViewerCategorySet", function(category, allowUnlearned)
        local ids = {}
        for id, row in pairs(S.cooldownViewer) do
            if row.category == category and (allowUnlearned or row.isKnown) then ids[#ids + 1] = id end
        end
        table.sort(ids)
        return ids
    end)
    def("C_CooldownViewer.GetCooldownViewerCooldownInfo", function(id)
        local row = copy(S.cooldownViewer[id])
        if row then row.cooldownID = id; return row end
    end)
    def("C_CooldownViewer.GetValidAlertTypes", function(id)
        local row = S.cooldownViewer[id]
        return copy(row and row.alertTypes or {})
    end)

    if client == "forever" then
        -- PerksActivitiesDocumentation; MonthlyActivities and its ObjectiveTracker read these same rows.
        local empty = { activePerksMonth = 0, displayMonthName = "", secondsRemaining = 0, activities = {}, thresholds = {} }
        area("perksActivities", "PERKS_ACTIVITIES_UPDATED", empty)
        local setActivities = capi.areas.perksActivities
        capi.areas.perksActivities = function(v)
            if v == false then return setActivities(v) end
            assert(type(v) == "table", "perksActivities needs a table or false")
            if v.tags ~= nil then
                checkedList(v.tags, function(tag) return type(tag) == "string" end, "perksActivities.tags needs a string list")
            end
            if v.pendingIDs ~= nil then
                checkedList(v.pendingIDs, function(id) return nonnegativeInteger(id) and id > 0 end,
                    "perksActivities.pendingIDs needs a list of positive IDs")
            end
            assert(v.themePrefix == nil or type(v.themePrefix) == "string", "perksActivities.themePrefix needs a string")
            return setActivities(v)
        end
        local function activity(id)
            for _, row in ipairs(S.perksActivities.activities or {}) do
                if row.ID == id then return row end
            end
        end
        local function track(id, tracked)
            local row = activity(id)
            if not row or (row.tracked == true) == tracked then return end
            row.tracked = tracked
            event("PERKS_ACTIVITIES_TRACKED_LIST_CHANGED", id, tracked)
        end
        def("C_PerksActivities.GetPerksActivitiesInfo", function()
            local info = copy(empty)
            for key in pairs(info) do
                if S.perksActivities[key] ~= nil then info[key] = copy(S.perksActivities[key]) end
            end
            return info
        end)
        def("C_PerksActivities.GetPerksActivityInfo", function(id) return copy((activity(id))) end)
        def("C_PerksActivities.GetAllPerksActivityTags", function()
            return { tagName = copy(S.perksActivities.tags or {}) }
        end)
        def("C_PerksActivities.GetPerksUIThemePrefix", function() return S.perksActivities.themePrefix or "" end)
        def("C_PerksActivities.GetPerksActivitiesPendingCompletion", function()
            return { pendingIDs = copy(S.perksActivities.pendingIDs or {}) }
        end)
        def("C_PerksActivities.ClearPerksActivitiesPendingCompletion", function()
            S.perksActivities.pendingIDs = nil
        end)
        def("C_PerksActivities.GetPerksActivityChatLink", function(id)
            local row = activity(id)
            return row and row.chatLink
        end)
        def("C_PerksActivities.GetTrackedPerksActivities", function()
            local ids = {}
            for _, row in ipairs(S.perksActivities.activities or {}) do
                if row.tracked then ids[#ids + 1] = row.ID end
            end
            return { trackedIDs = ids }
        end)
        def("C_PerksActivities.AddTrackedPerksActivity", function(id) track(id, true) end)
        def("C_PerksActivities.RemoveTrackedPerksActivity", function(id) track(id, false) end)
    end

    area("toasts", "DISPLAY_EVENT_TOASTS", {})
    area("levelUpToasts", nil, {})
    def("C_EventToastManager.GetLevelUpDisplayToastsFromLevel", function(level)
        if S.levelUpToasts[level] then return copy(S.levelUpToasts[level]) end
    end)
    def("C_EventToastManager.GetNextToastToDisplay", function()
        if S.toasts[1] then return copy(S.toasts[1]) end
    end)
    def("C_EventToastManager.RemoveCurrentToast", function() table.remove(S.toasts, 1) end)
    def("C_GuildInfo.GuildRoster", function() fire("GUILD_ROSTER_UPDATE", false) end)
    -- GuildInfoDocumentation supplies the completion payload. Communities reads
    -- the same count from the existing character guild challenge records.
    capi.areas.guildChallenge = function(v)
        local function integer(value, minimum)
            return type(value) == "number" and value >= minimum and value % 1 == 0
        end
        if type(v) ~= "table" or not integer(v.challengeType, 1) or not integer(v.currentCount, 1)
            or not integer(v.maxCount, 1) or v.currentCount > v.maxCount or not integer(v.goldAwarded, 0) then
            error("guildChallenge needs valid challengeType, currentCount, maxCount and goldAwarded", 0)
        end
        local guild = (C() or {}).guild
        for _, challenge in ipairs(guild and guild.challenges or {}) do
            if challenge.id == v.challengeType then
                if v.currentCount <= (challenge.current or 0) then return {} end
                challenge.current, challenge.max = v.currentCount, v.maxCount
                return { { "GUILD_CHALLENGE_COMPLETED", v.challengeType, v.currentCount, v.maxCount, v.goldAwarded, n = 5 },
                    { "GUILD_CHALLENGE_UPDATED", n = 1 } }
            end
        end
        return {}
    end
    if client == "era" then
        -- Timer.lua 8.2.0 requests a refresh by timer type, independently of the party countdown.
        def("QueryWorldCountdownTimer", function(kind)
            if nonnegativeInteger(kind) then S.worldCountdownRequest = kind end
        end)
    end
    -- A countdown needs a group (wiki: API C_PartyInfo.DoCountdown); the start event follows.
    def("C_PartyInfo.DoCountdown", function(seconds)
        local c = C()
        if not (c and c.group) or type(seconds) ~= "number" then return false end
        S.countdown, S.countdownEnd = seconds, now() + seconds
        fire("START_PLAYER_COUNTDOWN", _G.UnitGUID("player"), seconds, seconds, true, (_G.UnitName("player")))
        return true
    end)
    def("C_PartyInfo.InviteUnit", function(name) S.invites[#S.invites + 1] = name end)
    if client == "forever" then
        -- SocialToast and the static popup read the timer when the server announces a transfer.
        -- Crossing the deadline makes the timer zero. The fixture supplies the server outcome.
        def("GetEvictionTimeRemaining", function()
            return S.shardTransferDeadline and math.max(0, S.shardTransferDeadline - now()) or 0
        end)
        def("C_PlayerInteractionManager.ShardTransferConfirm", function()
            if S.shardTransferDeadline and not _G.UnitAffectingCombat("player") then
                S.shardTransferDeadline = nil
                fire("SHARD_TRANSFER")
            end
        end)
        capi.areas.shardTransfer = function(v)
            if v == false or (type(v) == "table" and v.transferred == true and v.deadline == nil) then
                if not S.shardTransferDeadline then return end
                S.shardTransferDeadline = nil
                return { { v == false and "SHARD_TRANSFER_CANCELLED" or "SHARD_TRANSFER", n = 1 } }
            end
            assert(type(v) == "table" and v.transferred == nil and type(v.deadline) == "number"
                and v.deadline >= 0 and v.deadline < math.huge,
                "shardTransfer needs a finite nonnegative deadline, false, or transferred = true")
            if v.deadline == S.shardTransferDeadline then return end
            S.shardTransferDeadline = v.deadline
            return { { "SHARD_TRANSFER_IMMINENT", n = 1 } }
        end
    end
    -- ChatInfoDocumentation, ItemRefHandlersShared and ClubDocumentation. A message
    -- line ID is distinct from a chat channel index or a community stream ID.
    area("chat", nil, {})
    do
        local setChat = capi.areas.chat
        capi.areas.chat = function(v)
            if v and v.connected ~= nil then
                assert(type(v.connected) == "boolean", "chat.connected needs a boolean")
            end
            if v and v.isInitialMessage ~= nil then
                assert(v.connected == false and type(v.isInitialMessage) == "boolean",
                    "chat.isInitialMessage needs a boolean on a disconnected server")
            end
            local before = S.chat.connected
            setChat(v)
            if before == true and S.chat.connected == false then
                return { { "CHAT_SERVER_DISCONNECTED", S.chat.isInitialMessage == true, n = 2 } }
            elseif before == false and S.chat.connected == true then
                return { { "CHAT_SERVER_RECONNECTED", n = 1 } }
            end
        end
    end
    capi.areas.incomingChat = st.character.incomingChat
    -- TargetScript and BNetOutage document restricted, argument-free calls.
    -- Record intent and combat context only. No target, network or permission outcome.
    capi.areas.restrictedRequests = function(v)
        assert(v == false or (type(v) == "table" and next(v) == nil),
            "restrictedRequests needs an empty table or false")
        S.restrictedRequests = v ~= false and {} or nil
    end
    local function restrictedRequest(name, untyped)
        def(name, function(...)
            local requests = S.restrictedRequests
            if requests and select("#", ...) == 0 then
                requests[#requests + 1] = { api = name, combat = st.combat == true }
            elseif untyped then
                if st.onEmpty then st.onEmpty(name) end
            elseif st.onDefault then
                st.onDefault(name)
            end
        end)
    end
    restrictedRequest("TargetToggle")
    restrictedRequest("OutageDetected")
    restrictedRequest("ClearOutage")
    -- Only Bindings_Camelot.xml supplies this hidden binding's call shape.
    if client == "forever" then restrictedRequest("C_Debug.ToggleWindDebugMenu", true) end
    -- ErrorUtil and ScriptErrors report to the client after handling the error.
    -- Keep the same bound as st.handled without retaining the text or locals.
    capi.areas.exceptionRequests = function(v)
        assert(v == false or (type(v) == "table" and next(v) == nil),
            "exceptionRequests needs an empty table or false")
        S.exceptionRequests = v ~= false and {} or nil
    end
    -- API:addframetext. Never attach frame text to reports. Capacity and overflow behavior are fixture choices.
    capi.areas.frameText = function(v)
        if v == false then S.frameText = nil; return end
        assert(type(v) == "table" and nonnegativeInteger(v.capacity) and v.capacity > 0 and v.capacity <= 65536,
            "frameText needs a capacity from 1 to 65536 bytes")
        S.frameText = { capacity = v.capacity, text = "" }
    end
    def("addframetext", function(text)
        local buffer = S.frameText
        if not buffer or type(text) ~= "string" or (_G.issecretvalue and _G.issecretvalue(text)) then return end
        if #buffer.text + #text > buffer.capacity then buffer.text = "" end
        if #text <= buffer.capacity then buffer.text = buffer.text .. text end
    end)
    def("ProcessExceptionClient", function(detail, message, framesToSkip)
        local requests = S.exceptionRequests
        if not requests or #requests >= 50 then return end
        local secret = _G.issecretvalue
        if secret and (secret(detail) or secret(message) or secret(framesToSkip)) then return end
        if type(detail) == "string" and type(message) == "string" and nonnegativeInteger(framesToSkip) then
            requests[#requests + 1] = { framesToSkip = framesToSkip }
        end
    end)
    -- Era documents both zero-argument notifications but exposes neither request.
    if client == "era" then
        for areaName, event in pairs({
            incomingAccountCurrency = "ACCOUNT_CHARACTER_CURRENCY_DATA_RECEIVED",
            incomingAuctionReplication = "REPLICATE_ITEM_LIST_UPDATE",
        }) do
            capi.areas[areaName] = function(value)
                assert(value == true, areaName .. " needs true")
                return { { event, n = 1 } }
            end
        end
    end
    -- ScriptWarnings and RestrictedActions report client diagnostics independently
    -- of the harness's own protected-call checks.
    capi.areas.incomingWarning = function(text)
        assert(type(text) == "string" and text ~= "", "incomingWarning needs warning text")
        return { { "LUA_WARNING", text, n = 2 } }
    end
    capi.areas.incomingForbidden = function(v)
        assert(type(v) == "table" and type(v.addon) == "string" and v.addon ~= ""
            and type(v.call) == "string" and v.call ~= "", "incomingForbidden needs addon and call strings")
        for k in pairs(v) do assert(k == "addon" or k == "call", "unknown incomingForbidden field") end
        return { { "ADDON_ACTION_FORBIDDEN", v.addon, v.call, n = 3 } }
    end
    capi.areas.incomingMacro = function(v)
        assert(type(v) == "table" and type(v.call) == "string" and v.call ~= "" and type(v.forbidden) == "boolean",
            "incomingMacro needs a call string and forbidden boolean")
        return { { v.forbidden and "MACRO_ACTION_FORBIDDEN" or "MACRO_ACTION_BLOCKED", v.call, n = 2 } }
    end
    capi.areas.incomingSaveFailure = function(addon)
        assert(type(addon) == "string" and addon ~= "", "incomingSaveFailure needs an addon name")
        return { { "SAVED_VARIABLES_TOO_LARGE", addon, n = 2 } }
    end
    capi.areas.incomingSystem = function(v)
        local function color(n) return type(n) == "number" and n >= 0 and n <= 1 end
        assert(type(v) == "table" and type(v.text) == "string" and v.text ~= "" and color(v.r) and color(v.g) and color(v.b),
            "incomingSystem needs text and r, g, b in the range 0 to 1")
        return { { "SYSMSG", v.text, v.r, v.g, v.b, n = 5 } }
    end
    -- Resolve the error type against this build's game strings before notifying UIErrorsFrame.
    capi.areas.incomingInfo = function(v)
        assert(type(v) == "table" and type(v.id) == "number" and v.id > 0 and v.id % 1 == 0,
            "incomingInfo needs a positive game message ID")
        local template = st.surface.game.strings[_G.GetGameMessageInfo(v.id)]
        assert(template and (v.args == nil or type(v.args) == "table"), "incomingInfo needs a known ID and optional arguments")
        local text = v.args and string.format(template, unpack(v.args)) or template
        return { { "UI_INFO_MESSAGE", v.id, text, n = 3 } }
    end
    do
        local distributions = { PARTY = true, RAID = true, GUILD = true, OFFICER = true, WHISPER = true, INSTANCE_CHAT = true }
        local fields = { prefix = true, text = true, distribution = true, sender = true, senderID = true, target = true, instanceID = true, logged = true }
        capi.areas.incomingAddon = function(v)
            assert(type(v) == "table", "incomingAddon needs a message table")
            for key in pairs(v) do
                assert(fields[key], "incomingAddon." .. tostring(key) .. " is not a message field")
            end
            assert(type(v.prefix) == "string" and #v.prefix > 0 and #v.prefix <= 16 and not v.prefix:find("%z"),
                "incomingAddon.prefix needs a nonempty prefix of up to 16 bytes")
            assert(type(v.text) == "string" and #v.text <= 255 and not v.text:find("%z"),
                "incomingAddon.text needs a string of up to 255 bytes without a NUL")
            assert(distributions[v.distribution], "incomingAddon.distribution needs a supported addon chat type")
            if v.senderID ~= nil then
                assert(type(v.senderID) == "number" and v.senderID > 0 and v.senderID % 1 == 0 and v.distribution == "WHISPER"
                    and v.sender == nil and v.target == nil and v.instanceID == nil and v.logged == nil,
                    "incomingAddon.senderID needs a positive Battle.net ID and a whisper without player fields")
                if not (st.prefixes and st.prefixes[v.prefix]) then return end
                return { { "BN_CHAT_MSG_ADDON", v.prefix, v.text, v.distribution, v.senderID, n = 5 } }
            end
            assert(type(v.sender) == "string" and v.sender ~= "" and not v.sender:find("%z"),
                "incomingAddon.sender needs a nonempty player name")
            assert(v.target == nil or (type(v.target) == "string" and not v.target:find("%z")),
                "incomingAddon.target needs a string")
            assert(v.instanceID == nil or (type(v.instanceID) == "number" and v.instanceID >= 0 and v.instanceID % 1 == 0),
                "incomingAddon.instanceID needs a nonnegative integer")
            assert(v.logged == nil or type(v.logged) == "boolean", "incomingAddon.logged needs a boolean")
            if not (st.prefixes and st.prefixes[v.prefix]) then return end
            -- ChatInfoDocumentation gives nine arguments on both clients. These
            -- distributions carry no zone channel ID, local channel ID or channel name.
            local target = v.target or (v.distribution == "WHISPER" and v.sender or "")
            local event = v.logged and "CHAT_MSG_ADDON_LOGGED" or "CHAT_MSG_ADDON"
            return { { event, v.prefix, v.text, v.distribution, v.sender, target, 0, 0, "", v.instanceID or 0, n = 10 } }
        end
    end
    -- ReportSystemDocumentation and SharedReportFrameMixin. The UI looks up
    -- global string keys. Category membership and order come from the fixture.
    do
        area("report", nil, {})
        capi.areas.incomingReportResult = function(v)
            local function valid(enum, id)
                for _, value in pairs(enum) do if id == value then return true end end
            end
            assert(type(v) == "table" and valid(_G.Enum.SendReportResult, v.result) and valid(_G.Enum.ReportType, v.reportType),
                "incomingReportResult needs a SendReportResult and ReportType")
            return { { "REPORT_PLAYER_RESULT", v.result, v.reportType, n = 3 } }
        end
        local function api(name, fn) def("C_ReportSystem." .. name, fn) end
        local function guidOf(loc)
            if type(loc) ~= "table" then return end
            local guid = loc.guid or (loc.unit and _G.UnitGUID(loc.unit)) or ((S.chat.lines or {})[loc.chatLineID] or {}).guid
            if guid and guid ~= "" and guid ~= _G.UnitGUID("player") and (S.chat.reportable or {})[guid] ~= false then return guid end
        end
        api("CanReportPlayer", function(loc) return guidOf(loc) ~= nil end)
        api("CanReportPlayerForLanguage", function(loc)
            local guid = guidOf(loc)
            return guid ~= nil and (S.report.language or {})[guid] ~= false
        end)
        local special = { BTag = "BTAG", BlockingProgress = "BLOCKING_PROG", IntentionallyFeeding = "FEEDING",
            ChildSexualExploitationAndAbuse = "CSEA", TerroristAndViolentExtremistContent = "TVEC" }
        local function label(enum, prefix, id)
            for name, value in pairs(enum) do
                if value == id then
                    local key = prefix .. (special[name] or name:gsub("(%l)(%u)", "%1_%2"):upper())
                    if rawget(_G, key) then return key end
                end
            end
            return ""
        end
        api("GetMajorCategoryString", function(id)
            return label(_G.Enum.ReportMajorCategory, "REPORTING_MAJOR_CATEGORY_", id)
        end)
        api("GetMinorCategoryString", function(id)
            return label(_G.Enum.ReportMinorCategory, "REPORTING_MINOR_CATEGORY_", id)
        end)
        api("GetMajorCategoriesForReportType", function(kind)
            return copy((S.report.categories or {})[kind] or {})
        end)
        api("GetMinorCategoriesForReportTypeAndMajorCategory", function(kind, major)
            return copy(((S.report.minors or {})[kind] or {})[major] or {})
        end)
        api("RequiresScreenshotForReportType", function(kind, major)
            return ((S.report.screenshots or {})[kind] or {})[major] == true
        end)
        api("TakeReportScreenshot", function()
            if S.report.texture ~= nil then S.report.pending, S.report.ready = true, false end
        end)
        local previous = st.beforeAdvance
        st.beforeAdvance = function(...)
            if S.report.pending then
                S.report.pending, S.report.ready = nil, true
                fire("REPORT_SCREENSHOT_READY")
            end
            return previous(...)
        end
        api("SetScreenshotPreviewTexture", function(texture)
            if S.report.ready then texture:SetTexture(S.report.texture) end
        end)
        api("SendReport", function() error("C_ReportSystem.SendReport is not allowed to be called by addons", 2) end)
        api("ReportServerLag", function() S.chat.lagReports = (S.chat.lagReports or 0) + 1 end)
        api("ReportStuckInCombat", function() S.report.stuckReports = (S.report.stuckReports or 0) + 1 end)
    end
    -- SocialRestrictionsDocumentation and SettingsDefinitions_Frame/Social.
    -- The account restriction and the player's own chat preference are distinct.
    do
        area("social", nil, {})
        if client == "forever" then
            local setRestrictions = capi.areas.social
            capi.areas.social = function(v)
                local before = S.social.regionalDisabled
                setRestrictions(v)
                local after = S.social.regionalDisabled
                if type(before) == "boolean" and type(after) == "boolean" and before ~= after then
                    return { { "CHAT_REGIONAL_STATUS_CHANGED", not after, n = 2 } }
                end
            end
        end
        local function api(name, fn) def("C_SocialRestrictions." .. name, fn) end
        for name, field in pairs({ IsChatDisabled = "disabled", IsMuted = "muted", IsSilenced = "silenced",
            IsSquelched = "squelched", IsAgeVerificationRestricted = "ageRestricted", IsFriendsDisabled = "friendsDisabled" }) do
            api(name, function() return S.social[field] == true end)
        end
        api("IsAgeVerificationRestrictedMinor", function() return S.social.ageRestricted == true and S.social.minor == true end)
        api("AcknowledgeAgeVerificationRestriction", function() S.social.ageAcknowledged = true end)
        api("AcknowledgeRegionalChatDisabled", function() S.social.regionalAcknowledged = true end)
        local function locked() return S.social.muted or S.social.ageRestricted or S.social.regionalDisabled end
        local function open() return not locked() and not S.social.disabled end
        api("CanReceiveChat", function() return open() and S.social.canReceive ~= false end)
        api("CanSendChat", function()
            return open() and not S.social.silenced and not S.social.squelched and S.social.canSend ~= false
        end)
        api("SetChatDisabled", function(disabled)
            local old = S.social.disabled == true
            if disabled == old then return end
            if locked() or S.social.changeFailed then fire("CHAT_DISABLED_CHANGE_FAILED", old); return end
            S.social.disabled = disabled == true
            fire("CHAT_DISABLED_CHANGED", S.social.disabled)
        end)
    end

    do
        local function line(id) return (S.chat.lines or {})[id] end
        def("EnumerateServerChannels", function() return unpack(S.chat.serverChannels or {}) end)
        def("C_ChatInfo.IsValidChatLine", function(id) return line(id) ~= nil end)
        def("C_ChatInfo.GetChatLineSenderGUID", function(id) return (line(id) or {}).guid or "" end)
        def("C_ChatInfo.GetChatLineSenderName", function(id) return (line(id) or {}).name or "" end)
        def("C_ChatInfo.GetChatLineText", function(id)
            local row = line(id)
            if not row then return "" end
            if row.censored then return row.censoredText or "" end
            return row.text or ""
        end)
        def("C_ChatInfo.IsChatLineCensored", function(id) local row = line(id); return row ~= nil and row.censored == true end)
        def("C_ChatInfo.UncensorChatLine", function(id) local row = line(id); if row then row.censored = false end end)
        def("C_ChatInfo.IsTimerunningPlayer", function(guid) return (S.chat.timerunning or {})[guid] == true end)
        def("C_Club.GetInfoFromLastCommunityChatLine", function()
            local m = S.chat.lastCommunity
            if m then return copy(m.messageInfo), m.clubId, m.streamId, m.clubType end
        end)
    end
    -- ClubDocumentation and Blizzard_Communities. Keep subscriptions in the character's
    -- existing social.clubs list. Member and stream identifiers are local to each club.
    do
        local function api(name, fn) def("C_Club." .. name, fn) end
        local function social()
            local c = C()
            c.social = c.social or {}
            return c.social
        end
        local function list(t, key)
            if not t then return {} end
            t[key] = t[key] or {}
            return t[key]
        end
        local function clubs() return list(social(), "clubs") end
        local function lookup(rows, key, id)
            for i, row in ipairs(rows or {}) do if row[key] == id then return row, i end end
        end
        local function has(rows, id)
            for _, v in ipairs(rows or {}) do if v == id then return true end end
            return false
        end
        local function nextId(rows, key)
            local n = 0
            for _, r in ipairs(rows) do n = math.max(n, tonumber(r[key]) or 0) end
            return n + 1
        end
        local function club(id) return lookup(clubs(), "clubId", id) end
        local function member(id, mid) return lookup(list(club(id), "members"), "memberId", mid) end
        local function me(id) return lookup(list(club(id), "members"), "isSelf", true) end
        local function stream(id, sid) return lookup(list(club(id), "streams"), "streamId", sid) end
        local function can(c, key) return c and c.privileges and c.privileges[key] == true end
        local function changed(id) fire("CLUB_UPDATED", id) end
        local function join(c)
            if not c or club(c.clubId) then return end
            table.insert(clubs(), copy(c))
            fire("CLUB_ADDED", c.clubId)
        end
        capi.joinClub = join
        local function leave(id)
            local c, i = club(id)
            if not c then return end
            table.remove(clubs(), i)
            fire("CLUB_REMOVED", id)
        end
        api("GetClubInfo", function(id) return copy(club(id)) end)
        api("GetGuildClubId", function() local c = lookup(clubs(), "clubType", 2); return c and c.clubId end)
        api("GetClubCapacity", function() return social().clubCapacity end)
        api("GetClubLimits", function(kind) return copy((social().clubLimits or {})[kind]) end)
        api("GetClubPrivileges", function(id) local c = club(id); return c and copy(c.privileges) end)
        api("IsRestricted", function() return social().clubRestriction or (social().clubsEnabled and 0 or 1) end)
        local function allowed(kind)
            return social().clubsEnabled == true and (social().clubRestriction or 0) == 0 and (social().allowedClubTypes or {})[kind] ~= false
        end
        api("ShouldAllowClubType", allowed)
        api("CreateClub", function(name, short, desc, kind, avatar, cross)
            if not allowed(kind) or not name:find("%S") then return end
            local rights = { kickableRoleIds = { 2, 3, 4 } }
            for _, key in ipairs({ "Destroy", "SetName", "SetDescription", "SetAvatar", "SetBroadcast", "SetPrivacyLevel", "SetAttribute",
                "SetOwnMemberNote", "SetOtherMemberNote", "CreateStream", "DestroyStream", "SetStreamName", "SetStreamSubject",
                "SetStreamAccess", "CreateMessage", "DestroyOwnMessage", "DestroyOtherMessage", "EditOwnMessage", "GetInvitation",
                "SendInvitation", "RevokeOwnInvitation", "RevokeOtherInvitation", "CreateTicket", "GetTicket", "DestroyTicket" }) do
                rights["can" .. key] = true
            end
            join({ clubId = nextId(clubs(), "clubId"), clubType = kind, name = name, shortName = short, description = desc,
                avatarId = avatar, crossFaction = cross, privileges = rights, memberCount = 1, joinTime = _G.GetServerTime(),
                members = { { memberId = 1, isSelf = true, name = _G.UnitName("player"), guid = _G.UnitGUID("player"), role = 1, presence = 1 } } })
        end)
        api("EditClub", function(id, name, short, desc, avatar, broadcast, cross)
            local c = club(id)
            local keys = { name = "Name", shortName = "Name", description = "Description", avatarId = "Avatar", broadcast = "Broadcast", crossFaction = "PrivacyLevel" }
            local dirty
            for k, v in pairs({ name = name, shortName = short, description = desc, avatarId = avatar, broadcast = broadcast, crossFaction = cross }) do
                if can(c, "canSet" .. keys[k]) then c[k], dirty = v, true end
            end
            if dirty then changed(id) end
        end)
        api("LeaveClub", leave)
        api("DestroyClub", function(id) if can(club(id), "canDestroy") then leave(id) end end)
        api("SetFavorite", function(id, value) local c = club(id); if c then c.favoriteTimeStamp = value and _G.GetServerTime() or nil; changed(id) end end)
        api("SetSocialQueueingEnabled", function(id, value) local c = club(id); if can(c, "canSetAttribute") then c.socialQueueingEnabled = value; changed(id) end end)
        api("SetCommunityID", function(id) social().communityID = id end)
        api("GetClubMembers", function(id, sid)
            local out, s = {}, sid and stream(id, sid)
            if sid and not s then return out end
            for _, r in ipairs(list(club(id), "members")) do
                if not s or not s.memberIds or has(s.memberIds, r.memberId) then out[#out + 1] = r.memberId end
            end
            return out
        end)
        api("GetMemberInfo", function(id, mid) return copy(member(id, mid)) end)
        api("GetMemberInfoForSelf", function(id) return copy(me(id)) end)
        api("AreMembersReady", function(id) local c = club(id); return c ~= nil and c.membersReady ~= false end)
        api("IsAccountMuted", function(id) local c = club(id); return c ~= nil and c.muted == true end)
        api("DoesCommunityHaveMembersOfTheOppositeFaction", function(id)
            local self = me(id)
            for _, r in ipairs(list(club(id), "members")) do if self and self.faction and r.faction and self.faction ~= r.faction then return true end end
            return false
        end)
        api("CompareBattleNetDisplayName", function(id, a, b)
            local x, y = member(id, a), member(id, b)
            local lhs, rhs = (x and x.name or ""):lower(), (y and y.name or ""):lower()
            return lhs == rhs and 0 or lhs < rhs and -1 or 1
        end)
        api("SetClubMemberNote", function(id, mid, note)
            local m = member(id, mid)
            if m and can(club(id), m.isSelf and "canSetOwnMemberNote" or "canSetOtherMemberNote") then
                m.memberNote = note; fire("CLUB_MEMBER_UPDATED", id, mid)
            end
        end)
        api("GetAssignableRoles", function(id, mid) local m = member(id, mid); return copy(m and m.assignableRoles or {}) end)
        api("AssignMemberRole", function(id, mid, role)
            local m = member(id, mid)
            if not m or not has(m.assignableRoles, role) then return end
            m.role = role
            fire("CLUB_MEMBER_ROLE_UPDATED", id, mid, role)
            if m.isSelf then fire("CLUB_SELF_MEMBER_ROLE_UPDATED", id, role) end
        end)
        api("KickMember", function(id, mid)
            local c, m, i = club(id), member(id, mid)
            if not m or m.isSelf or not has(c.privileges and c.privileges.kickableRoleIds, m.role) then return end
            table.remove(c.members, i)
            c.memberCount = math.max(0, (c.memberCount or (#c.members + 1)) - 1)
            fire("CLUB_MEMBER_REMOVED", id, mid)
        end)
        api("FocusMembers", function(id) local c = club(id); if c then c.membersFocused = true; fire("CLUB_MEMBERS_UPDATED", id) end end)
        api("UnfocusMembers", function(id) local c = club(id); if c then c.membersFocused = nil end end)
        api("SetClubPresenceSubscription", function(id) if club(id) then social().presenceClubId = id end end)
        api("ClearClubPresenceSubscription", function() social().presenceClubId = nil end)
        api("GetStreams", function(id) return copy(list(club(id), "streams")) end)
        api("GetStreamInfo", function(id, sid) return copy(stream(id, sid)) end)
        api("CreateStream", function(id, name, subject, leaders)
            local c = club(id)
            if not can(c, "canCreateStream") then return end
            local streams, limits = list(c, "streams"), (social().clubLimits or {})[c.clubType]
            if limits and limits.maximumNumberOfStreams and #streams >= limits.maximumNumberOfStreams then return end
            local sid = nextId(streams, "streamId")
            streams[#streams + 1] = { streamId = sid, name = name, subject = subject, leadersAndModeratorsOnly = leaders,
                streamType = 4, creationTime = _G.GetServerTime() }
            fire("CLUB_STREAM_ADDED", id, sid)
        end)
        api("EditStream", function(id, sid, name, subject, leaders)
            local c, s = club(id), stream(id, sid)
            if not s then return end
            local dirty
            if name and can(c, "canSetStreamName") then s.name, dirty = name, true end
            if subject and can(c, "canSetStreamSubject") then s.subject, dirty = subject, true end
            if leaders ~= nil and can(c, "canSetStreamAccess") then s.leadersAndModeratorsOnly, dirty = leaders, true end
            if dirty then fire("CLUB_STREAM_UPDATED", id, sid) end
        end)
        api("DestroyStream", function(id, sid)
            local s, i = stream(id, sid)
            if s and can(club(id), "canDestroyStream") then table.remove(club(id).streams, i); fire("CLUB_STREAM_REMOVED", id, sid) end
        end)
        api("GetClubStreamNotificationSettings", function(id) return copy(list(club(id), "notifications")) end)
        api("SetClubStreamNotificationSettings", function(id, settings) local c = club(id); if c then c.notifications = copy(settings) end end)
        local function advance(id, sid)
            local s = stream(id, sid)
            if s and s.viewMarker then s.viewMarker = nil; fire("STREAM_VIEW_MARKER_UPDATED", id, sid, nil) end
        end
        local function focus(id, sid)
            local s = stream(id, sid)
            if not s then return false end
            if not s.subscribed then s.subscribed = true; fire("CLUB_STREAM_SUBSCRIBED", id, sid) end
            s.focused = true
            if social().autoStream == s then advance(id, sid) end
            return true
        end
        api("FocusStream", focus)
        api("FocusCommunityStreams", function()
            for _, c in ipairs(clubs()) do for _, s in ipairs(c.streams or {}) do focus(c.clubId, s.streamId) end end
        end)
        api("UnfocusStream", function(id, sid) local s = stream(id, sid); if s then s.focused = nil end end)
        api("UnfocusAllStreams", function(unsub)
            for _, c in ipairs(clubs()) do
                for _, s in ipairs(c.streams or {}) do
                    s.focused = nil
                    if unsub and s.subscribed then s.subscribed = nil; fire("CLUB_STREAM_UNSUBSCRIBED", c.clubId, s.streamId) end
                end
            end
        end)
        api("IsSubscribedToStream", function(id, sid) local s = stream(id, sid); return s ~= nil and s.subscribed == true end)
        api("AdvanceStreamViewMarker", advance)
        api("SetAutoAdvanceStreamViewMarker", function(id, sid)
            local s = stream(id, sid)
            social().autoStream = s
            if s and s.focused then advance(id, sid) end
        end)
        api("ClearAutoAdvanceStreamViewMarker", function() social().autoStream = nil end)
        api("GetStreamViewMarker", function(id, sid) local s = stream(id, sid); return s and s.viewMarker end)
        api("DoesAnyCommunityHaveUnreadMessages", function()
            for _, c in ipairs(clubs()) do for _, s in ipairs(c.streams or {}) do if s.viewMarker then return true end end end
            return false
        end)
        api("AddClubStreamChatChannel", function(id, sid)
            local s = stream(id, sid)
            if not s then return end
            local channels = list(C(), "channels")
            for _, ch in ipairs(channels) do if ch.clubId == id and ch.streamId == sid then return end end
            channels[#channels + 1] = { name = s.name, clubId = id, streamId = sid, channelType = _G.Enum.PermanentChatChannelType.Communities }
            fire("CHANNEL_UI_UPDATE")
        end)
        -- CommunitiesChatMixin: message bounds include both endpoints, sorted oldest first.
        local function before(a, b) return a.epoch < b.epoch or a.epoch == b.epoch and a.position < b.position end
        local function message(id, sid, key)
            for _, m in ipairs(list(stream(id, sid), "messages")) do
                if key.epoch == m.messageId.epoch and key.position == m.messageId.position then return m end
            end
        end
        local function range(id, sid, first, last, count)
            local out = {}
            for _, m in ipairs(list(stream(id, sid), "messages")) do
                if not has(social().ignores, m.author and m.author.name) and (not first or not before(m.messageId, first))
                    and (not last or not before(last, m.messageId)) then out[#out + 1] = copy(m) end
            end
            if count and #out > count then return { unpack(out, #out - math.max(0, count) + 1) } end
            return out
        end
        api("GetMessageInfo", function(id, sid, key) return copy(message(id, sid, key)) end)
        api("GetMessagesBefore", function(id, sid, last, n) return range(id, sid, nil, last, n) end)
        api("GetMessagesInRange", function(id, sid, first, last) return range(id, sid, first, last) end)
        local function bounds(messages)
            if #messages > 0 then return { oldestMessageId = copy(messages[1].messageId), newestMessageId = copy(messages[#messages].messageId) } end
        end
        api("GetMessageRanges", function(id, sid) return { bounds(list(stream(id, sid), "messages")) } end)
        api("IsBeginningOfStream", function(id, sid, key)
            local s = stream(id, sid)
            local m = range(id, sid)[1]
            return m ~= nil and not (s.history and #s.history > 0) and message(id, sid, key) ~= nil
                and m.messageId.position == key.position and m.messageId.epoch == key.epoch
        end)
        api("RequestMoreMessagesBefore", function(id, sid, key, n)
            local s = stream(id, sid)
            if not s then return false end
            local history, page = list(s, "history"), {}
            if #history == 0 or n and #range(id, sid, nil, key) >= n then return true end
            for i = 1, math.min(n or #history, #history) do
                local m = table.remove(history)
                table.insert(page, 1, m)
                table.insert(list(s, "messages"), 1, m)
            end
            fire("CLUB_MESSAGE_HISTORY_RECEIVED", id, sid, bounds(page), bounds(s.messages))
            return false
        end)
        api("CanResolvePlayerLocationFromClubMessageData", function(id, sid, epoch, pos)
            local m = message(id, sid, { epoch = epoch, position = pos })
            return m ~= nil and m.author ~= nil and m.author.guid ~= nil
        end)
        api("SendMessage", function(id, sid, text)
            local c, s, author = club(id), stream(id, sid), me(id)
            if not s or not author or not can(c, "canCreateMessage") or c.muted or text == "" or
                (s.leadersAndModeratorsOnly and (author.role or 4) > 3) then return end
            local messages = list(s, "messages")
            local last = messages[#messages]
            local key = { epoch = math.max(_G.GetServerTime(), last and last.messageId.epoch or 0), position = last and last.messageId.position + 1 or 1 }
            local m = { messageId = key, content = text, author = copy(author), destroyed = false, edited = false }
            messages[#messages + 1] = m
            S.chat.lastCommunity = { messageInfo = m, clubId = id, streamId = sid, clubType = c.clubType }
            if s.focused and social().autoStream == s then advance(id, sid) end
            fire("CLUB_MESSAGE_ADDED", id, sid, copy(key))
        end)
        local function edit(id, sid, key, text)
            local m = message(id, sid, key)
            if not m or m.destroyed then return end
            local own = m.author and m.author.isSelf
            if text then
                if not own or not can(club(id), "canEditOwnMessage") then return end
                m.content, m.edited = text, true
            else
                if not can(club(id), own and "canDestroyOwnMessage" or "canDestroyOtherMessage") then return end
                m.destroyed, m.destroyer, m.content = true, copy(me(id)), ""
            end
            fire("CLUB_MESSAGE_UPDATED", id, sid, copy(key))
        end
        api("EditMessage", edit)
        api("DestroyMessage", function(id, sid, key) edit(id, sid, key) end)
        local function invitation(id)
            for i, r in ipairs(social().clubInvites or {}) do if r.club.clubId == id then return r, i end end
        end
        local function decline(id)
            local r, i = invitation(id)
            if r then table.remove(social().clubInvites, i); fire("CLUB_INVITATION_REMOVED_FOR_SELF", r.invitationId) end
        end
        api("GetInvitationInfo", function(id) return copy(invitation(id)) end)
        api("GetInvitationsForSelf", function() return copy(social().clubInvites or {}) end)
        api("AcceptInvitation", function(id) local r = invitation(id); if r then decline(id); join(r.club) end end)
        api("DeclineInvitation", decline)
        api("GetInvitationsForClub", function(id) return copy(list(club(id), "invitations")) end)
        api("RequestInvitationsForClub", function(id) if can(club(id), "canGetInvitation") then fire("CLUB_INVITATIONS_RECEIVED_FOR_CLUB", id) end end)
        local function pending(c, mid)
            for i, r in ipairs(c.invitations or {}) do if r.invitee.memberId == mid then return r, i end end
        end
        local function send(id, mid, name)
            local c = club(id)
            if not can(c, "canSendInvitation") or pending(c, mid) or member(id, mid) then return end
            local rows = list(c, "invitations")
            rows[#rows + 1] = { invitationId = nextId(rows, "invitationId"), isMyInvitation = true, invitee = { memberId = mid, name = name } }
            fire("CLUB_INVITATIONS_RECEIVED_FOR_CLUB", id)
        end
        api("SendInvitation", function(id, mid) local m = lookup(list(club(id), "candidates"), "memberId", mid); send(id, mid, m and m.name) end)
        api("SendCharacterInvitation", function(id, name) send(id, name, name) end)
        api("RevokeInvitation", function(id, mid)
            local c = club(id)
            if not c then return end
            local r, i = pending(c, mid)
            if r and can(c, r.isMyInvitation and "canRevokeOwnInvitation" or "canRevokeOtherInvitation") then
                table.remove(c.invitations, i); fire("CLUB_INVITATIONS_RECEIVED_FOR_CLUB", id)
            end
        end)
        api("GetInvitationCandidates", function(filter, max, cursor, full, id)
            local c, out = club(id), {}
            if not c or c.clubType ~= 0 then return out end
            filter = (filter or ""):lower():sub(1, cursor)
            for _, m in ipairs(c.candidates or {}) do
                if m.name:lower():find(filter, 1, true) and (full ~= false or m.name:lower() ~= filter) and (not max or #out < max) then
                    local r = copy(m)
                    r.status = member(id, r.memberId) and 2 or pending(c, r.memberId) and 1 or r.status or 0
                    out[#out + 1] = r
                end
            end
            return out
        end)
        for _, kind in ipairs({ "Title", "BattleTag" }) do
            api("Send" .. kind .. "FriendRequest", function(id, mid)
                if member(id, mid) then table.insert(list(social(), "clubFriendRequests"), { kind = kind, clubId = id, memberId = mid }) end
            end)
        end
        api("GetTickets", function(id) return copy(list(club(id), "tickets")) end)
        api("RequestTickets", function(id) if can(club(id), "canGetTicket") then fire("CLUB_TICKETS_RECEIVED", id) end end)
        api("CreateTicket", function(id, max, duration, sid, cross)
            local c = club(id)
            if not can(c, "canCreateTicket") or sid and not stream(id, sid) then return end
            c.ticketSerial = (c.ticketSerial or 0) + 1
            local now = _G.GetServerTime()
            -- ClubDocumentation: duration is in seconds, ClubTicketInfo timestamps in microseconds.
            local t = { ticketId = "local-" .. id .. "-" .. c.ticketSerial, creationTime = now * 1e6, creator = copy(me(id)),
                allowedRedeemCount = max or 0, currentRedeemCount = 0, expirationTime = duration and duration > 0 and (now + duration) * 1e6 or 0,
                defaultStreamId = sid, isCrossFaction = cross }
            table.insert(list(c, "tickets"), t)
            fire("CLUB_TICKET_CREATED", id, copy(t))
        end)
        api("DestroyTicket", function(id, key)
            local c = club(id)
            if not can(c, "canDestroyTicket") then return end
            local t, i = lookup(c.tickets, "ticketId", key)
            if t then table.remove(c.tickets, i); fire("CLUB_TICKETS_RECEIVED", id) end
        end)
        local function request(key)
            local r = (social().clubTickets or {})[key]
            if not r then
                for _, c in ipairs(clubs()) do
                    local t = lookup(c.tickets, "ticketId", key)
                    if t then r = { club = c, ticket = t }; break end
                end
            end
            local t = r and r.ticket
            local err = r and (r.error or 0) or 10
            if t and t.expirationTime and t.expirationTime > 0 then
                local now = _G.GetServerTime()
                -- Older injected fixtures used Unix seconds. Keep small synthetic clocks in native units.
                local legacy = now >= 1e9 and t.expirationTime < 1e11
                if t.expirationTime <= (legacy and now or now * 1e6) then err = 10 end
            end
            if t and (t.allowedRedeemCount or 0) > 0 and (t.currentRedeemCount or 0) >= t.allowedRedeemCount then err = 39 end
            list(social(), "ticketResponses")[key] = { error = err, info = r and copy(r.club), showError = err ~= 0 }
            fire("CLUB_TICKET_RECEIVED", key)
            if err == 0 then return r end
        end
        api("RequestTicket", function(key) request(key) end)
        api("GetLastTicketResponse", function(key)
            local r = (social().ticketResponses or {})[key]
            if r then return r.error, copy(r.info), r.showError end
        end)
        api("RedeemTicket", function(key)
            local r = request(key)
            if not r or not r.club or club(r.club.clubId) then return end
            if r.ticket then r.ticket.currentRedeemCount = (r.ticket.currentRedeemCount or 0) + 1 end
            join(r.club)
        end)
        api("GetAvatarIdList", function(kind) return copy((social().clubAvatars or {})[kind]) end)
        api("SetAvatarTexture", function(texture, id, kind)
            local asset = ((social().clubAvatarTextures or {})[kind] or {})[id]
            if asset then texture:SetTexture(asset) end
        end)
        api("ValidateText", function(kind, text, field)
            local policy = ((social().clubTextRules or {})[kind] or {})[field] or {}
            if (field == 0 or field == 1 or field == 4) and not text:find("%S") then return 2 end
            if policy.min and #text < policy.min then return 3 end
            if policy.max and #text > policy.max then return 4 end
            return (policy.results or {})[text] or 0
        end)
        api("GetCommunityNameResultText", function(result) return (social().clubNameErrors or {})[result] end)
        api("Flush", function()
            for _, c in ipairs(clubs()) do
                -- Treat Flush on CommunitiesFrame hide as evicting unfocused cached pages.
                -- Keep the history available for the next RequestMoreMessagesBefore.
                for _, s in ipairs(c.streams or {}) do
                    if not s.focused and s.messages then
                        for _, m in ipairs(s.messages) do table.insert(list(s, "history"), m) end
                        s.messages = nil
                    end
                end
            end
        end)
    end
    -- CombatLogDocumentation, Deprecated_CombatLog, FloatingChatFrame and
    -- Blizzard_CombatLog. The display limit does not truncate stored history.
    do
        local function api(name, fn, legacy)
            def("C_CombatLog." .. name, fn)
            if legacy then def("CombatLog" .. legacy, fn) end
        end
        local function log() return S.combatLog end
        capi.areas.combatLog = function(v)
            local x = copy(v or {})
            x.entries, x.filters, x.visible = x.entries or {}, {}, {}
            x.cursor = nil
            for _, row in ipairs(x.entries) do row.received = now() - (row.age or 0) end
            S.combatLog = x
            return {}
        end
        capi.areas.combatLog(false)
        -- UnitDocumentation and CombatFeedback.lua. A hit carries combat context
        -- that a health snapshot or a stored combat log row does not supply.
        capi.areas.combatHit = function(hit)
            if hit == false then return end
            if type(hit) ~= "table" or type(hit.target) ~= "string"
                or type(hit.amount) ~= "number" or not (hit.amount >= 0 and hit.amount < math.huge)
                or type(hit.schoolMask) ~= "number" or not (hit.schoolMask >= 0 and hit.schoolMask < math.huge)
                or hit.schoolMask % 1 ~= 0
                or (hit.flagText ~= nil and type(hit.flagText) ~= "string")
                or (hit.partyKill ~= nil and type(hit.partyKill) ~= "boolean") then
                error("combatHit requires a target unit, nonnegative amount, and integer schoolMask")
            end
            local target = _G.UnitGUID(hit.target)
            if not target then error("combatHit target must resolve to a unit") end
            local attacker
            if hit.partyKill then
                attacker = type(hit.attacker) == "string" and _G.UnitGUID(hit.attacker)
                if not attacker then error("combatHit partyKill requires an attacker unit") end
            end
            local amount, secrets = hit.amount, _G.C_Secrets
            if client == "forever" then
                if secrets.ShouldUnitHealthMaxBeSecret(hit.target) then amount = _G.secretwrap(amount) end
                if attacker and secrets.ShouldUnitIdentityBeSecret(hit.target) then
                    attacker, target = _G.secretwrap(attacker, target)
                end
            end
            local events = { { "UNIT_COMBAT", hit.target, "WOUND", hit.flagText or "", amount, hit.schoolMask, n = 6 } }
            if attacker then events[2] = { "PARTY_KILL", attacker, target, n = 3 } end
            return events
        end
        local function history()
            local x = log()
            if (x.retention or 0) > 0 then
                local oldest = now() - x.retention
                local remove = 0
                for _, row in ipairs(x.entries) do
                    if row.received >= oldest then break end
                    remove = remove + 1
                end
                if remove > 0 then
                    local rows = {}
                    for i = remove + 1, #x.entries do rows[#rows + 1] = x.entries[i] end
                    x.entries = rows
                    if x.cursor then x.cursor = x.cursor > remove and x.cursor - remove or nil end
                end
            end
            return x.entries
        end
        local function object(mask, guid, flags)
            if mask == nil then return true end
            if type(mask) == "string" then return mask == guid end
            return _G.C_CombatLog.DoesObjectMatchFilter(flags, mask)
        end
        local function matches(row)
            local filters = log().filters
            if #filters == 0 then return true end
            for _, f in ipairs(filters) do
                if (not f.events or f.events[row[2]] == true) and object(f.source, row[4], row[6])
                    and object(f.dest, row[8], row[10]) then return true end
            end
            return false
        end
        st.recordCombatLog = function(payload, emit)
            local rows = history()
            local row = { n = payload.n, received = now() }
            for i = 1, payload.n do row[i] = payload[i] end
            rows[#rows + 1] = row
            if log().enabled and not log().restricted and matches(row) then (emit or event)("COMBAT_LOG_EVENT") end
        end
        api("IsCombatLogRestricted", function() return log().restricted == true end)
        api("AreFilteredEventsEnabled", function() return log().enabled == true end)
        api("SetFilteredEventsEnabled", function(on) log().enabled = on == true end)
        api("GetEntryRetentionTime", function() return log().retention or 0 end, "GetRetentionTime")
        api("SetEntryRetentionTime", function(seconds)
            log().retention = math.max(0, seconds)
            history()
        end, "SetRetentionTime")
        local function limit() return log().limit or _G.Constants.CombatLogMessageLimits.CombatLogDefaultMessageLimit end
        api("GetMessageLimit", limit)
        api("SetMessageLimit", function(n)
            n = math.max(0, math.min(math.floor(n), _G.Constants.CombatLogMessageLimits.CombatLogMaximumMessageLimit))
            if n ~= limit() then
                log().limit = n
                event("COMBAT_LOG_MESSAGE_LIMIT_CHANGED", n)
            end
        end)
        api("ClearEntries", function()
            local x = log()
            x.entries, x.visible, x.cursor = {}, {}, nil
            event("COMBAT_LOG_ENTRIES_CLEARED")
        end, "ClearEntries")
        api("ClearEventFilters", function() log().filters = {} end, "ResetFilter")
        api("AddEventFilter", function(names, source, dest)
            local f = { source = source, dest = dest }
            if names then
                f.events = {}
                for name in names:gmatch("[^,%s]+") do f.events[name] = true end
            end
            table.insert(log().filters, f)
        end, "AddFilter")
        api("GetEntryCount", function(ignore)
            if log().restricted then return 0 end
            local n = 0
            for _, row in ipairs(history()) do if ignore or matches(row) then n = n + 1 end end
            return n
        end, "GetNumEntries")
        local function seek(ignore, newest)
            local rows, x = history(), log()
            local start = newest and #rows or (x.cursor or 1) - 1
            x.cursor = nil
            if not x.restricted then
                for i = start, 1, -1 do
                    if ignore or matches(rows[i]) then x.cursor = i; return true end
                end
            end
            return false
        end
        api("SeekToNewestEntry", function(ignore) return seek(ignore, true) end)
        api("SeekToPreviousEntry", function(ignore) return seek(ignore, false) end)
        local function current()
            local rows = history()
            if not log().restricted then return rows[log().cursor] end
        end
        api("GetCurrentEntryInfo", function()
            local row = current()
            if row then return unpack(row, 1, row.n or #row) end
        end, "GetCurrentEntry")
        api("ShouldShowCurrentEntry", function()
            local row = current()
            return row ~= nil and matches(row)
        end, "ShowCurrentEntry")
        local function flags(set)
            if type(set) ~= "table" then return set end
            local mask = 0
            for key, on in pairs(set) do
                if on then
                    if type(key) == "string" then return key end
                    mask = bit.bor(mask, key)
                end
            end
            return mask
        end
        api("ApplyFilterSettings", function(config)
            local filters = {}
            for i, f in ipairs(config.filters or {}) do
                filters[i] = { events = copy(config.filters[1].eventList), source = flags(f.sourceFlags), dest = flags(f.destFlags) }
            end
            log().filters = filters
        end)
        api("RefilterEntries", function()
            local rows, x = history(), log()
            x.visible = {}
            if x.restricted then return end
            local max = limit()
            for i = #rows, 1, -1 do
                if #x.visible >= max then break end
                if matches(rows[i]) then table.insert(x.visible, rows[i]) end
            end
        end)
        def("CombatTextSetActiveUnit", function(unit) return _G.C_CombatText.SetActiveUnit(unit) end)
        def("IsCombatLog", function(frame) return frame == _G.ChatFrame2 and _G.C_AddOns.IsAddOnLoaded("Blizzard_CombatLog") end)
    end
    -- VoiceChatDocumentation. Member IDs are scoped to their channel. Each snapshot
    -- includes channel and member arrays in the order supplied by the test.
    -- CTProbe 71313 and 71346: AudioAssist can fetch voices before ChannelFrame logs in.
    -- Explicit fixtures still replace the entire state, including these idle permissions.
    area("voice", nil, { enabled = true, connected = true, transcriptionAllowed = true, speakForMeAllowed = true })
    do
        local function channel(field, value)
            for _, c in ipairs(S.voice.channels or {}) do if c[field] == value then return c end end
        end
        local function member(id, channelID)
            local c = channel("channelID", channelID)
            for _, m in ipairs(c and c.members or {}) do if m.memberID == id then return m end end
        end
        -- Compare joined channels by identity. A new channel supplies its initial roster.
        local function canSpeak() return S.voice.providerID ~= 1 and S.voice.speakForMeAllowed == true end
        local function speaking() return S.voice.providerID ~= 1 and S.voice.speakForMe == true end
        local setVoice = capi.areas.voice
        capi.areas.voice = function(v)
            local failure = v and v.error
            if failure ~= nil and failure ~= false then
                local codes = _G.Enum.VoiceChatStatusCode
                local valid
                for _, code in pairs(codes) do
                    if type(failure) == "table" and failure.statusCode == code and code ~= codes.Success then valid = true end
                end
                assert(valid and type(failure.platformCode) == "number" and math.abs(failure.platformCode) < math.huge,
                    "voice.error needs a platform code and failure status")
            end
            if client == "era" and v and v.commandStrings ~= nil then
                local strings = v.commandStrings
                assert(type(strings) == "table" and type(strings.leave) == "string" and strings.leave ~= ""
                    and type(strings.syntax) == "string" and strings.syntax ~= "",
                    "voice.commandStrings needs nonempty leave and syntax strings")
            end
            local out = {}
            local function refreshed(field, event)
                local rows = v and v[field] or {}
                if not sameValue(rows, S.voice[field] or {}) then
                    out[#out + 1] = { "VOICE_CHAT_" .. event, n = 1 }
                end
            end
            refreshed("inputDevices", "INPUT_DEVICES_UPDATED")
            refreshed("outputDevices", "OUTPUT_DEVICES_UPDATED")
            refreshed("voices", "TTS_VOICES_UPDATE")
            local function changed(event, ...)
                out[#out + 1] = { "VOICE_CHAT_CHANNEL_" .. event, n = 1 + select("#", ...), ... }
            end
            for _, c in ipairs(v and v.channels or {}) do
                local id = c.channelID
                local old = id and channel("channelID", id)
                if old then
                    if type(c.pushToTalkSetting) == "string" and c.pushToTalkSetting ~= old.pushToTalkSetting then
                        changed("PTT_CHANGED", id, c.pushToTalkSetting)
                    end
                    if type(c.name) == "string" and c.name ~= old.name then
                        changed("DISPLAY_NAME_CHANGED", id, c.name)
                    end
                    if type(c.isTransmitting) == "boolean" and c.isTransmitting ~= (old.isTransmitting == true) then
                        changed("TRANSMIT_CHANGED", id, c.isTransmitting)
                    end
                    if type(c.isMuted) == "boolean" and c.isMuted ~= (old.isMuted == true) then
                        changed("MUTE_STATE_CHANGED", id, c.isMuted)
                    end
                    if type(c.volume) == "number" and c.volume ~= old.volume then
                        changed("VOLUME_CHANGED", id, c.volume)
                    end
                    local previous, current = {}, {}
                    for _, m in ipairs(c.members or {}) do
                        if m.memberID then current[m.memberID] = m end
                    end
                    for _, m in ipairs(old.members or {}) do
                        if m.memberID then
                            previous[m.memberID] = m
                            if not current[m.memberID] then changed("MEMBER_REMOVED", m.memberID, id) end
                        end
                    end
                    for _, m in ipairs(c.members or {}) do
                        local before = previous[m.memberID]
                        if before then
                            if type(m.isActive) == "boolean" and m.isActive ~= (before.isActive == true) then
                                changed("MEMBER_ACTIVE_STATE_CHANGED", m.memberID, id, m.isActive)
                            end
                            if type(m.isSpeaking) == "boolean" and m.isSpeaking ~= (before.isSpeaking == true) then
                                changed("MEMBER_SPEAKING_STATE_CHANGED", m.memberID, id, m.isSpeaking)
                            end
                            if type(m.energy) == "number" and m.energy ~= (before.energy or 0) then
                                changed("MEMBER_ENERGY_CHANGED", m.memberID, id, m.energy)
                            end
                            if type(m.guid) == "string" and m.guid ~= before.guid then
                                changed("MEMBER_GUID_UPDATED", m.memberID, id)
                            end
                            if type(m.isMutedForAll) == "boolean" and m.isMutedForAll ~= (before.isMutedForAll == true) then
                                changed("MEMBER_MUTE_FOR_ALL_CHANGED", m.memberID, id, m.isMutedForAll)
                            end
                            if type(m.isMutedForMe) == "boolean" and m.isMutedForMe ~= (before.isMutedForMe == true) then
                                changed("MEMBER_MUTE_FOR_ME_CHANGED", m.memberID, id, m.isMutedForMe)
                            end
                            if type(m.isSilenced) == "boolean" and m.isSilenced ~= (before.isSilenced == true) then
                                changed("MEMBER_SILENCED_CHANGED", m.memberID, id, m.isSilenced)
                            end
                            if type(m.volume) == "number" and m.volume ~= before.volume then
                                changed("MEMBER_VOLUME_CHANGED", m.memberID, id, m.volume)
                            end
                        elseif m.memberID then
                            changed("MEMBER_ADDED", m.memberID, id)
                        end
                    end
                end
            end
            local previous, allowed, active = S.voice, canSpeak(), speaking()
            setVoice(v)
            if failure and not sameValue(failure, previous.error) then
                out[#out + 1] = { "VOICE_CHAT_ERROR", failure.platformCode, failure.statusCode, n = 3 }
            end
            local provider = S.voice.providerID
            if client == "forever" and (provider == 0 or provider == 1) and provider ~= previous.providerID then
                out[#out + 1] = { "VOICE_CHAT_VOICE_PROVIDER_CHANGED", provider, n = 2 }
            end
            local function flag(field, event)
                local current = S.voice[field] == true
                if current ~= (previous[field] == true) then out[#out + 1] = { event, current, n = 2 } end
            end
            flag("silenced", "VOICE_CHAT_SILENCED_CHANGED")
            flag("pttPressed", "VOICE_CHAT_PTT_BUTTON_PRESSED_STATE_CHANGED")
            if allowed ~= canSpeak() then out[#out + 1] = { "VOICE_CHAT_SPEAK_FOR_ME_FEATURE_STATUS_UPDATED", n = 1 } end
            if active ~= speaking() then out[#out + 1] = { "VOICE_CHAT_SPEAK_FOR_ME_ACTIVE_STATUS_UPDATED", n = 1 } end
            return out
        end
        def("C_VoiceChat.GetChannel", function(id) return copy(channel("channelID", id)) end)
        def("C_VoiceChat.GetChannelForChannelType", function(kind) return copy(channel("channelType", kind)) end)
        def("C_VoiceChat.GetActiveChannelID", function() local c = channel("isActive", true); return c and c.channelID end)
        def("C_VoiceChat.GetActiveChannelType", function() local c = channel("isActive", true); return c and c.channelType end)
        def("C_VoiceChat.GetMemberInfo", function(id, channelID) return copy(member(id, channelID)) end)
        def("C_VoiceChat.GetMemberName", function(id, channelID) local m = member(id, channelID); return m and m.name end)
        def("C_VoiceChat.GetMemberGUID", function(id, channelID) local m = member(id, channelID); return m and m.guid end)
        def("C_VoiceChat.SetPortraitTexture", function(texture, id, channelID)
            local m = member(id, channelID)
            if m and m.portrait then texture:SetTexture(m.portrait) end
        end)
        local function voice(name, fn) def("C_VoiceChat." .. name, fn) end
        local function notify(name, ...) fire("VOICE_CHAT_" .. name, ...) end
        local function flag(field) return function() return S.voice[field] == true end end
        for name, field in pairs({ IsEnabled = "enabled", IsLoggedIn = "loggedIn", IsDeafened = "deafened", IsSilenced = "silenced",
            IsParentalDisabled = "parentalDisabled", IsParentalMuted = "parentalMuted", GetPTTButtonPressedState = "pttPressed",
            ShouldDiscoverChannels = "shouldDiscover" }) do voice(name, flag(field)) end
        voice("MarkChannelsDiscovered", function() S.voice.shouldDiscover = false end)
        local function allowed() return S.voice.enabled == true and not S.voice.parentalDisabled and S.voice.canUse ~= false end
        voice("CanPlayerUseVoiceChat", allowed)
        voice("CanAccessSettings", function() return allowed() and S.voice.canAccessSettings ~= false end)
        voice("IsVoiceChatConnected", function()
            local v = S.voice
            if v.connected ~= nil then return v.connected end
            return v.loggedIn == true
        end)
        voice("GetCurrentVoiceChatConnectionStatusCode", function() return S.voice.status or 0 end)
        voice("GetProcesses", function() return copy(S.voice.processes) end)
        voice("GetJoinClubVoiceChannelError", function(id) return (S.voice.clubErrors or {})[id] end)

        -- PlayerLocationMixin uses voiceMemberID/voiceChannelID, or a GUID or unit token.
        local function localMember(c)
            for _, m in ipairs(c and c.members or {}) do
                if m.isLocalPlayer or m.guid == _G.UnitGUID("player") then return m end
            end
        end
        local function locate(loc)
            if type(loc) ~= "table" then return end
            if loc.voiceChannelID and loc.voiceMemberID then return member(loc.voiceMemberID, loc.voiceChannelID), loc.voiceChannelID end
            local guid = loc.guid or (loc.unit and _G.UnitGUID(loc.unit))
            if not guid then return end
            for _, c in ipairs(S.voice.channels or {}) do
                for _, m in ipairs(c.members or {}) do if m.guid == guid then return m, c.channelID end end
            end
        end
        voice("GetMemberID", function(id, guid)
            local c = channel("channelID", id)
            for _, m in ipairs(c and c.members or {}) do if guid and m.guid == guid then return m.memberID end end
        end)
        voice("GetLocalPlayerActiveChannelMemberInfo", function() return copy(localMember(channel("isActive", true))) end)
        voice("GetLocalPlayerMemberID", function(id) local m = localMember(channel("channelID", id)); return m and m.memberID end)
        voice("IsMemberLocalPlayer", function(id, cid)
            local m = localMember(channel("channelID", cid))
            return m ~= nil and m.memberID == id
        end)
        voice("IsMemberMutedForAll", function(id, cid) return (member(id, cid) or {}).isMutedForAll == true end)
        voice("IsMemberSilenced", function(id, cid) return (member(id, cid) or {}).isSilenced == true end)
        voice("IsPlayerUsingVoice", function(loc) return locate(loc) ~= nil end)
        voice("GetMemberVolume", function(loc) local m = locate(loc); return m and m.volume end)
        voice("IsMemberMuted", function(loc) local m = locate(loc); if m then return m.isMutedForMe == true end end)
        local function setMember(loc, key, value, event)
            local m, cid = locate(loc)
            if not m or m[key] == value then return end
            m[key] = value
            notify("CHANNEL_MEMBER_" .. event .. "_CHANGED", m.memberID, cid, value)
        end
        local function mute(loc, on) setMember(loc, "isMutedForMe", on, "MUTE_FOR_ME") end
        voice("SetMemberMuted", mute)
        voice("ToggleMemberMuted", function(loc) mute(loc, not d["C_VoiceChat.IsMemberMuted"](loc)) end)
        voice("SetMemberVolume", function(loc, value) setMember(loc, "volume", value, "VOLUME") end)

        -- Blizzard_SettingsDefinitions_Shared/Audio.lua uses 0..100 sliders and a 0..1 master scale.
        for name, field in pairs({ InputVolume = "inputVolume", OutputVolume = "outputVolume",
            MasterVolumeScale = "masterVolumeScale", VADSensitivity = "vadSensitivity" }) do
            voice("Get" .. name, function() return S.voice[field] or (name == "MasterVolumeScale" and 0 or nil) end)
            voice("Set" .. name, function(value)
                value = math.max(0, math.min(name == "MasterVolumeScale" and 1 or 100, value))
                if S.voice[field] == value then return end
                S.voice[field] = value
                if name == "VADSensitivity" then notify("VAD_SETTINGS_UPDATED") end
            end)
        end
        for name, field in pairs({ Input = "inputDevices", Output = "outputDevices" }) do
            voice("GetAvailable" .. name .. "Devices", function() return copy(S.voice[field] or {}) end)
            voice("Set" .. name .. "Device", function(id)
                local list = S.voice[field] or {}
                for _, row in ipairs(list) do
                    if row.deviceID == id and not row.isActive then
                        for _, device in ipairs(list) do device.isActive = row == device end
                        notify("ACTIVE_" .. name:upper() .. "_DEVICE_UPDATED")
                        return
                    end
                end
            end)
        end
        for name, field in pairs({ Muted = "muted", Deafened = "deafened" }) do
            local function change(on)
                if (S.voice[field] == true) == on then return end
                S.voice[field] = on
                notify(name:upper() .. "_CHANGED", on)
            end
            voice("Set" .. name, change)
            voice("Toggle" .. name, function() change(not S.voice[field]) end)
        end
        voice("GetCommunicationMode", function() return S.voice.communicationMode end)
        voice("SetCommunicationMode", function(mode)
            if (mode == 0 or mode == 1) and S.voice.communicationMode ~= mode then
                S.voice.communicationMode = mode
                notify("COMMUNICATION_MODE_CHANGED", mode)
            end
        end)
        voice("BeginLocalCapture", function(listen)
            if not allowed() or S.voice.capturing then return end
            S.voice.capturing, S.voice.listen = true, listen
            notify("AUDIO_CAPTURE_STARTED")
        end)
        voice("EndLocalCapture", function()
            if not S.voice.capturing then return end
            S.voice.capturing, S.voice.listen = nil, nil
            notify("AUDIO_CAPTURE_STOPPED")
        end)

        -- ChannelFrame: the Discord provider does not support transcription or Speak for Me.
        local function canTranscribe() return S.voice.providerID ~= 1 and S.voice.transcriptionAllowed == true end
        voice("IsTranscriptionAllowed", canTranscribe)
        voice("IsSpeakForMeAllowed", canSpeak)
        voice("IsTranscribing", function() return channel("isTranscribing", true) ~= nil end)
        local function transcribe(id, on)
            local c = channel("channelID", id)
            if not c or (on and not canTranscribe()) or (c.isTranscribing == true) == on then return end
            c.isTranscribing = on
            notify("CHANNEL_TRANSCRIBING_CHANGED", id, on)
        end
        voice("ActivateChannelTranscription", function(id) transcribe(id, true) end)
        voice("DeactivateChannelTranscription", function(id) transcribe(id, false) end)
        local function provider(id)
            local allowed, active = canSpeak(), speaking()
            S.voice.providerID = id
            if id == 1 then
                for _, c in ipairs(S.voice.channels or {}) do transcribe(c.channelID, false) end
            end
            notify("ACTIVE_VOICE_PROVIDER_CHANGED", id)
            if allowed ~= canSpeak() then notify("SPEAK_FOR_ME_FEATURE_STATUS_UPDATED") end
            if active ~= speaking() then notify("SPEAK_FOR_ME_ACTIVE_STATUS_UPDATED") end
        end
        voice("SetActiveVoiceProvider", function(id)
            if id ~= 0 and id ~= 1 then return false end
            if S.voice.providerID ~= id then
                S.voice.previousProvider = S.voice.providerID
                provider(id)
            end
            return true
        end)
        voice("RestoreActiveVoiceProvider", function()
            if not S.voice.previousProvider then return false end
            provider(S.voice.previousProvider)
            S.voice.previousProvider = nil
            return true
        end)

        local function deactivate(id)
            local c = channel("channelID", id)
            if not c or not c.isActive then return end
            c.isActive = false
            notify("CHANNEL_DEACTIVATED", id)
        end
        local function activate(id)
            local c = channel("channelID", id)
            if not c or c.isActive then return end
            for _, row in ipairs(S.voice.channels) do if row.isActive then deactivate(row.channelID) end end
            c.isActive = true
            notify("CHANNEL_ACTIVATED", id)
        end
        local function leave(id)
            for index, c in ipairs(S.voice.channels or {}) do
                if c.channelID == id then
                    transcribe(id, false)
                    deactivate(id)
                    table.remove(S.voice.channels, index)
                    notify("CHANNEL_REMOVED", id)
                    return
                end
            end
        end
        voice("ActivateChannel", activate)
        voice("DeactivateChannel", deactivate)
        voice("LeaveChannel", leave)
        voice("GetChannelForCommunityStream", function(club, stream)
            for _, c in ipairs(S.voice.channels or {}) do
                if c.clubId == club and c.streamId == stream then return copy(c) end
            end
        end)

        -- ChannelFrame queues commands until VOICE_CHAT_LOGIN. One outstanding join resolves on advance.
        local function pending(kind, club, stream)
            local p = S.voice.pendingJoin
            return p ~= nil and p.channelType == kind and p.clubId == club and p.streamId == stream
        end
        voice("IsChannelJoinPending", pending)
        local function join(row, auto)
            local v = S.voice
            if not v.loggedIn or v.pendingJoin then return end
            if channel("channelID", row.channelID) then
                if auto then activate(row.channelID) end
                return
            end
            v.pendingJoin, v.activateOnJoin = row, auto
            notify("PENDING_CHANNEL_JOIN_STATE", row.channelType, row.clubId, row.streamId, true)
        end
        voice("RequestJoinChannelByChannelType", function(kind, auto)
            local row = channel("channelType", kind)
            if row then return join(row, auto) end
            for _, c in ipairs(S.voice.availableChannels or {}) do if c.channelType == kind then return join(c, auto) end end
        end)
        voice("RequestJoinAndActivateCommunityStreamChannel", function(club, stream)
            if (S.voice.clubErrors or {})[club] then return end
            for _, list in ipairs({ S.voice.channels or {}, S.voice.availableChannels or {} }) do
                for _, c in ipairs(list) do if c.clubId == club and c.streamId == stream then return join(c, true) end end
            end
        end)
        voice("CreateChannel", function(name)
            local codes = _G.Enum.VoiceChatStatusCode
            if not S.voice.loggedIn then return codes.ClientNotLoggedIn end
            if name == "" then return codes.ChannelNameTooShort end
            if channel("name", name) then return codes.ChannelAlreadyExists end
            if S.voice.pendingJoin then return codes.OperationPending end
            local id = 1
            while channel("channelID", id) do id = id + 1 end
            join({ name = name, channelID = id, channelType = _G.Enum.ChatChannelType.Custom, members = {} }, false)
            return codes.OperationPending
        end)
        voice("Login", function()
            local v, codes = S.voice, _G.Enum.VoiceChatStatusCode
            if v.loggedIn then return codes.ClientAlreadyLoggedIn end
            if v.parentalDisabled then return codes.PlayerVoiceChatParentalDisabled end
            if not allowed() then return codes.Disabled end
            v.pendingLogin, v.status = true, codes.OperationPending
            return v.status
        end)
        voice("Logout", function()
            local v, codes = S.voice, _G.Enum.VoiceChatStatusCode
            if not v.loggedIn and not v.pendingLogin then return codes.ClientNotLoggedIn end
            for i = #(v.channels or {}), 1, -1 do leave(v.channels[i].channelID) end
            v.pendingLogin, v.pendingJoin, v.loggedIn, v.connected, v.status = nil, nil, false, false, nil
            notify("LOGOUT", codes.Success)
            return codes.Success
        end)
        local beforeVoice = st.beforeAdvance
        st.beforeAdvance = function(...)
            local v = S.voice
            if v.pendingLogin then
                v.pendingLogin, v.status = nil, v.loginStatus or 0
                v.loggedIn = v.status == 0
                v.connected = v.loggedIn
                if v.connected then notify("CONNECTION_SUCCESS") end
                notify("LOGIN", v.status)
            end
            local c = v.pendingJoin
            if c then
                v.pendingJoin = nil
                notify("PENDING_CHANNEL_JOIN_STATE", c.channelType, c.clubId, c.streamId, false)
                notify("CHANNEL_JOINED", c.joinStatus or 0, c.channelID, c.channelType, c.clubId, c.streamId)
                if (c.joinStatus or 0) == 0 then
                    v.channels = v.channels or {}
                    v.channels[#v.channels + 1] = copy(c)
                    if v.activateOnJoin then activate(c.channelID) end
                end
                v.activateOnJoin = nil
            end
            return beforeVoice(...)
        end
        def("C_TTSSettings.GetSpeechRate", function() return S.voice.rate end)
        def("C_TTSSettings.GetSpeechVolume", function() return S.voice.volume end)
        def("C_TTSSettings.GetSetting", function(key) return (S.voice.settings or {})[key] == true end)
        def("C_TTSSettings.GetChatTypeEnabled", function(kind) return (S.voice.chatTypes or {})[kind] == true end)
        def("C_TTSSettings.GetVoiceOptionID", function(kind) return (S.voice.voiceOptions or {})[kind] end)
        -- TextToSpeechFrame migrates both voice names and IDs. Keep these
        -- preferences independent of provider login and outstanding requests.
        do
            local function tts(name, fn) def("C_TTSSettings." .. name, fn) end
            local function set(field, key, value)
                local v = S.voice
                v[field] = v[field] or {}
                v[field][key] = value
            end
            tts("GetCharacterSettingsSaved", function() return S.voice.saved == true end)
            tts("MarkCharacterSettingsSaved", function() S.voice.saved = true end)
            tts("SetDefaultSettings", function()
                local v = S.voice
                v.rate, v.volume = 0, 100
                v.settings, v.chatTypes, v.channelKeys, v.voiceOptions, v.voiceNames = {}, {}, {}, {}, {}
            end)
            tts("SetSpeechRate", function(n) S.voice.rate = math.max(-10, math.min(10, n)) end)
            tts("SetSpeechVolume", function(n) S.voice.volume = math.max(0, math.min(100, n)) end)
            tts("SetSetting", function(k, v) set("settings", k, v) end)
            tts("SetChatTypeEnabled", function(k, v) set("chatTypes", k, v) end)
            tts("SetChannelKeyEnabled", function(k, v) set("channelKeys", k, v) end)
            tts("SetChannelEnabled", function(info, v) set("channelKeys", info.name, v) end)
            tts("GetChannelEnabled", function(info) return (S.voice.channelKeys or {})[info.name] == true end)
            tts("ShouldOverrideMessage", function(language, text)
                local value = (S.voice.overrides or {})[language]
                return value == true or (type(value) == "table" and value[text] == true)
            end)
            local function option(key, value, kind)
                local id, name
                if key == "name" then name = value else id = value end
                for _, row in ipairs(S.voice.voices or {}) do
                    if row[key] == value then id, name = row.voiceID, row.name; break end
                end
                set("voiceOptions", kind, id)
                set("voiceNames", kind, name)
            end
            tts("SetVoiceOption", function(k, id) option("voiceID", id, k) end)
            tts("SetVoiceOptionName", function(k, name) option("name", name, k) end)
            tts("GetVoiceOptionName", function(k)
                local name = (S.voice.voiceNames or {})[k]
                if name then return name end
                for _, row in ipairs(S.voice.voices or {}) do
                    if row.voiceID == (S.voice.voiceOptions or {})[k] then return row.name end
                end
            end)
        end

        def("C_VoiceChat.IsSpeakForMeActive", speaking)
        def("C_VoiceChat.IsMuted", function() return S.voice.muted == true end)
        def("C_VoiceChat.GetActiveVoiceProviderID", function() return S.voice.providerID end)
        def("C_VoiceChat.GetTtsVoices", function() return copy(S.voice.voices or {}) end)
        def("C_VoiceChat.GetPushToTalkBinding", function() return copy(S.voice.keys) end)
        def("C_VoiceChat.SetPushToTalkBinding", function(keys) S.voice.keys = copy(keys) end)
        -- Record the request only. A configured voice can supply a failure status
        -- instead of VoiceTtsStatusCode.InputTextEnqueued (6). No audio is played.
        def("C_VoiceChat.SpeakText", function(voiceID, text, rate, volume, overlap)
            local v = S.voice
            v.requests = v.requests or {}
            local id = #v.requests + 1
            v.requests[id] = { voiceID = voiceID, text = text, rate = rate, volume = volume, overlap = overlap == true }
            for _, voice in ipairs(v.voices or {}) do
                if voice.voiceID == voiceID then
                    if (voice.status or 6) == 6 then v.requests[id].queued = true end
                    notify("TTS_SPEAK_TEXT_UPDATE", voice.status or 6, id)
                    break
                end
            end
        end)
        -- AudioAssist slider ranges and CombatAudioAlertShared enums.
        if _G.Enum and _G.Enum.CombatAudioAlertCategoryMeta then
            local function audio()
                S.voice.combat = S.voice.combat or {}
                return S.voice.combat
            end
            local function api(name, fn) def("C_CombatAudioAlert." .. name, fn) end
            local function within(n, lo, hi) return type(n) == "number" and n >= lo and n <= hi end
            local function index(n, last) return within(n, 0, last) and n % 1 == 0 end
            local function field(name, last, max, default)
                local function get(key)
                    return (audio()[name] or {})[key] or (type(default) == "table" and default[key] or default)
                end
                api("Get" .. name, get)
                api("Set" .. name, function(key, n)
                    if not index(key, last) then return false end
                    if type(max) == "table" then
                        if not index(n, max[key]) then return false end
                    elseif not within(n, 0, max) then return false end
                    local x = audio()
                    x[name] = x[name] or {}
                    x[name][key] = n
                    return true
                end)
                return get
            end
            local last = _G.Enum.CombatAudioAlertCategoryMeta.MaxValue
            local volume = field("CategoryVolume", last, 100, 100)
            local selected = field("CategoryVoice", last, 4294967295, 0)
            field("SpecSetting", 8, { [0] = 5, 5, 4294967295, 100, 5, 5, 4294967295, 100, 3 },
                { [0] = 0, 1, 0, 100, 0, 1, 0, 100, 0 })
            field("Throttle", 10, 5, 0)
            api("IsEnabled", function() return audio().enabled == true end)
            api("GetSpeakerSpeed", function() return audio().speed or 0 end)
            api("SetSpeakerSpeed", function(n)
                if not within(n, -10, 10) then return false end
                audio().speed = n
                return true
            end)
            local formats = { [0] = { [0] = 1, 4 }, [1] = { [0] = 3, 0 } }
            local limits = { [0] = { [0] = 5, 4 }, [1] = { [0] = 8, 6 } }
            api("GetFormatSetting", function(unit, kind)
                return ((audio().formats or {})[unit] or {})[kind] or (formats[unit] or {})[kind]
            end)
            api("SetFormatSetting", function(unit, kind, n)
                if not index(unit, 1) or not index(kind, 1) or not index(n, limits[unit][kind]) then return false end
                local x = audio()
                x.formats = x.formats or {}
                x.formats[unit] = x.formats[unit] or {}
                x.formats[unit][kind] = n
                return true
            end)
            local function target(unit, add)
                local guid = _G.UnitGUID(unit)
                if not guid then return false end
                local x = audio()
                x.targets = x.targets or {}
                if (x.targets[guid] == true) == add then return false end
                x.targets[guid] = add or nil
                return true
            end
            api("AddToKnownTargetingList", function(unit) return target(unit, true) end)
            api("RemoveFromKnownTargetingList", function(unit) return target(unit, false) end)
            api("SpeakText", function(text, category, overlap)
                d["C_VoiceChat.SpeakText"](selected(category), text, audio().speed or 0, volume(category), overlap)
                return #S.voice.requests
            end)
        end

        voice("GetRemoteTtsVoices", function() return copy(S.voice.remoteVoices or {}) end)
        voice("SpeakRemoteTextSample", function(text)
            local v = S.voice
            if not canSpeak() or not (v.remoteVoices or {})[1] then return end
            v.requests = v.requests or {}
            local id = #v.requests + 1
            v.requests[id] = { text = text, voiceID = v.remoteVoices[1].voiceID, remote = true, queued = true }
            notify("TTS_SPEAK_TEXT_UPDATE", 6, id)
        end)
        -- Playback is separate from the enqueue result. Late device replies cannot
        -- complete a stopped request or a request the speech engine rejected.
        capi.areas.voicePlayback = function(v)
            assert(type(v) == "table" and nonnegativeInteger(v.utteranceID) and v.utteranceID > 0,
                "voicePlayback needs a positive utteranceID")
            local id, failure = v.utteranceID, v.failure
            assert((type(v.playing) == "boolean" and failure == nil) or
                (v.playing == nil and nonnegativeInteger(failure) and failure > 0 and failure <= 13 and failure ~= 6),
                "voicePlayback needs playing or a failure status")
            local request = (S.voice.requests or {})[id]
            if not request or not request.queued then return end
            if failure then
                request.playing, request.queued = false, false
                return { { "VOICE_CHAT_TTS_PLAYBACK_FAILED", id, failure, n = 3 } }
            elseif v.playing and not request.playing then
                request.playing = true
                return { { "VOICE_CHAT_TTS_PLAYBACK_STARTED", id, n = 2 } }
            elseif not v.playing and request.playing then
                request.playing, request.queued = false, false
                return { { "VOICE_CHAT_TTS_PLAYBACK_FINISHED", id, n = 2 } }
            end
        end
        voice("StopSpeakingText", function()
            for id, request in ipairs(S.voice.requests or {}) do
                if request.queued then
                    request.queued, request.playing = false, false
                    notify("TTS_PLAYBACK_FINISHED", id)
                end
            end
        end)
    end
    def("C_ChatInfo.InChatMessagingLockdown", function() return S.flags.chatLockdown == true end)
    -- Both clients consume override notifications. Only Forever exposes the setters.
    capi.areas.colorOverrides = function(v)
        local old, new, out = S.colorOverrides or {}, {}, {}
        if v == false then
            S.colorOverrides = nil
            if next(old) then return { { "COLOR_OVERRIDES_RESET", n = 1 } } end
            return
        end
        if type(v) ~= "table" then error("colorOverrides needs a map or false", 0) end
        local max = _G.Enum.ColorOverrideMeta.MaxValue
        for key, rgb in pairs(v) do
            if not nonnegativeInteger(key) or key > max or type(rgb) ~= "table" or #rgb ~= 3 then
                error("colorOverrides needs ColorOverride keys and RGB triples", 0)
            end
            checkedList(rgb, function(x) return type(x) == "number" and x >= 0 and x <= 1 end,
                "colorOverrides needs RGB channels from 0 to 1")
            new[key] = { rgb[1], rgb[2], rgb[3] }
        end
        for key = 0, max do
            if not sameValue(old[key], new[key]) then
                out[#out + 1] = { "COLOR_OVERRIDE_UPDATED", key, n = 2 }
            end
        end
        S.colorOverrides = new
        return out
    end

    -- ColorOverridesDocumentation.lua. ColorblindOverrides.lua refreshes
    -- ColorManager explicitly after editing a setting.
    if client == "forever" then
        local function defaultColor(quality)
            local rgb = st.surface.qualityColors[tostring(quality)]
            if rgb then return _G.CreateColor(rgb[1], rgb[2], rgb[3], 1) end
        end
        local function override(key)
            local rgb = S.colorOverrides and S.colorOverrides[key]
            if rgb then return _G.CreateColor(rgb[1], rgb[2], rgb[3], 1) end
        end
        def("C_ColorOverrides.GetDefaultColorForQuality", defaultColor)
        function st.itemQualityRGB(quality)
            local keys = rawget(_G, "ITEM_QUALITY_OVERRIDES")
            local key = type(keys) == "table" and rawget(keys, quality)
            return S.colorOverrides and S.colorOverrides[key] or (st.surface.qualityColors or {})[tostring(quality)]
        end
        def("C_ColorOverrides.GetColorForQuality", function(quality)
            local rgb = st.itemQualityRGB(quality)
            if rgb then return _G.CreateColor(rgb[1], rgb[2], rgb[3], 1) end
        end)
        def("C_ColorOverrides.GetColorOverrideInfo", function(key)
            local color = override(key)
            if not color then return nil end
            return { overrideType = key, overrideColor = color, overrideColorString = color:GenerateHexColor() }
        end)
        def("C_ColorOverrides.SetColorOverride", function(key, color)
            if type(key) ~= "number" or type(color) ~= "table" or type(color.r) ~= "number"
                or type(color.g) ~= "number" or type(color.b) ~= "number" then
                error("Usage: C_ColorOverrides.SetColorOverride(overrideType, color)", 2)
            end
            S.colorOverrides = S.colorOverrides or {}
            S.colorOverrides[key] = { color.r, color.g, color.b }
            fire("COLOR_OVERRIDE_UPDATED", key)
        end)
        def("C_ColorOverrides.RemoveColorOverride", function(key)
            if S.colorOverrides then S.colorOverrides[key] = nil end
            fire("COLOR_OVERRIDE_UPDATED", key)
        end)
        def("C_ColorOverrides.ClearColorOverrides", function()
            S.colorOverrides = nil
            fire("COLOR_OVERRIDES_RESET")
        end)
    end

    -- RestrictedActionsDocumentation. Simulate access with the same frame
    -- restrictions and combat state as the widget path.
    def("C_RestrictedActions.CheckAllowProtectedFunctions", function(frame)
        if type(frame) ~= "table" or not frame.IsForbidden or frame:IsForbidden() then return false end
        if frame.CanBeAccessedInContext and not frame:CanBeAccessedInContext() then return false end
        return not (frame.IsProtected and frame:IsProtected() and InCombatLockdown())
    end)
    do
        local function transitions(old, new, kind, normalize, event, out)
            local keys = {}
            for k in pairs(old) do if type(k) == kind then keys[#keys + 1] = k end end
            for k in pairs(new) do if type(k) == kind and old[k] == nil then keys[#keys + 1] = k end end
            table.sort(keys)
            for _, k in ipairs(keys) do
                local value = normalize(new[k])
                if normalize(old[k]) ~= value then
                    out[#out + 1] = { event, k, kind == "number" and value or nil, n = kind == "number" and 3 or 2 }
                end
            end
        end
        local function restriction(value)
            local states = _G.Enum.AddOnRestrictionState
            if value == true or value == states.Active then return states.Active end
            if value == states.Activating then return states.Activating end
            return states.Inactive
        end
        def("C_RestrictedActions.GetAddOnRestrictionState", function(t) return restriction(S.restrictions[t]) end)
        capi.areas.restrictions = function(v)
            local out, new = {}, copy(v or {})
            transitions(S.restrictions, new, "number", restriction, "ADDON_RESTRICTION_STATE_CHANGED", out)
            S.restrictions = new
            return out
        end
        capi.areas.summons = function(v)
            local out, new = {}, copy(v or {})
            transitions(S.summons, new, "string", function(x) return x == true end, "INCOMING_SUMMON_CHANGED", out)
            S.summons = new
            return out
        end
    end
    def("C_RestrictedActions.IsAddOnRestrictionActive", function(t)
        return d["C_RestrictedActions.GetAddOnRestrictionState"](t) == _G.Enum.AddOnRestrictionState.Active
    end)

    -- ===== flags and lists the test fills =====
    def("C_CooldownViewer.IsCooldownViewerAvailable", function() local on = S.flags.cooldownViewer == true; return on, on and "" or nil end)
    def("C_InstanceEncounter.IsEncounterInProgress", function() return S.flags.encounterInProgress == true end)
    def("C_InstanceEncounter.IsEncounterSuppressingRelease", function() return S.flags.encounterSuppressingRelease == true end)
    def("C_InstanceEncounter.IsEncounterLimitingResurrections", function() return S.flags.encounterLimitingResurrections == true end)
    def("C_InstanceEncounter.ShouldShowTimelineForEncounter", function() return S.flags.showTimelineForEncounter == true end)
    for _, name in ipairs({ "IsEncounterInProgress", "IsEncounterSuppressingRelease", "IsEncounterLimitingResurrections" }) do
        def(name, function() return _G.C_InstanceEncounter[name]() end)
    end
    -- PingManagerDocumentation and the idle captures. Realm support is distinct from enablePings.
    do
        area("ping", nil, {})
        local function available()
            if S.ping.available ~= nil then return S.ping.available end
            return client == "forever"
        end
        def("C_Ping.IsPingSystemEnabled", available)
        if client == "forever" then
            -- Blizzard_PingManager uses the four named wheel entries. Approximate order and kits
            -- with the subject enum and ping_chat atlas suffixes unless the test supplies them.
            local kits = { [0] = "attack", "warning", "assist", "onmyway", "threat", "nonthreat" }
            local defaults = {}
            for i = 0, 3 do defaults[i + 1] = { orderIndex = i, type = i, uiTextureKitID = kits[i] } end
            def("C_Ping.GetDefaultPingOptions", function() return copy(S.ping.options or defaults) end)
            def("C_Ping.GetTextureKitForType", function(kind)
                for _, option in ipairs(S.ping.options or {}) do
                    if option.type == kind then return option.uiTextureKitID end
                end
                return (S.ping.kits or {})[kind] or kits[kind]
            end)
            def("C_Ping.GetCooldownInfo", function()
                return copy(S.ping.cooldown or { startTimeMs = 0, endTimeMs = 0 })
            end)
            local function send(info)
                if not available() then return end
                local p, ms = S.ping, now() * 1000
                local failure = p.error
                if not _G.GetCVarBool("enablePings") then failure = _G.PING_FAILED_DISABLED_BY_SETTINGS
                elseif p.cooldown and ms < p.cooldown.endTimeMs then failure = _G.PING_FAILED_SPAMMING end
                if failure then
                    if st.fireEvent then
                        local n, err = st.fireEvent("PING_SYSTEM_ERROR", failure)
                        if not n then error(err, 0) end
                    end
                    return
                end
                if info.spellID then p.lastPing = { spellID = info.spellID }
                elseif info.itemID then p.lastPing = { itemID = info.itemID }
                else p.lastPing = { type = info.type, targetToken = info.targetToken } end
                if p.cooldownMs then p.cooldown = { startTimeMs = ms, endTimeMs = ms + p.cooldownMs } end
            end
            def("C_Ping.SendMacroPing", send)
            def("C_Ping.TogglePingListener", function(down)
                local p = S.ping
                if not available() or (p.listening == true) == down then return end
                p.listening = down
                -- Blizzard_PingUI sends a contextual ping on a short key release in KeyDown mode.
                if not down and tonumber(_G.GetCVar("pingMode")) == _G.Enum.PingMode.KeyDown then send({}) end
            end)
        end
    end
    -- EncounterWarningsDocumentation and AdvancedOptions. A realm can disable warnings even with CVars on.
    do
        area("encounterWarnings", nil, {})
        local function api(name, fn) def("C_EncounterWarnings." .. name, fn) end
        local function available() return S.encounterWarnings.available == true end
        local function enabled()
            return available() and _G.GetCVarBool("combatWarningsEnabled") and _G.GetCVarBool("encounterWarningsEnabled")
        end
        local function row(severity) return (S.encounterWarnings.severities or {})[severity] or {} end
        local function color(severity)
            local c = row(severity).color
            if c then return _G.CreateColor(c.r, c.g, c.b, c.a or 1) end
        end
        api("IsFeatureAvailable", available)
        api("IsFeatureEnabled", enabled)
        api("GetColorForSeverity", color)
        api("GetSoundKitForSeverity", function(severity) return row(severity).soundKitID end)
        api("GetEditModeWarningInfo", function(severity)
            local info = copy(row(severity).preview)
            if not info then return end
            info.severity, info.color = severity, color(severity)
            return info
        end)
        api("PlaySound", function(severity)
            local kit = row(severity).soundKitID
            if not kit or not enabled() or not _G.GetCVarBool("Sound_EnableEncounterWarningsSounds") then return end
            local played, handle = _G.PlaySound(kit)
            if played then return handle end
        end)
        api("SetPlayCustomSoundsWhenHidden", function(on) S.playHiddenWarnings = on end)
        api("GetPlayCustomSoundsWhenHidden", function() return S.playHiddenWarnings == true end)
        api("SetWarningsShown", function(on) S.warningsShown = on end)
        api("GetWarningsShown", function() return S.warningsShown ~= false end)
    end

    -- InvasionDataProvider refreshes map pins on QUEST_LOG_UPDATE. Expiry uses GetTime seconds.
    if client == "forever" then
        S.invasions = {}
        capi.areas.invasions = function(v)
            local rows, maps = {}, {}
            if v ~= false then
                if type(v) ~= "table" then error("invasions must be a table or false", 0) end
                for id, row in pairs(v) do
                    if type(id) ~= "number" or type(row) ~= "table" or type(row.uiMapID) ~= "number"
                        or type(row.x) ~= "number" or type(row.y) ~= "number" or type(row.name) ~= "string"
                        or type(row.atlasName) ~= "string" or (row.expires ~= nil and type(row.expires) ~= "number") then
                        error("invasions needs numeric IDs and { uiMapID, x, y, name, atlasName, expires? }", 0)
                    end
                    if maps[row.uiMapID] then error("invasions needs one pin per map", 0) end
                    rows[id], maps[row.uiMapID] = copy(row), true
                end
            end
            S.invasions = rows
            return { { "QUEST_LOG_UPDATE", n = 1 } }
        end
        local function active(id)
            local r = S.invasions[id]
            if r and (not r.expires or r.expires > now()) then return r end
        end
        def("C_InvasionInfo.AreInvasionsAvailable", function()
            for id in pairs(S.invasions) do if active(id) then return true end end
            return false
        end)
        def("C_InvasionInfo.GetInvasionForUiMapID", function(map)
            for id, r in pairs(S.invasions) do if r.uiMapID == map and active(id) then return id end end
        end)
        def("C_InvasionInfo.GetInvasionInfo", function(id)
            local r = active(id)
            if r then return { invasionID = id, name = r.name, atlasName = r.atlasName,
                position = _G.CreateVector2D(r.x, r.y), rewardQuestID = r.rewardQuestID } end
        end)
        def("C_InvasionInfo.GetInvasionTimeLeft", function(id)
            local r = active(id)
            if r and r.expires then return math.ceil((r.expires - now()) / 60) end
        end)
    end

    -- EventSchedulerUIDocumentation and Mainline/EventScheduler.lua. A received empty list is still data.
    if client == "forever" then
        area("eventScheduler", nil, {})
        local function api(name, fn) def("C_EventScheduler." .. name, fn) end
        local function hasData()
            local s = S.eventScheduler
            return s.scheduled ~= nil or s.ongoing ~= nil
        end
        local function request()
            local s = S.eventScheduler
            if not s.response or s.pending or (s.nextRequest and now() < s.nextRequest) then return end
            s.pending = true
            s.nextRequest = now() + (s.throttle or 0)
        end
        local previous = st.beforeAdvance
        st.beforeAdvance = function(...)
            local s = S.eventScheduler
            if s.pending then
                s.pending = nil
                s.scheduled, s.ongoing = copy(s.response.scheduled or {}), copy(s.response.ongoing or {})
                fire("EVENT_SCHEDULER_UPDATE")
            end
            return previous(...)
        end
        api("RequestEvents", request)
        api("HasData", hasData)
        api("CanShowEvents", function()
            local s = S.eventScheduler
            if s.canShow ~= nil then return s.canShow end
            return #(s.scheduled or {}) > 0 or #(s.ongoing or {}) > 0
        end)
        api("GetActiveContinentName", function()
            if S.eventScheduler.continentName then return S.eventScheduler.continentName end
        end)
        local function mapID(poi)
            local c = C()
            for id, map in pairs(c and c.location and c.location.maps or {}) do
                for _, r in ipairs(map.pois or {}) do if r.areaPoiID == poi then return id end end
            end
            return nil
        end
        api("GetEventUiMapID", mapID)
        api("GetEventZoneName", function(poi)
            local id = mapID(poi)
            local info = id and _G.C_Map.GetMapInfo(id)
            return info and info.name
        end)
        -- A reminder belongs to a specific occurrence, not to the shared eventID.
        local function reminder(row)
            local override = (S.eventScheduler.reminders or {})[row.eventKey]
            if override ~= nil then return override end
            return row.hasReminder == true
        end
        local function events(key)
            if not hasData() then request(); return end
            local rows = copy(S.eventScheduler[key] or {})
            for _, row in ipairs(rows) do
                if key == "scheduled" then row.hasReminder = reminder(row) end
                row.rewardsClaimed = row.rewardsClaimed == true
                local display = row.displayInfo or {}
                display.hideTimeLeft, display.hideDescription = display.hideTimeLeft == true, display.hideDescription == true
                row.displayInfo = display
            end
            return rows
        end
        api("GetOngoingEvents", function() return events("ongoing") end)
        api("GetScheduledEvents", function() return events("scheduled") end)
        api("HasSavedReminders", function()
            if not st.cvarsLoaded then return false end
            for _, on in pairs(S.eventScheduler.reminders or {}) do if on then return true end end
            for _, row in ipairs(S.eventScheduler.scheduled or {}) do if reminder(row) then return true end end
            return false
        end)
        local function set(key, on)
            local s = S.eventScheduler
            local existing = (s.reminders or {})[key]
            for _, row in ipairs(s.scheduled or {}) do
                if row.eventKey == key then existing = reminder(row); break end
            end
            if existing == nil or existing == on then return end
            s.reminders = s.reminders or {}
            s.reminders[key] = on
            fire("EVENT_SCHEDULER_UPDATE")
        end
        api("SetReminder", function(key) set(key, true) end)
        api("ClearReminder", function(key) set(key, false) end)
    end
    -- Store and auction UI reread the cached token price after receiving the
    -- result code. Both are explicit snapshots, including failures without a price.
    S.tokenMarket = {}
    local tokenNotices = {
        { "statusChanged", "TOKEN_STATUS_CHANGED" },
        { "redeemFrameShow", "TOKEN_REDEEM_FRAME_SHOW" },
        { "redeemGameTimeUpdated", "TOKEN_REDEEM_GAME_TIME_UPDATED" },
        { "redeemBalanceUpdated", "TOKEN_REDEEM_BALANCE_UPDATED" },
        { "auctionSold", "TOKEN_AUCTION_SOLD" },
    }
    capi.areas.tokenMarket = function(v)
        assert(v == false or type(v) == "table", "tokenMarket needs a table or false")
        local market = v == false and {} or copy(v)
        local events = {}
        for _, notice in ipairs(tokenNotices) do
            local field, name = notice[1], notice[2]
            assert(market[field] == nil or type(market[field]) == "boolean",
                "tokenMarket." .. field .. " needs a boolean")
            if market[field] then events[#events + 1] = { name, n = 1 } end
            market[field] = nil
        end
        local choice = market.redeemConfirmChoice
        assert(choice == nil or (nonnegativeInteger(choice) and choice > 0),
            "tokenMarket.redeemConfirmChoice needs a positive integer")
        if choice then events[#events + 1] = { "TOKEN_REDEEM_CONFIRM_REQUIRED", choice, n = 2 } end
        local result = market.redeemResult
        assert(result == nil or (type(result) == "table" and nonnegativeInteger(result.result)
            and result.result > 0 and nonnegativeInteger(result.choiceType) and result.choiceType > 0),
            "tokenMarket.redeemResult needs result and choiceType as positive integers")
        if result then events[#events + 1] = { "TOKEN_REDEEM_RESULT", result.result, result.choiceType, n = 3 } end
        market.redeemConfirmChoice, market.redeemResult = nil, nil
        S.tokenMarket = market
        return events
    end
    def("C_WowTokenPublic.GetCurrentMarketPrice", function() return S.tokenMarket.price end)
    def("C_WowTokenPublic.UpdateMarketPrice", function()
        if S.tokenMarket.result ~= nil then fire("TOKEN_MARKET_PRICE_UPDATED", S.tokenMarket.result) end
    end)
    -- AuctionHouseUtil, AuctionUI and WowTokenUI. Buying requests a dialog.
    -- No token is delivered and no money changes until a server confirms it.
    do
        local function api(name, fn) def("C_WowTokenPublic." .. name, fn) end
        api("GetCommerceSystemStatus", function()
            local t = S.tokenMarket
            return t.enabled == true, t.pollTimeSeconds or 0, t.balanceEnabled == true
        end)
        api("GetGuaranteedPrice", function() return S.tokenMarket.guaranteedPrice end)
        api("GetNumListedAuctionableTokens", function() return #(S.tokenMarket.listings or {}) end)
        api("GetListedAuctionableTokenInfo", function(index)
            local item = (S.tokenMarket.listings or {})[index]
            if item then return item.itemID, item.buyoutPrice, item.duration end
        end)
        api("IsAuctionableWowToken", function(id) return id == (S.tokenMarket.auctionableID or 122270) end)
        api("IsConsumableWowToken", function(id) return id == (S.tokenMarket.consumableID or _G.WOW_TOKEN_ITEM_ID or 122284) end)
        api("UpdateTokenCount", function() S.tokenMarket.countRequested = true end)
        api("UpdateListedAuctionableTokens", function()
            local t = S.tokenMarket
            t.listingsRequested = true
            if t.distributionResult ~= nil then fire("TOKEN_DISTRIBUTIONS_UPDATED", t.distributionResult) end
        end)
        def("C_WowTokenUI.ShouldDisplayInAuctionHouse", function()
            return S.tokenMarket.displayInAH == true
        end)
        def("C_WowTokenUI.StartTokenSell", function(guid)
            if type(guid) ~= "string" or guid == "" then error("Usage: C_WowTokenUI.StartTokenSell(tokenGUID)", 2) end
            local t = S.tokenMarket
            if not t.enabled then event("TOKEN_SELL_RESULT", _G.LE_TOKEN_RESULT_ERROR_DISABLED)
            elseif t.pending then event("TOKEN_SELL_RESULT", _G.LE_TOKEN_RESULT_ERROR_TRANSACTION_IN_PROGRESS)
            elseif t.sellError then event("TOKEN_SELL_RESULT", t.sellError)
            elseif (t.guaranteedPrice or t.price or 0) > 0 then
                t.pending, t.sellGUID, t.guaranteedPrice = true, guid, t.guaranteedPrice or t.price
                event("TOKEN_SELL_CONFIRM_REQUIRED")
            end
        end)
        api("BuyToken", function()
            local t = S.tokenMarket
            if not t.enabled then fire("TOKEN_BUY_RESULT", _G.LE_TOKEN_RESULT_ERROR_DISABLED)
            elseif t.pending then fire("TOKEN_BUY_RESULT", _G.LE_TOKEN_RESULT_ERROR_TRANSACTION_IN_PROGRESS)
            elseif t.buyError then fire("TOKEN_BUY_RESULT", t.buyError)
            elseif (t.price or 0) <= 0 then fire("TOKEN_BUY_RESULT", _G.LE_TOKEN_RESULT_ERROR_NONE_FOR_SALE)
            else
                t.pending, t.guaranteedPrice = true, t.guaranteedPrice or t.price
                fire("TOKEN_BUY_CONFIRM_REQUIRED")
            end
        end)
    end
    -- BlackMarketUI uses one-based list indexes and a distinct auction ID.
    -- The hot item and the list share one bid record.
    area("blackMarket", nil, {})
    do
        local function api(name, fn) def("C_BlackMarket." .. name, fn) end
        local function items()
            local b = S.blackMarket
            return b.open and b.items or {}
        end
        local function byID(id)
            if id ~= nil then
                for _, row in ipairs(items()) do if row.marketID == id then return row end end
            end
        end
        local function info(r)
            if r then
                return r.name, r.texture, r.quantity or 1, r.itemType, r.usable == true, r.level, r.levelType, r.sellerName,
                    r.minBid or 0, r.minIncrement or 0, r.currBid or 0, r.youHaveHighBid == true, r.numBids or 0,
                    r.timeLeft, r.link, r.marketID, r.quality
            end
        end
        api("GetNumItems", function() return #items() end)
        api("GetItemInfoByIndex", function(i) return info(items()[i]) end)
        api("GetItemInfoByID", function(id) return info(byID(id)) end)
        api("GetHotItem", function() return info(byID(S.blackMarket.hotID)) end)
        api("IsViewOnly", function() return S.blackMarket.viewOnly == true end)
        api("RequestItems", function()
            if S.blackMarket.open then fire("BLACK_MARKET_ITEM_UPDATE") end
        end)
        api("Close", function()
            if S.blackMarket.open then
                S.blackMarket.open = false
                fire("BLACK_MARKET_CLOSE")
            end
        end)
        api("ItemPlaceBid", function(id, bid)
            local r = byID(id)
            if not r or S.blackMarket.viewOnly or r.youHaveHighBid or r.bidResult == nil then return end
            local previous = r.currBid or 0
            local minimum = previous > 0 and previous + (r.minIncrement or 0) or (r.minBid or 0)
            if type(bid) ~= "number" or bid % 1 ~= 0 or bid <= previous or bid < minimum or bid > C().money then return end
            if r.bidResult == 0 then
                C().money = C().money - bid
                r.currBid, r.youHaveHighBid, r.numBids = bid, true, (r.numBids or 0) + 1
                fire("PLAYER_MONEY")
            end
            fire("BLACK_MARKET_BID_RESULT", id, r.bidResult)
        end)
    end
    def("C_StorePublic.EventStoreUISetShown", function(shown, key)
        if type(shown) ~= "boolean" or key ~= nil and type(key) ~= "string" then
            error("Usage: C_StorePublic.EventStoreUISetShown(newShown [, contextKey])", 2)
        end
        S.storeVisibility = S.storeVisibility or {}
        table.insert(S.storeVisibility, { shown = shown, contextKey = key })
    end)
    def("C_StorePublic.DoesGroupHavePurchaseableProducts", function(groupID)
        if type(groupID) ~= "number" then error("Usage: C_StorePublic.DoesGroupHavePurchaseableProducts(groupID)", 2) end
        return S.flags.store == true and (S.flags.storeProductGroups or {})[groupID] == true
    end)
    def("C_StorePublic.HasPurchaseableProducts", function()
        return S.flags.store == true and #(S.flags.storeProducts or {}) > 0
    end)
    def("C_StorePublic.IsEnabled", function() return S.flags.store == true end)
    -- PetInfoDocumentation, shared slash commands and the numbered StableUI popups.
    do
        local function active() return C() and C().pet end
        local modeTokens = { PET_PASSIVE = "PASSIVE", PET_AGGRESSIVE = "AGGRESSIVE",
            PET_ASSIST = "ASSIST", PET_DEFENSIVE = "DEFENSIVE", PET_DEFENSIVEASSIST = "DEFENSIVEASSIST" }
        local function mode(name)
            local p = active()
            if not p or p.dead or p.actionsUsable == false or p.mode == name then return end
            p.mode = name
            for _, action in pairs(p.actions or {}) do
                local modeName = modeTokens[action.name] or (action.name or ""):match("^PET_MODE_(.+)$")
                if modeName then action.active = modeName == name end
            end
            fire("PET_BAR_UPDATE")
        end
        def("C_PetInfo.PetAssistMode", function() mode("ASSIST") end)
        def("PetAssistMode", d["C_PetInfo.PetAssistMode"])
        def("PetPassiveMode", function() mode("PASSIVE") end)
        def("PetAggressiveMode", function() mode("AGGRESSIVE") end)
        def("PetDefensiveMode", function() mode("DEFENSIVE") end)
        if client == "forever" then def("PetDefensiveAssistMode", function() mode("DEFENSIVEASSIST") end) end
        local function move(pending, order)
            local p = active()
            if not p or p.dead or p.actionsUsable == false then return end
            if (p.movePending == true) ~= pending then
                p.movePending = pending
                if client == "forever" then fire("PET_ORDER_MOVE_TO_PENDING_CHANGED", pending) end
            end
            if order and p.order ~= order then
                p.order = order
                for _, action in pairs(p.actions or {}) do
                    if action.name == "PET_ACTION_FOLLOW" or action.name == "PET_ACTION_WAIT" or action.name == "PET_ACTION_MOVE_TO" then
                        action.active = action.name == order
                    end
                end
                fire("PET_BAR_UPDATE")
            end
        end
        def("PetMoveTo", function(target)
            if target and target ~= "" then
                if _G.UnitExists(target) then move(false, "PET_ACTION_MOVE_TO") end
            else move(true) end
        end)
        def("PetFollow", function() move(false, "PET_ACTION_FOLLOW") end)
        def("PetWait", function() move(false, "PET_ACTION_WAIT") end)
        def("C_PetInfo.IsPetOrderMoveToPending", function() return (active() or {}).movePending == true end)
        def("C_PetInfo.GetPetUIModelSceneID", function() return (active() or {}).uiModelSceneID or 0 end)
        def("C_PetInfo.CanPetEatItem", function(id) return ((active() or {}).edibleItems or {})[id] == true end)
        -- ActionButtonUtil looks up action IDs, not bar slot numbers.
        local function byID(id)
            for _, action in pairs((active() or {}).actions or {}) do
                if id and action.actionID == id then return action end
            end
        end
        def("C_PetInfo.GetSpellForPetAction", function(id) return (byID(id) or {}).spellID end)
        def("C_PetInfo.IsPetActionPassive", function(id) return (byID(id) or {}).passive == true end)
        def("C_PetInfo.GetPetTamersForMap", function(id)
            local map = (((C() or {}).location or {}).maps or {})[id] or {}
            local rows = copy(map.petTamers or {})
            for _, row in ipairs(rows) do
                local pos = row.position
                if pos then row.position = _G.CreateVector2D(pos.x, pos.y) end
            end
            return rows
        end)
        -- The current unit and its stable record can refer to the same pet.
        local function selected(number)
            local pet = active()
            if number and (not pet or pet.petNumber ~= number) then pet = nil end
            number = number or (pet and pet.petNumber)
            if number then
                for slot, row in pairs(S.stable) do
                    if type(slot) == "number" and row.petNumber == number then return pet, row, slot end
                end
            end
            return pet
        end
        def("PetCanBeRenamed", function() return (active() or {}).canRename == true end)
        def("PetCanBeAbandoned", function() return (active() or {}).canAbandon == true end)
        def("PetCanBeDismissed", function() local p = active(); return p ~= nil and p.canDismiss ~= false end)
        local function rename(name, number, declensions)
            local pet, row = selected(number)
            if type(name) ~= "string" or name == "" or pet and pet.canRename ~= true or row and row.canRename == false then return end
            if pet then
                pet.name, pet.canRename, pet.declensions = name, false, copy(declensions)
                event("LOCALPLAYER_PET_RENAMED")
                fire("UNIT_NAME_UPDATE", "pet")
            end
            if row then
                row.name, row.canRename, row.declensions = name, false, copy(declensions)
                fire("PET_STABLE_UPDATE")
            end
        end
        local function abandon(number)
            local pet, row, slot = selected(number)
            if pet and pet.canAbandon ~= true or row and row.canAbandon == false then return end
            if pet then C().pet = nil end
            if row then
                -- The occupied slot proved it was unlocked, even without an explicit slot count.
                S.stable.slots = math.max(S.stable.slots or 0, slot - 1)
                S.stable[slot] = nil
                if S.stable.selected == slot then S.stable.selected = nil end
                fire("PET_STABLE_UPDATE")
            end
            local cursor = C().cursor
            if cursor and cursor.type == "pet" and cursor.id == (slot or (pet and 1)) then _G.ClearCursor() end
            if pet then fire("UNIT_PET", "player") end
        end
        def("C_PetInfo.PetAbandon", abandon)
        def("C_PetInfo.PetRename", rename)
        def("PetAbandon", function() abandon() end)
        def("PetRename", function(name) rename(name) end)
    end
    do
        local function index(rows)
            local map, order = {}, {}
            for _, row in ipairs(rows) do
                local id = type(row) == "table" and row.spellID or row
                assert(type(id) == "number" and id > 0 and id % 1 == 0, "overlays needs positive spell IDs")
                if type(row) == "table" then
                    for _, key in ipairs({ "overlayFileDataID", "locationType", "scale", "r", "g", "b" }) do
                        assert(type(row[key]) == "number", "overlays needs numeric " .. key)
                    end
                end
                if not map[id] then order[#order + 1] = id end
                map[id] = row
            end
            return map, order
        end
        local active, order = {}, {}
        capi.areas.overlays = function(v)
            local rows, out = copy(v or {}), {}
            local nextActive, nextOrder = index(rows)
            for _, id in ipairs(order) do
                if not nextActive[id] then out[#out + 1] = { "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", id, n = 2 } end
                if type(active[id]) == "table" and type(nextActive[id]) ~= "table" then
                    out[#out + 1] = { "SPELL_ACTIVATION_OVERLAY_HIDE", id, n = 2 }
                end
            end
            for _, id in ipairs(nextOrder) do
                local row = nextActive[id]
                if not active[id] then out[#out + 1] = { "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", id, n = 2 } end
                if type(row) == "table" and type(active[id]) ~= "table" then
                    out[#out + 1] = { "SPELL_ACTIVATION_OVERLAY_SHOW", id, row.overlayFileDataID, row.locationType,
                        row.scale, row.r, row.g, row.b, n = 8 }
                end
            end
            S.overlays, active, order = rows, nextActive, nextOrder
            return out
        end
        def("C_SpellActivationOverlay.IsSpellOverlayed", function(id) return active[id] ~= nil end)
    end
    def("C_IncomingSummon.HasIncomingSummon", function(unit)
        local c = C()
        if unit == "player" and c and c.player.summon then
            return _G.C_IncomingSummon.IncomingSummonStatus(unit) ~= _G.Enum.SummonStatus.None
        end
        return S.summons[unit] == true
    end)
    def("C_SpellBook.HasPetSpells", function() if S.petSpells and S.petSpells > 0 then return S.petSpells, "PET" end end)
    -- PetStable.lua (Era) and Blizzard_StableUI.lua (Forever): slot one
    -- represents the current pet. An explicit stable snapshot can outlive it.
    S.stable = {}
    capi.areas.stable = function(v)
        local before = S.stable.atMaster == true
        S.stable = copy(v or {})
        local after = S.stable.atMaster == true
        if before ~= after then return { { after and "PET_STABLE_SHOW" or "PET_STABLE_CLOSED", n = 1 } } end
        return {}
    end
    do
        local function pet(i) return type(i) == "number" and (S.stable[i] or (i == 1 and C().pet or nil)) or nil end
        def("C_PlayerInfo.GetPetStableCreatureDisplayInfoID", function(i)
            local r = pet(i)
            if r then return r.displayID or r.creatureDisplayID end
        end)
        def("GetStablePetInfo", function(i)
            local p = pet(i)
            if p then return p.icon, p.name, p.level, p.familyName, p.loyaltyName or p.specialization end
        end)
        local function info(i)
            local p = copy(pet(i))
            if not p then return end
            p.slotID, p.happinessLevel, p.experience = i, p.happinessLevel or p.happiness, p.experience or p.xp
            p.foodTypes, p.callSpellID = nil, nil
            p.isFavorite = p.isFavorite == true
            return p
        end
        def("C_StableInfo.GetStablePetInfo", info)
        def("GetStablePetFoodTypes", function(i) local p = pet(i); return unpack(p and p.foodTypes or {}) end)
        def("C_StableInfo.GetStablePetFoodTypes", function(i) local p = pet(i); return copy(p and p.foodTypes or {}) end)
        -- Both client PetConsts tables allow one active pet and two purchased slots.
        local function capacity()
            return math.min(2, math.max(S.stable.slots or 0, pet(3) and 2 or pet(2) and 1 or 0))
        end
        local function atMaster() return S.stable.atMaster == true end
        local function cost() return capacity() < 2 and (S.stable.costs or {})[capacity() + 1] or nil end
        local function access(slot)
            return atMaster() and type(slot) == "number" and slot % 1 == 0 and slot >= 1 and slot <= capacity() + 1
        end
        local function stableAPI(name, fn)
            def(client == "era" and name or "C_StableInfo." .. name, fn)
        end
        def("C_StableInfo.GetNumActivePets", function() return pet(1) and 1 or 0 end)
        def("C_StableInfo.GetNumStablePets", function() return (pet(2) and 1 or 0) + (pet(3) and 1 or 0) end)
        def("C_StableInfo.GetActivePetList", function() return { info(1) } end)
        def("C_StableInfo.GetStabledPetList", function()
            local list = {}
            for i = 2, 3 do list[#list + 1] = info(i) end
            return list
        end)
        def("C_StableInfo.GetAvailablePetSpecInfos", function() return copy(S.stable.specs or {}) end)
        def("C_StableInfo.IsBonusPetSlotAvailable", function() return S.stable.bonusSlot == true end)
        def("C_StableInfo.IsPetFavorite", function(slot)
            local p = pet(slot)
            return p and p.isFavorite == true or false
        end)
        def("C_StableInfo.SetPetFavorite", function(slot, favorite)
            local p = pet(slot)
            if not p or (p.isFavorite == true) == favorite then return end
            p.isFavorite = favorite
            fire("PET_STABLE_FAVORITES_UPDATED")
        end)
        stableAPI("IsAtStableMaster", atMaster)
        stableAPI("GetNumStableSlots", capacity)
        stableAPI("GetNextStableSlotCost", function() return cost() or 0 end)
        stableAPI("BuyStableSlot", function()
            local n = cost()
            if not atMaster() or not n or n < 0 or n % 1 ~= 0 or C().money < n then return end
            S.stable.slots = capacity() + 1
            if n > 0 then C().money = C().money - n; fire("PLAYER_MONEY") end
            fire("PET_STABLE_UPDATE")
        end)
        stableAPI("ClosePetStables", function()
            if not atMaster() then return end
            S.stable.atMaster, S.stable.selected = false, nil
            if C().cursor and C().cursor.type == "pet" then _G.ClearCursor() end
            fire("PET_STABLE_CLOSED")
        end)
        stableAPI("PickupStablePet", function(slot)
            if not access(slot) or not pet(slot) or C().cursor then return end
            C().cursor = { type = "pet", id = slot }
            fire("CURSOR_CHANGED")
        end)
        local function swap(origin, destination)
            if not access(origin) or not access(destination) or origin == destination or not pet(origin) then return false end
            S.stable.slots = capacity()
            S.stable[origin], S.stable[destination] = pet(destination), pet(origin)
            if origin == 1 or destination == 1 then
                C().pet, S.stable[1] = S.stable[1], nil
                fire("UNIT_PET", "player")
            end
            S.stable.selected = destination
            fire("PET_STABLE_UPDATE")
            return true
        end
        stableAPI("SetPetSlot", function(origin, destination) swap(origin, destination) end)
        def("GetSelectedStablePet", function() return S.stable.selected or 0 end)
        def("ClickStablePet", function(slot)
            local c = C().cursor
            if c and c.type == "pet" then
                if not swap(c.id, slot) then return false end
                _G.ClearCursor()
                return true
            end
            if c or not access(slot) or not pet(slot) then return false end
            S.stable.selected = slot
            return true
        end)
        def("SetPetStablePaperdoll", function(model)
            local p = pet(S.stable.selected)
            local id = p and (p.displayID or p.creatureDisplayID)
            if id then model:SetDisplayInfo(id) else model:ClearModel() end
        end)
        -- SpellFlyout.lua resolves a Call Pet spell into its index and name.
        def("GetCallPetSpellInfo", function(id)
            if not id then return end
            for i, p in pairs(S.stable) do if type(i) == "number" and p.callSpellID == id then return i, p.name end end
            local p = pet(1)
            if p and p.callSpellID == id then return 1, p.name end
        end)
    end

    local function petAbility(id)
        if not id then return end
        local a = (S.petBattleData.abilities or {})[id]
        if a then return a end
        for _, pet in ipairs(S.petJournal and S.petJournal.pets or {}) do
            for _, entry in ipairs(pet.abilities or {}) do
                if type(entry) == "table" and entry.abilityID == id then return entry, pet.petType end
            end
        end
    end

    -- Blizzard_PetBattleUI.lua reads teams by owner, including weather at
    -- owner 0, slot 0. A boolean petBattle remains a flag with no team data.
    do
        local function team(owner) return type(S.petBattle) == "table" and S.petBattle[owner] or {} end
        local function unit(owner, slot) return team(owner)[slot] end
        def("C_PetBattles.GetNumPets", function(owner) return #team(owner) end)
        def("C_PetBattles.GetActivePet", function(owner) return team(owner).active end)
        for suffix, key in pairs({ BreedQuality = "quality", Icon = "icon", DisplayID = "displayID", PetSpeciesID = "speciesID",
            Level = "level", Health = "health", MaxHealth = "maxHealth", PetType = "petType", Power = "power", Speed = "speed" }) do
            def("C_PetBattles.Get" .. suffix, function(owner, slot)
                local p = unit(owner, slot)
                if p then return p[key] end
            end)
        end
        def("C_PetBattles.GetName", function(owner, slot)
            local p = unit(owner, slot)
            if p then return p.customName or p.name, p.name end
        end)
        local function auras(owner, slot) local p = unit(owner, slot); return p and p.auras or {} end
        def("C_PetBattles.GetNumAuras", function(owner, slot) return #auras(owner, slot) end)
        def("C_PetBattles.GetAuraInfo", function(owner, slot, index)
            local a = auras(owner, slot)[index]
            if a then return a.auraID, a.instanceID, a.turnsRemaining, a.isBuff, a.casterOwner, a.casterIndex end
        end)

        if client == "forever" then
            local stats = {
                { "health", "HEALTH_CHANGED", true }, { "maxHealth", "MAX_HEALTH_CHANGED", true },
                { "xp", "XP_CHANGED", true }, { "level", "LEVEL_CHANGED" }, { "petType", "PET_TYPE_CHANGED" },
            }
            local function auraInstances(pet)
                local list, byID = {}, {}
                if type(pet.auras) == "table" then
                    for _, aura in ipairs(pet.auras) do
                        if type(aura) == "table" and nonnegativeInteger(aura.instanceID) and not byID[aura.instanceID] then
                            list[#list + 1] = aura.instanceID
                            byID[aura.instanceID] = aura
                        end
                    end
                end
                return list, byID
            end
            capi.petBattleUpdates = function(out, before, battle)
                for owner = 0, 2 do
                    for slot = 0, owner == 0 and 0 or 3 do
                        local prior = (before[owner] or {})[slot]
                        local current = (battle[owner] or {})[slot]
                        if type(prior) == "table" and type(current) == "table" then
                            for _, stat in ipairs(stats) do
                                local old, new = prior[stat[1]], current[stat[1]]
                                if type(old) == "number" and type(new) == "number" and old ~= new then
                                    out[#out + 1] = { "PET_BATTLE_" .. stat[2], owner, slot, stat[3] and new - old or new, n = 4 }
                                end
                            end
                        end
                        if type(prior) == "table" or type(current) == "table" then
                            local oldIDs, old = auraInstances(type(prior) == "table" and prior or {})
                            local newIDs, new = auraInstances(type(current) == "table" and current or {})
                            for _, id in ipairs(oldIDs) do
                                if not new[id] then
                                    out[#out + 1] = { "PET_BATTLE_AURA_CANCELED", owner, slot, id, n = 4 }
                                end
                            end
                            for _, id in ipairs(newIDs) do
                                if not old[id] then
                                    out[#out + 1] = { "PET_BATTLE_AURA_APPLIED", owner, slot, id, n = 4 }
                                elseif not sameValue(old[id], new[id]) then
                                    out[#out + 1] = { "PET_BATTLE_AURA_CHANGED", owner, slot, id, n = 4 }
                                end
                            end
                        end
                    end
                end
            end
        end

        -- SharedPetBattleTemplates also reads ability definitions outside combat.
        area("petBattleData", nil, {})
        local function battle() return type(S.petBattle) == "table" and S.petBattle or {} end
        local function slotInfo(owner, slot, index)
            local p = unit(owner, slot)
            local entry = p and p.abilities and p.abilities[index]
            if type(entry) == "number" then return { id = entry } end
            return entry
        end
        local function info(id)
            local a, speciesType = petAbility(id)
            if a then return id, a.name, a.icon, a.maxCooldown, a.description, a.numTurns, a.petType or speciesType, a.noStrongWeakHints end
        end
        def("C_PetBattles.GetAbilityInfoByID", info)
        def("C_PetBattles.GetAbilityInfo", function(owner, slot, index)
            local a = slotInfo(owner, slot, index)
            if a then return info(a.id or a.abilityID) end
        end)
        local function abilityState(owner, slot, index)
            local a = slotInfo(owner, slot, index)
            if not a then return end
            local cd, lock = a.cooldown or 0, a.lockdown or 0
            return a.usable ~= false and cd == 0 and lock == 0, cd, lock
        end
        def("C_PetBattles.GetAbilityState", abilityState)
        def("C_PetBattles.GetAbilityEffectInfo", function(id, turn, index, key)
            local a = petAbility(id)
            local row = a and a.effects and a.effects[turn]
            if row and row[index] then return row[index][key] end
        end)
        for name, key in pairs({ GetAbilityProcTurnIndex = "procTurns", GetAbilityStateModification = "modifications" }) do
            def("C_PetBattles." .. name, function(id, k)
                local a = petAbility(id)
                if a and a[key] then return a[key][k] end
            end)
        end
        def("C_PetBattles.GetAttackModifier", function(attacker, defender)
            local row = (S.petBattleData.modifiers or {})[attacker]
            return row and row[defender] or 1 -- SharedPetBattleTemplates compares every type to neutral.
        end)
        def("C_PetBattles.GetAllEffectNames", function() return unpack(S.petBattleData.effectNames or {}) end)
        def("C_PetBattles.GetAllStates", function(out)
            for name, id in pairs(S.petBattleData.states or {}) do out[name] = id end
        end)
        def("C_PetBattles.GetStateValue", function(owner, slot, id)
            local p = unit(owner, slot)
            if p and p.states then return p.states[id] end
        end)
        def("C_PetBattles.GetXP", function(owner, slot)
            local p = unit(owner, slot)
            if p then return p.xp, p.maxXP end
        end)
        def("C_PetBattles.IsPlayerNPC", function(owner) return team(owner).npc == true end)
        def("C_PetBattles.IsWildBattle", function() return battle().wild == true end)
        def("C_PetBattles.GetBattleState", function() return battle().state end)
        def("C_PetBattles.GetForfeitPenalty", function() return battle().forfeitPenalty end)
        def("C_PetBattles.GetPlayerTrapAbility", function() return battle().trapAbility end)
        def("C_PetBattles.GetTurnTimeInfo", function()
            local b = battle()
            if b.remaining then return math.max(0, b.remaining - (b.startedAt and now() - b.startedAt or 0)), b.turnTime end
        end)
        def("C_PetBattles.IsWaitingOnOpponent", function() return battle().waiting == true end)
        def("C_PetBattles.ShouldShowPetSelect", function() return battle().showPetSelect == true end)
        -- Record the choice only. A new snapshot supplies the outcome of a round.
        local function swapOut()
            local p = unit(1, team(1).active)
            return p ~= nil and p.canSwapOut ~= false
        end
        local function swapIn(slot)
            local p = unit(1, slot)
            return p ~= nil and slot ~= team(1).active and p.canSwapIn ~= false and (p.health or 0) > 0
        end
        def("C_PetBattles.CanActivePetSwapOut", swapOut)
        def("C_PetBattles.CanPetSwapIn", swapIn)
        def("C_PetBattles.IsSkipAvailable", function() return battle().skip == true end)
        def("C_PetBattles.IsTrapAvailable", function() return battle().trapAvailable == true, battle().trapError end)
        def("C_PetBattles.GetSelectedAction", function()
            local b = battle()
            if b.action then return b.action, b.actionIndex end
        end)
        local function choose(kind, index)
            local b = battle()
            if b.waiting or (b.action and b.action ~= 0) then return end
            b.action, b.actionIndex = kind, index
            fire("PET_BATTLE_ACTION_SELECTED")
        end
        def("C_PetBattles.UseAbility", function(index)
            if abilityState(1, team(1).active, index) then choose(Enum.BattlePetAction.Ability, index) end
        end)
        def("C_PetBattles.ChangePet", function(slot)
            if swapIn(slot) and (not team(1).active or swapOut()) then choose(Enum.BattlePetAction.SwitchPet, slot) end
        end)
        def("C_PetBattles.UseTrap", function() if battle().trapAvailable then choose(Enum.BattlePetAction.Trap) end end)
        def("C_PetBattles.SkipTurn", function() if battle().skip then choose(Enum.BattlePetAction.Skip) end end)
        def("C_PetBattles.ForfeitGame", function()
            if S.petBattle then S.petBattle = false; fire("PET_BATTLE_CLOSE") end
        end)

        -- QueueStatusFrame uses a start timestamp. The server supplies proposals.
        area("petBattleQueue", "PET_BATTLE_QUEUE_STATUS", {})
        local function canAccept()
            local q = S.petBattleQueue
            return q.status == "proposal" and q.canAccept ~= false and not q.accepted
        end
        def("C_PetBattles.GetPVPMatchmakingInfo", function()
            local q = S.petBattleQueue
            if q.status then return q.status, q.estimatedTime, q.queuedTime end
        end)
        def("C_PetBattles.CanAcceptQueuedPVPMatch", canAccept)
        def("C_PetBattles.StartPVPMatchmaking", function()
            if S.petBattle or S.petBattleQueue.status then return end
            S.petBattleQueue.status, S.petBattleQueue.queuedTime = "queued", now()
            fire("PET_BATTLE_QUEUE_STATUS")
        end)
        local function stop()
            if S.petBattleQueue.status then S.petBattleQueue = {}; fire("PET_BATTLE_QUEUE_STATUS") end
        end
        def("C_PetBattles.StopPVPMatchmaking", stop)
        def("C_PetBattles.AcceptQueuedPVPMatch", function()
            if canAccept() then
                S.petBattleQueue.accepted = true
                fire("PET_BATTLE_QUEUE_PROPOSAL_ACCEPTED")
                fire("PET_BATTLE_QUEUE_STATUS")
            end
        end)
        def("C_PetBattles.DeclineQueuedPVPMatch", function()
            if S.petBattleQueue.status == "proposal" and not S.petBattleQueue.accepted then
                fire("PET_BATTLE_QUEUE_PROPOSAL_DECLINED")
                stop()
            end
        end)
        capi.areas.petBattleDuel = function(request)
            if request == false then
                S.petBattleDuel = nil
                return { { "PET_BATTLE_PVP_DUEL_REQUEST_CANCEL", n = 1 } }
            end
            if type(request) ~= "table" or type(request.fullName) ~= "string" then error("petBattleDuel requires fullName") end
            S.petBattleDuel = copy(request)
            return { { "PET_BATTLE_PVP_DUEL_REQUESTED", request.fullName, n = 2 } }
        end
        def("C_PetBattles.StartPVPDuel", function(unitToken, exactMatch)
            if not S.petBattle and not S.petBattleDuel then S.petBattleDuel = { unit = unitToken, exactMatch = exactMatch } end
        end)
        def("C_PetBattles.AcceptPVPDuel", function()
            local duel = S.petBattleDuel
            if duel and duel.fullName then duel.accepted = true end
        end)
        def("C_PetBattles.CancelPVPDuel", function() S.petBattleDuel = nil end)
        def("C_PetBattles.SetPendingReportBattlePetTarget", function(index)
            local p = unit(2, index)
            S.pendingPetReport = p and { petIndex = index, speciesID = p.speciesID, name = p.customName } or nil
        end)
        def("C_PetBattles.SetPendingReportTargetFromUnit", function(token)
            S.pendingPetReport = token and { unit = token } or nil
        end)
    end

    do
        capi.areas.duel = function(request)
            if request == false then
                if not S.duel then return end
                S.duel = nil
                return { { "DUEL_FINISHED", n = 1 } }
            end
            if type(request) == "table" and request.name == nil and request.outOfBounds ~= nil then
                local outOfBounds = request.outOfBounds
                if type(outOfBounds) ~= "boolean" then error("duel.outOfBounds must be boolean") end
                local duel = S.duel
                if not duel or not duel.accepted or outOfBounds == (duel.outOfBounds == true) then return end
                duel.outOfBounds = outOfBounds
                return { { outOfBounds and "DUEL_OUTOFBOUNDS" or "DUEL_INBOUNDS", n = 1 } }
            end
            if type(request) ~= "table" or type(request.name) ~= "string" or request.name == "" then
                error("duel requires name")
            end
            if request.toTheDeath ~= nil and type(request.toTheDeath) ~= "boolean" then error("duel.toTheDeath must be boolean") end
            S.duel = { name = request.name, guid = request.guid, level = request.level, toTheDeath = request.toTheDeath }
            local eventName = request.toTheDeath and "DUEL_TO_THE_DEATH_REQUESTED" or "DUEL_REQUESTED"
            return { { eventName, request.name, n = 2 } }
        end
        if client == "era" then
            def("GetDuelerInfo", function()
                if S.duel and S.duel.guid then return S.duel.guid, S.duel.level end
            end)
        end
        def("StartDuel", function(target, exactMatch, toTheDeath)
            if S.duel then return end
            S.duel = {
                target = (target == nil or target == "") and "target" or target,
                exactMatch = exactMatch == true,
                toTheDeath = toTheDeath == true,
            }
        end)
        def("AcceptDuel", function()
            local duel = S.duel
            if duel and duel.name then duel.accepted = true end
        end)
        def("CancelDuel", function()
            if S.duel and not S.duel.accepted then S.duel = nil end
        end)
        def("ForfeitDuel", function()
            local duel = S.duel
            S.duel = nil
            if duel and duel.accepted then fire("DUEL_FINISHED") end
        end)
    end

    -- Blizzard_PetCollection.lua filters the indexed list, not direct lookups.
    -- Each row describes a species, with petID only on collected copies.
    do
        local function rows() return S.petJournal and S.petJournal.pets or {} end
        capi.areas.petJournal = function(v)
            local failure = v and v.legacySummonError
            if client == "forever" and v and failure ~= nil then
                assert(type(failure) == "table" and nonnegativeInteger(failure.errorType)
                    and type(failure.message) == "string", "petJournal.legacySummonError needs errorType and message")
            end
            local events, known, seen = {}, {}, {}
            for _, pet in ipairs(rows()) do
                if pet.petID then known[pet.petID] = true end
            end
            for _, pet in ipairs(v and v.pets or {}) do
                local id = pet.petID
                if id ~= nil then
                    if type(id) ~= "string" or id == "" or seen[id] then
                        error("petJournal.pets needs a unique petID for each collected pet", 0)
                    end
                    seen[id] = true
                    if S.petJournal and not known[id] then
                        events[#events + 1] = { "NEW_PET_ADDED", id, n = 2 }
                    end
                end
            end
            S.petJournal = v and copy(v) or nil
            return events
        end
        local function lookup(key, id)
            if not id then return end
            for _, p in ipairs(rows()) do if p[key] == id then return p end end
        end
        local function byID(id) return lookup("petID", id) end
        local function defaults() return { search = "", flags = {}, types = {}, sources = {} } end
        local filters = defaults()
        def("C_PetJournal.SetDefaultFilters", function() filters = defaults() end)
        def("C_PetJournal.GetSearchFilter", function() return filters.search end)
        def("C_PetJournal.ClearSearchFilter", function() filters.search = "" end)
        def("C_PetJournal.SetSearchFilter", function(text) filters.search = text or "" end)
        local function checked(group, id)
            local value = filters[group][id]
            if value == nil then return filters[group].all ~= false end
            return value
        end
        for _, spec in ipairs({ { "flags", "FilterChecked", "FilterChecked" }, { "types", "PetTypeFilter", "PetTypeChecked", "PetTypes" },
            { "sources", "PetSourceChecked", "PetSourceChecked", "PetSources" } }) do
            local group = spec[1]
            def("C_PetJournal.Set" .. spec[2], function(id, value) filters[group][id] = value end)
            def("C_PetJournal.Is" .. spec[3], function(id) return checked(group, id) end)
            if spec[4] then def("C_PetJournal.SetAll" .. spec[4] .. "Checked", function(value) filters[group] = { all = value } end) end
        end
        local function visible(p)
            local text = filters.search:lower()
            return checked("flags", p.petID and 1 or 2) and checked("flags", p.canBattle == false and 4 or 3)
                and checked("types", p.petType) and checked("sources", p.source)
                and (text == "" or (p.name or ""):lower():find(text, 1, true) or (p.customName or ""):lower():find(text, 1, true))
        end
        def("C_PetJournal.GetNumPets", function()
            if not S.petJournal and st.onChosen then st.onChosen("C_PetJournal.GetNumPets") end
            local total, owned = 0, 0
            for _, p in ipairs(rows()) do
                if visible(p) then total = total + 1; if p.petID then owned = owned + 1 end end
            end
            return total, owned
        end)
        local function species(p)
            return p.name, p.icon, p.petType, p.creatureID, p.sourceText, p.description, p.isWild, p.canBattle, p.tradable, p.unique
        end
        local function journal() return S.petJournal or {} end
        local function register(name, fn) def("C_PetJournal." .. name, fn) end
        local function update() fire("PET_JOURNAL_LIST_UPDATE") end
        local function dimension(prefix)
            local strings = st.surface.game.strings
            local n = 0
            while strings[prefix .. (n + 1)] do n = n + 1 end
            return n
        end
        -- The census's source labels agree with CTProbe I16 (12 on both clients).
        register("GetNumPetSources", function() return dimension("BATTLE_PET_SOURCE_") end)
        register("GetNumPetTypes", function() return dimension("BATTLE_PET_NAME_") end)
        register("IsUsingDefaultFilters", function()
            if filters.search ~= "" then return false end
            for key, n in pairs({ flags = 4, types = dimension("BATTLE_PET_NAME_"), sources = dimension("BATTLE_PET_SOURCE_") }) do
                for i = 1, n do if not checked(key, i) then return false end end
            end
            return true
        end)
        register("SetPetSortParameter", function(value)
            if value == 1 or value == 2 or value == 3 or value == 4 then filters.sort = value; update() end
        end)
        register("GetPetSortParameter", function() return filters.sort or 1 end)
        local function indexed(index)
            local list = {}
            for i, p in ipairs(rows()) do if visible(p) then list[#list + 1] = i end end
            local mode = filters.sort
            if mode then
                local function key(p)
                    if mode == 2 then return -(p.level or 0) end
                    if mode == 3 then return -(p.quality or 0) end
                    if mode == 4 then return p.petType or 0 end
                    return (p.customName or p.name or ""):lower()
                end
                table.sort(list, function(i, j)
                    local x, y = key(rows()[i]), key(rows()[j])
                    return x < y or (x == y and i < j)
                end)
            end
            return rows()[list[index]]
        end
        register("GetPetInfoByIndex", function(index)
            local p = indexed(index)
            if p then return p.petID, p.speciesID, p.petID ~= nil, p.customName, p.level, p.isFavorite, p.isRevoked, species(p) end
        end)
        local function bySpecies(id) return lookup("speciesID", id) end
        -- PetJournalInfoDocumentation: table fields use petLevel/maxXP, unlike the legacy tuples.
        local function info(p, owned)
            if not p then return end
            local out = {}
            for _, k in ipairs({ "speciesID", "displayID", "icon", "petType", "creatureID", "name", "sourceText", "description",
                "isWild", "canBattle", "tradable", "unique", "obtainable", "canAttachToDecor" }) do out[k] = p[k] end
            out.creatureModelScale = p.desiredScale
            if owned then out.customName, out.petLevel, out.xp, out.maxXP, out.isFavorite = p.customName, p.level, p.xp, p.maxXp, p.isFavorite end
            return out
        end
        register("GetPetInfoTableByPetID", function(id) return info(byID(id), true) end)
        register("GetPetInfoTableBySpeciesID", function(id) return info(bySpecies(id)) end)
        register("GetPetInfoByItemID", function(id)
            local p = lookup("itemID", id)
            if p then return p.name, p.icon, p.petType, p.creatureID, p.sourceText, p.description, p.isWild, p.canBattle, p.tradable,
                p.unique, p.obtainable, p.displayID, p.speciesID end
        end)
        register("GetPetModelSceneInfoBySpeciesID", function(id)
            local p = bySpecies(id)
            if p then return p.cardModelSceneID, p.loadoutModelSceneID end
        end)
        register("FindPetIDByName", function(name)
            for _, p in ipairs(rows()) do
                if p.petID and ((p.customName or ""):lower() == name:lower() or (p.name or ""):lower() == name:lower()) then
                    return p.speciesID, p.petID
                end
            end
        end)
        register("GetOwnedPetIDs", function()
            local ids = {}
            for _, p in ipairs(rows()) do if p.petID then ids[#ids + 1] = p.petID end end
            return ids
        end)
        local function counts(id)
            local p = bySpecies(id)
            if not p then return 0, 0 end
            local n = 0
            for _, row in ipairs(rows()) do if row.petID and row.speciesID == id then n = n + 1 end end
            return n, p.maxAllowed or (p.unique and 1 or 3)
        end
        register("GetNumCollectedInfo", counts)
        register("GetNumPetsInJournal", function(creature)
            local p = lookup("creatureID", creature)
            local count, max = counts(p and p.speciesID)
            return max, count
        end)
        register("GetOwnedBattlePetString", function(id)
            local n, max = counts(id)
            if n > 0 then return _G.ITEM_PET_KNOWN:format(n, max) end
        end)
        register("GetBattlePetLink", function(id) local p = byID(id); if p then return p.link end end)
        register("GetNonBattlePetLinkByIndex", function(index)
            local p = indexed(index)
            if p and p.canBattle == false then return p.link end
        end)
        local function displays(id)
            local p = bySpecies(id) or {}
            return p.displays or (p.displayID and { { displayID = p.displayID, probability = 1 } } or {})
        end
        register("GetNumDisplays", function(id) return #displays(id) end)
        register("PetUsesRandomDisplay", function(id) return #displays(id) > 1 end)
        register("GetDisplayIDByIndex", function(id, index) return (displays(id)[index] or {}).displayID end)
        register("GetDisplayProbabilityByIndex", function(id, index) return (displays(id)[index] or {}).probability end)
        local function writable() return journal().unlocked ~= false and not journal().readOnly end
        local function editable(p) return p and writable() and not p.isRevoked and not p.lockedForConvert end
        register("IsJournalUnlocked", function() return journal().unlocked ~= false end)
        register("IsJournalReadOnly", function() return journal().readOnly == true end)
        register("IsFindBattleEnabled", function() return writable() and journal().findBattleEnabled == true end)
        for name, key in pairs({ PetIsFavorite = "isFavorite", PetIsRevoked = "isRevoked", PetIsLockedForConvert = "lockedForConvert",
            PetCanBeReleased = "canRelease", PetIsTradable = "tradable", PetNeedsFanfare = "needsFanfare" }) do
            register(name, function(id) return (byID(id) or {})[key] == true end)
        end
        register("PetIsCapturable", function(id) return (bySpecies(id) or {}).isWild == true end)
        register("SetFavorite", function(id, on)
            local p = byID(id)
            local value = on == 1 or on == true
            if editable(p) or (p and not value and writable()) then p.isFavorite = value; update() end
        end)
        register("HasFavoritePets", function() return lookup("isFavorite", true) ~= nil end)
        register("SetCustomName", function(id, name)
            local p = byID(id)
            if editable(p) then p.customName = name ~= "" and name or nil; update() end
        end)
        register("GetNumPetsNeedingFanfare", function()
            local n = 0
            for _, p in ipairs(rows()) do if p.petID and p.needsFanfare then n = n + 1 end end
            return n
        end)
        register("ClearFanfare", function(id) local p = byID(id); if p then p.needsFanfare = false end end)
        register("ClearRecentFanfares", function() for _, p in ipairs(rows()) do p.needsFanfare = false end end)

        -- Blizzard_PetCollection fills two caller-owned arrays or reads both returns.
        local function abilities(id) return (bySpecies(id) or {}).abilities or {} end
        register("GetPetAbilityList", function(id, ids, levels)
            ids, levels = ids or {}, levels or {}
            for i = #ids, 1, -1 do ids[i] = nil end
            for i = #levels, 1, -1 do levels[i] = nil end
            for i, a in ipairs(abilities(id)) do ids[i], levels[i] = a.abilityID, a.level end
            return ids, levels
        end)
        register("GetPetAbilityListTable", function(id)
            local list = {}
            for i, a in ipairs(abilities(id)) do list[i] = { abilityID = a.abilityID, level = a.level } end
            return list
        end)
        register("GetPetAbilityInfo", function(id)
            local a, speciesType = petAbility(id)
            if a then return a.name, a.icon, a.petType or speciesType end
        end)
        local function locked(i) return i < 1 or i > 3 or i % 1 ~= 0 or (journal().lockedSlots or {})[i] == true end
        local function slot(id)
            if id then for i, guid in pairs(journal().team or {}) do if id == guid then return i end end end
        end
        register("PetIsSlotted", function(id) return slot(id) ~= nil end)
        register("GetPetLoadOutInfo", function(i)
            local id = (journal().team or {})[i]
            local a = (byID(id) or {}).selected or {}
            return id, a[1] or 0, a[2] or 0, a[3] or 0, locked(i)
        end)
        register("SetPetLoadOutInfo", function(i, id)
            local p, from = byID(id), slot(id)
            if locked(i) or not editable(p) or p.canBattle == false or (from and locked(from)) then return end
            local j = journal()
            j.team = j.team or {}
            if from then j.team[from] = j.team[i] end
            j.team[i] = id
            update()
        end)
        register("SetAbility", function(i, index, id)
            local p = byID((journal().team or {})[i])
            if locked(i) or not editable(p) or index < 1 or index > 3 then return end
            for position, a in ipairs(abilities(p.speciesID)) do
                if a.abilityID == id and (position - 1) % 3 + 1 == index and (a.level or 1) <= (p.level or 1) then
                    p.selected = p.selected or {}
                    p.selected[index] = id
                    update()
                    return
                end
            end
        end)

        local function hurt(p) return p and p.health and p.maxHealth and p.health < p.maxHealth or false end
        register("PetIsHurt", function(id) return hurt(byID(id)) end)
        local function usable(p) return p and not p.isRevoked and not p.lockedForConvert and not p.wrongFaction and p.usable ~= false or false end
        register("PetIsUsable", function(id) return usable(byID(id)) end)
        local function summonInfo(id)
            local p, e = byID(id), _G.Enum.PetJournalError
            if not writable() then return false, e.JournalIsLocked, _G.PET_JOURNAL_PET_IS_LOCKED end
            if p and p.health == 0 then return false, e.PetIsDead, _G.PET_JOURNAL_PET_IS_DEAD end
            if p and p.wrongFaction then return false, e.InvalidFaction, _G.PET_JOURNAL_PET_IS_WRONG_FACTION end
            if not usable(p) or p.summonable == false then return false, e.NoValidRandomSummon, _G.PET_JOURNAL_NO_VALID_RANDOM end
            return true, e.None, ""
        end
        register("GetPetSummonInfo", summonInfo)
        register("PetIsSummonable", function(id) return (summonInfo(id)) end)
        local function summon(id)
            local j = journal()
            if id == j.summoned or (id and not summonInfo(id)) then return end
            j.summoned = id
            fire("UPDATE_SUMMONPETS_ACTION")
            companionChanged("CRITTER")
        end
        -- Both clients' DISMISSBATTLEPET handlers pass the current GUID back.
        register("SummonPetByGUID", function(id)
            if id == journal().summoned then summon(nil) else summon(id) end
        end)
        register("DismissSummonedPet", function(id) if journal().summoned == id then summon(nil) end end)
        register("GetSummonedPetGUID", function() return journal().summoned end)
        register("IsCurrentlySummoned", function(id) return id ~= nil and journal().summoned == id end)
        register("GetSummonRandomFavoritePetGUID", function() return journal().randomFavoriteGUID end)
        if client == "forever" then
            -- The retired companion call reports an error. Its exact payload needs a fixture.
            def("SummonRandomCritter", function()
                local failure = S.petJournal and S.petJournal.legacySummonError
                if failure then
                    fire("UI_ERROR_MESSAGE", failure.errorType, failure.message)
                elseif st.onDefault then
                    st.onDefault("SummonRandomCritter")
                end
            end)
        end
        register("SummonRandomPet", function(favorites)
            local options = {}
            for _, p in ipairs(rows()) do
                if p.petID and (not favorites or p.isFavorite) and summonInfo(p.petID) then options[#options + 1] = p.petID end
            end
            if #options > 0 then
                local j = journal()
                j.randomIndex = (j.randomIndex or 0) % #options + 1
                summon(options[j.randomIndex])
            end
        end)
        local function cooldown(c)
            if c then return c.start or 0, c.duration or 0, c.enable or 1 end
            return 0, 0, 1
        end
        register("GetPetCooldownByGUID", function(id) local p = byID(id); if p then return cooldown(p.cooldown) end end)
        register("GetSummonBattlePetCooldown", function() return cooldown(journal().cooldown) end)
        local function pickup(id)
            if id and C() and not C().cursor then C().cursor = { type = "battlepet", id = id }; fire("CURSOR_CHANGED", false, 1, 1) end
        end
        register("PickupPet", function(id) if byID(id) then pickup(id) end end)
        register("PickupSummonRandomPet", function() pickup(journal().randomFavoriteGUID) end)
        register("SetHoveredBattlePet", function(id) if byID(id) then journal().hovered = id end end)
        register("ClearHoveredBattlePet", function() journal().hovered = nil end)
        register("SpellTargetBattlePet", function(id) if byID(id) then journal().spellTarget = id end end)
        -- Preserve a species row when the final owned copy leaves the collection.
        local function remove(id, cage)
            local p, j = byID(id), journal()
            if not editable(p) or slot(id) or _G.C_PetBattles.IsInBattle() then return end
            if cage then
                if not p.tradable or hurt(p) then return end
                j.caged = j.caged or {}
                j.caged[#j.caged + 1] = copy(p)
            elseif not p.canRelease then return end
            if j.summoned == id then summon(nil) end
            if j.hovered == id then j.hovered = nil end
            if C() and C().cursor and C().cursor.type == "battlepet" and C().cursor.id == id then _G.ClearCursor() end
            if counts(p.speciesID) > 1 then
                for i, row in ipairs(rows()) do if row == p then table.remove(rows(), i); break end end
            else
                for _, k in ipairs({ "petID", "customName", "level", "xp", "maxXp", "isFavorite", "needsFanfare", "selected",
                    "health", "maxHealth", "quality", "power", "speed", "isRevoked", "link", "cooldown" }) do p[k] = nil end
            end
            fire("PET_JOURNAL_PET_DELETED", id)
            update()
        end
        register("CagePetByID", function(id) remove(id, true) end)
        register("ReleasePetByID", function(id) remove(id, false) end)

        def("C_PetJournal.GetPetInfoByPetID", function(id)
            local p = byID(id)
            if p then return p.speciesID, p.customName, p.level, p.xp, p.maxXp, p.displayID, p.isFavorite, species(p) end
        end)
        def("C_PetJournal.GetPetInfoBySpeciesID", function(id)
            local p = lookup("speciesID", id)
            if p then return p.name, p.icon, p.petType, p.creatureID, p.sourceText, p.description, p.isWild, p.canBattle, p.tradable,
                p.unique, p.obtainable, p.displayID, p.desiredScale end
        end)
        def("C_PetJournal.GetPetStats", function(id)
            local p = byID(id)
            if p then return p.health, p.maxHealth, p.power, p.speed, p.quality end
        end)
        def("C_PetJournal.GetPetTeamAverageLevel", function()
            local sum, n = 0, 0
            for _, id in pairs(S.petJournal and S.petJournal.team or {}) do
                local p = byID(id)
                if p and p.level then sum, n = sum + p.level, n + 1 end
            end
            if n > 0 then return sum / n end
        end)
    end
    -- Blizzard_WarmodeButtonTemplate.lua asks separately about activating and deactivating in this area.
    def("C_PvP.IsWarModeActive", function() return S.zonePvP ~= nil and S.zonePvP.warModeActive == true end)
    def("C_PvP.CanToggleWarModeInArea", function() return S.zonePvP ~= nil and S.zonePvP.canEnable == true end)
    def("C_PvP.CanToggleWarMode", function(toggle)
        local zone = S.zonePvP
        return zone ~= nil and zone[toggle and "canEnable" or "canDisable"] == true
    end)
    def("C_PvP.GetWarModeRewardBonus", function() return S.zonePvP and S.zonePvP.rewardBonus or 0 end)
    def("C_PvP.GetZonePVPInfo", function() local z = S.zonePvP; if z then return z.type, z.isFFA == true, z.faction end end)
    def("C_Minimap.GetNumTrackingTypes", function() return #S.tracking end)
    -- MinimapDocumentation, MinimapUtil and MinimapTracking_Dropdown.
    -- The UI indexes rows by position, settings by filter ID and pets by spell.
    do
        local function api(name, fn) def("C_Minimap." .. name, fn) end
        local function byFilter(id)
            for _, r in ipairs(S.tracking) do if r.filterID == id then return r end end
        end
        local function pets()
            for _, r in ipairs(S.tracking) do if r.spellID == 122026 then return r end end
        end
        api("GetTrackingInfo", function(i)
            local row = copy(S.tracking[tonumber(i)])
            if row then row.filterID, row.default = nil, nil end
            return row
        end)
        api("GetTrackingFilter", function(i)
            local row = S.tracking[tonumber(i)]
            if row then return { spellID = row.spellID or 0, filterID = row.filterID or 0 } end
        end)
        api("GetDefaultTrackingValue", function(id) return (byFilter(id) or {}).default == true end)
        api("SetTracking", function(i, on)
            local row = S.tracking[tonumber(i)]
            if row and (row.active == true) ~= (on == true) then
                row.active = on == true
                fire("MINIMAP_UPDATE_TRACKING")
            end
        end)
        api("ClearAllTracking", function()
            local changed = false
            for _, row in ipairs(S.tracking) do
                if row.active then row.active, changed = false, true end
            end
            if changed then fire("MINIMAP_UPDATE_TRACKING") end
        end)
        api("IsFilteredOut", function(id)
            local row = byFilter(id)
            return id ~= 0 and row ~= nil and not row.active
        end)
        api("IsTrackingAccountCompletedQuests", function()
            return (byFilter(_G.Enum.MinimapTrackingFilter.AccountCompletedQuests) or {}).active == true
        end)
        api("IsTrackingHiddenQuests", function()
            return (byFilter(_G.Enum.MinimapTrackingFilter.TrivialQuests) or {}).active == true
        end)
        api("CanTrackBattlePets", function() return pets() ~= nil end)
        api("IsTrackingBattlePets", function() return (pets() or {}).active == true end)
    end
    -- Blizzard_ToyBox uses item IDs. SecureTemplates also accepts a toy name.
    do
        local function toyUsable(id)
            local toy = S.toyBox[id]
            return _G.PlayerHasToy(id) and (not toy or toy.usable ~= false)
        end
        def("C_ToyBox.IsToyUsable", toyUsable)
        def("UseToy", function(id)
            if type(id) == "number" and toyUsable(id) then
                S.used[#S.used + 1] = { kind = "toy", id = id }
            end
        end)
        def("UseToyByName", function(name)
            if type(name) ~= "string" or name == "" then return end
            local id
            for candidate, toy in pairs(S.toyBox) do
                if type(candidate) == "number" and toy.name == name and toyUsable(candidate) and (not id or candidate < id) then
                    id = candidate
                end
            end
            if id then S.used[#S.used + 1] = { kind = "toy", id = id, name = name } end
        end)
    end
    -- An owned toy may be unusable. Starting a drag still transfers its ID.
    def("C_ToyBox.PickupToyBoxItem", function(id)
        if _G.PlayerHasToy(id) and not C().cursor then
            C().cursor = { type = "toy", id = id }
            fire("CURSOR_CHANGED")
        end
    end)
    function st.character.tooltip.SetToyByItemID(id)
        local t = S.toyBox[id]
        if t then return st.character.tooltip.item({ id = id, name = t.name, quality = t.quality, tooltip = t.tooltip }) end
        return st.character.tooltip.SetInventoryItemByID(id)
    end
    def("C_ToyBox.GetToyInfo", function(id) local t = S.toyBox[id]; if t then return id, t.name, t.icon or 134400, t.isFavorite == true, t.hasFanfare == true, t.quality or 1 end end)
    -- Blizzard_ToyBox and Blizzard_HeirloomCollection use separate, one-based
    -- filtered views. A search changes page contents, not ownership or progress.
    do
        local function toy(k, fn) def("C_ToyBox." .. k, fn) end
        local function heir(k, fn) def("C_Heirloom." .. k, fn) end
        local function item(id, row)
            return st.character.itemOf({ id = id, name = row.name, texture = row.texture or row.icon, quality = row.quality,
                link = row.link, equipLoc = row.equipLoc, bound = true })
        end
        local function catalog() return S.account.heirloomCatalog or {} end
        local function known(id) return (S.account.heirlooms or {})[id] == true end
        local function heirloom(id) return catalog()[id] or (known(id) and {} or nil) end
        local function toyFilters() return S.toyBox.filters or {} end
        local function heirFilters() return S.account.heirloomFilters or {} end
        local function validSource(i, allowed)
            return type(i) == "number" and i >= 1 and i % 1 == 0 and i <= _G.C_PetJournal.GetNumPetSources()
                and (not allowed or allowed[i] == true)
        end
        local function validToy(i) return validSource(i, S.toyBox.validSources) end
        local function validHeir(i) return validSource(i, S.account.heirloomSources) end
        heir("IsHeirloomSourceValid", validHeir)
        def("C_HeirloomInfo.IsHeirloomSourceValid", validHeir)
        def("C_ToyBoxInfo.IsToySourceValid", validToy)
        -- Filter menus use expansion + 1 and source indices from the pet journal.
        local function checked(f, field, i) return not (f[field] or {})[i] end
        local function all(f) return f.collected ~= false and f.uncollected ~= false end
        local function visible(f, r, owned)
            return f[owned and "collected" or "uncollected"] ~= false and checked(f, "sources", r.source)
                and (r.name or ""):lower():find((f.search or ""):lower(), 1, true) ~= nil
        end
        -- Build each indexed view once per scan, even when the caller reads every row.
        local toyView, heirView
        local function filters(isToy)
            local get, api = isToy and toyFilters or heirFilters, isToy and toy or heir
            local prefix = isToy and "C_ToyBoxInfo." or "C_HeirloomInfo."
            local event = isToy and "TOYS_UPDATED" or "HEIRLOOMS_UPDATED"
            local function save(f)
                if isToy then S.toyBox.filters, toyView = f, nil else S.account.heirloomFilters, heirView = f, nil end
                fire(event)
            end
            local function toggle(name, field)
                api("Get" .. name, function() return get()[field] ~= false end)
                api("Set" .. name, function(on)
                    local f = get()
                    if (f[field] ~= false) ~= on then f[field] = on; save(f) end
                end)
            end
            toggle(isToy and "CollectedShown" or "CollectedHeirloomFilter", "collected")
            toggle(isToy and "UncollectedShown" or "UncollectedHeirloomFilter", "uncollected")
            if isToy then toggle("UnusableShown", "unusable") end
            api(isToy and "SetFilterString" or "SetSearch", function(text)
                local f = get()
                if (f.search or "") ~= (text or "") then f.search = text; save(f) end
            end)
            local function group(field, getter, setter, setAll)
                local function valid(i)
                    if field == "expansions" then return type(i) == "number" and i % 1 == 0 and i >= 1 and i <= _G.GetNumExpansions() end
                    return (isToy and validToy or validHeir)(i)
                end
                api(getter, function(i) return valid(i) and checked(get(), field, i) end)
                api(setter, function(i, on)
                    local f = get()
                    if not valid(i) or checked(f, field, i) == on then return end
                    f[field] = f[field] or {}
                    f[field][i] = not on or nil
                    save(f)
                end)
                def(setAll, function(on)
                    local f = get()
                    f[field] = {}
                    if not on then
                        local n = field == "expansions" and _G.GetNumExpansions() or _G.C_PetJournal.GetNumPetSources()
                        for i = 1, n do if valid(i) then f[field][i] = true end end
                    end
                    save(f)
                end)
            end
            if isToy then
                group("sources", "IsSourceTypeFilterChecked", "SetSourceTypeFilter", "C_ToyBox.SetAllSourceTypeFilters")
                group("expansions", "IsExpansionTypeFilterChecked", "SetExpansionTypeFilter", "C_ToyBox.SetAllExpansionTypeFilters")
            else
                group("sources", "GetHeirloomSourceFilter", "SetHeirloomSourceFilter", prefix .. "SetAllSourceFilters")
                api("SetClassAndSpecFilters", function(class, spec)
                    local f = get()
                    f.classID, f.specID = class, spec
                    save(f)
                end)
                api("GetClassAndSpecFilters", function() return get().classID or 0, get().specID or 0 end)
                def(prefix .. "AreAllCollectionFiltersChecked", function() return all(get()) end)
                def(prefix .. "AreAllSourceFiltersChecked", function() return not next(get().sources or {}) end)
                def(prefix .. "SetAllCollectionFilters", function(on)
                    local f = get()
                    f.collected, f.uncollected = on, on
                    save(f)
                end)
            end
            def(prefix .. "IsUsingDefaultFilters", function()
                local f = get()
                return all(f) and f.unusable ~= false and not next(f.sources or {}) and not next(f.expansions or {})
                    and (f.classID or 0) == 0 and (f.specID or 0) == 0
            end)
            def(prefix .. "SetDefaultFilters", function() save({ search = get().search }) end)
        end
        filters(true)
        filters(false)
        def("GetNumExpansions", function()
            local n = 0
            while st.surface.game.strings["EXPANSION_NAME" .. n] do n = n + 1 end
            return n
        end)
        local function toys()
            local ownedSet = C().player.toys
            if toyView and toyView.box == S.toyBox and toyView.owned == ownedSet then return unpack(toyView) end
            local ids, count, displayed, learned = {}, 0, 0, 0
            local f = toyFilters()
            for id, r in pairs(S.toyBox) do
                if type(id) == "number" then
                    local owned = _G.PlayerHasToy(id)
                    count = count + 1
                    if owned or not r.hideUntilLearned then
                        displayed = displayed + 1
                        if owned then learned = learned + 1 end
                        if visible(f, r, owned) and checked(f, "expansions", (r.expansion or 0) + 1)
                            and (f.unusable ~= false or r.usable ~= false) then ids[#ids + 1] = id end
                    end
                end
            end
            table.sort(ids, function(a, b)
                local x, y = S.toyBox[a], S.toyBox[b]
                if (x.isFavorite == true) ~= (y.isFavorite == true) then return x.isFavorite == true end
                if (x.order or 0) ~= (y.order or 0) then return (x.order or 0) < (y.order or 0) end
                return a < b
            end)
            toyView = { ids, count, displayed, learned, box = S.toyBox, owned = ownedSet }
            return ids, count, displayed, learned
        end
        toy("GetNumToys", function() return (select(2, toys())) end)
        toy("GetNumTotalDisplayedToys", function() return (select(3, toys())) end)
        toy("GetNumLearnedDisplayedToys", function() return select(4, toys()) end)
        toy("GetNumFilteredToys", function() return #toys() end)
        toy("GetToyFromIndex", function(i) return toys()[i] end)
        toy("GetToyLink", function(id) local t = S.toyBox[id]; if t then return item(id, t).link end end)
        toy("ForceToyRefilter", function() toyView = nil; fire("TOYS_UPDATED") end)
        toy("GetIsFavorite", function(id) return (S.toyBox[id] or {}).isFavorite == true end)
        toy("HasFavorites", function()
            for id, t in pairs(S.toyBox) do if type(id) == "number" and t.isFavorite then return true end end
            return false
        end)
        toy("SetIsFavorite", function(id, on)
            local t = S.toyBox[id]
            if t and _G.PlayerHasToy(id) and (t.isFavorite == true) ~= on then
                t.isFavorite, toyView = on, nil
                fire("TOYS_UPDATED", id, false, t.hasFanfare == true)
            end
        end)
        def("C_ToyBoxInfo.HasAnyToy", function()
            for _, owned in pairs(C().player.toys or {}) do if owned then return true end end
            return false
        end)
        def("C_ToyBoxInfo.NeedsFanfare", function(id) return (S.toyBox[id] or {}).hasFanfare == true end)
        def("C_ToyBoxInfo.ClearFanfare", function(id)
            local t = S.toyBox[id]
            if t and t.hasFanfare then t.hasFanfare = false; fire("TOYS_UPDATED", id, false, false) end
        end)

        -- The legacy account.heirlooms map is an ownership set. Catalog rows
        -- supply journal metadata independently, including items not yet learned.
        local function heirlooms(filtered)
            if not heirView or heirView.account ~= S.account then heirView = { account = S.account } end
            if heirView[filtered] then return unpack(heirView[filtered]) end
            local ids, learned, f = {}, 0, heirFilters()
            local function include(id, r)
                local owned = known(id)
                if owned then learned = learned + 1 end
                if not filtered or ((owned or not r.hideUntilLearned) and visible(f, r, owned)
                    and (not r.classID or (f.classID or 0) == 0 or r.classID == f.classID)
                    and (not r.specID or (f.specID or 0) == 0 or r.specID == f.specID)) then ids[#ids + 1] = id end
            end
            for id, r in pairs(catalog()) do include(id, r) end
            for id, owned in pairs(S.account.heirlooms or {}) do if owned and not catalog()[id] then include(id, {}) end end
            table.sort(ids)
            heirView[filtered] = { ids, learned }
            return ids, learned
        end
        heir("GetHeirloomItemIDs", function() return copy((heirlooms(false))) end)
        heir("GetNumHeirlooms", function() return #heirlooms(false) end)
        heir("GetNumKnownHeirlooms", function() return select(2, heirlooms(false)) end)
        heir("GetNumDisplayedHeirlooms", function() return #heirlooms(true) end)
        heir("GetHeirloomItemIDFromDisplayedIndex", function(i) return heirlooms(true)[i] end)
        heir("IsItemHeirloom", function(id) return heirloom(id) ~= nil end)
        heir("GetHeirloomLink", function(id) local r = heirloom(id); if r then return item(id, r).link end end)
        heir("GetHeirloomInfo", function(id)
            local r = heirloom(id)
            if not r then return end
            local name = r.name or item(id, r).name
            local filtered = not name:lower():find((heirFilters().search or ""):lower(), 1, true)
            return name, r.equipLoc, r.isPvP == true, r.texture, r.upgradeLevel or 0, r.source, filtered,
                r.effectiveLevel, r.minLevel, r.maxLevel
        end)
        heir("GetHeirloomMaxUpgradeLevel", function(id) local r = heirloom(id); if r then return r.maxUpgradeLevel or 0 end end)
        heir("ShouldShowHeirloomHelp", function() return S.account.showHeirloomHelp == true end)
        def("C_HeirloomInfo.HeirloomsAvailable", function() return S.account.heirloomsAvailable ~= false end)
        heir("IsPendingHeirloomUpgrade", function() return type(S.account.pendingHeirloomUpgrade) == "table" end)
        local function canUpgrade(id)
            local r = catalog()[id]
            return known(id) and r ~= nil and (S.account.pendingHeirloomUpgrade or {})[id] == true
                and (r.upgradeLevel or 0) < (r.maxUpgradeLevel or 0)
        end
        heir("CanHeirloomUpgradeFromPending", canUpgrade)
        heir("UpgradeHeirloom", function(id)
            if not canUpgrade(id) then return end
            local r = catalog()[id]
            r.upgradeLevel = (r.upgradeLevel or 0) + 1
            for k, v in pairs((r.upgrades or {})[r.upgradeLevel] or {}) do r[k] = copy(v) end
            S.account.pendingHeirloomUpgrade, heirView = nil, nil
            fire("HEIRLOOM_UPGRADE_TARGETING_CHANGED", false)
            fire("HEIRLOOMS_UPDATED", id, "UPGRADE", false)
        end)
        heir("CreateHeirloom", function(id)
            if not known(id) or S.account.heirloomsAvailable == false then return end
            for bag = 0, 4 do
                local b = C().bags[bag]
                if b and (b.bagType or 0) == 0 then
                    for i = 1, b.size do
                        if not b.slots[i] then
                            b.slots[i] = item(id, heirloom(id))
                            fire("BAG_UPDATE", bag)
                            fire("BAG_UPDATE_DELAYED")
                            return
                        end
                    end
                end
            end
        end)
    end
    -- Forever 1.60.1.71346 reports true in game. EventUtil checks this before PLAYER_LOGIN.
    def("C_CVar.AreCVarsLoaded", function() return st.cvarsLoaded end)
    -- The experimental settings popup resets only test CVars. The fixture
    -- explicitly names those variables because the census does not mark them.
    area("testCVars", nil, {})
    local setTestCVars = capi.areas.testCVars
    capi.areas.testCVars = function(v)
        if v ~= false then
            checkedList(v, function(name) return type(name) == "string" and name ~= "" end,
                "testCVars needs a list of CVar names or false")
        end
        return setTestCVars(v)
    end
    def("C_CVar.ResetTestCVars", function()
        for _, name in ipairs(S.testCVars) do
            local default = _G.C_CVar.GetCVarDefault(name)
            -- Temporary input-mode overrides need not match the saved value.
            local saved = st.cvars[name:lower()]
            if default ~= nil and saved ~= nil and saved ~= default then _G.C_CVar.SetCVar(name, default) end
        end
    end)
    -- Wiki: a bit field CVar holds one flag per bit, index 1 is the lowest. Measured by CTProbe (Era 1.15.9.71313, Forever 1.60.1.71309, gap C4): the
    -- bit field CVar closedInfoFrames answers false for the indexes 0, 1, 2, 3, 32 and 33 while its value is empty (Era) or no number; gxVSync, which is no bit
    -- field, and a name that is no CVar answer nothing.
    local BITFIELD = { closedinfoframes = true, closedinfoframesaccountwide = true }
    -- Blizzard_SharedXMLBase/CvarUtil.lua: version byte, then six low bits
    -- per byte with 0x40 padding. Byte positions 2..255 hold the payload.
    local function packedPosition(raw, index)
        if type(raw) ~= "string" or raw:byte(1) ~= 2 then return end
        if index < 1 or index > 254 * 6 or index % 1 ~= 0 then return false end
        return 2 + math.floor((index - 1) / 6), 2 ^ ((index - 1) % 6)
    end
    def("C_CVar.GetCVarBitfield", function(name, index)
        local f = global("GetCVar")
        index = tonumber(index)
        if not index then return end
        local raw = f and f(name)
        local pos, mask = packedPosition(raw, index)
        if pos ~= nil then return pos and math.floor((raw:byte(pos) or 0) / mask) % 2 == 1 end
        local v = tonumber(raw)
        if not v and type(name) == "string" and BITFIELD[name:lower()] then v = 0 end
        if not v then return end
        return math.floor(v / 2 ^ (index - 1)) % 2 == 1
    end)
    def("C_CVar.SetCVarBitfield", function(name, index, value)
        local get, set = global("GetCVar"), global("SetCVar")
        index = tonumber(index)
        if not set or not index then return false end
        local raw = get and get(name)
        -- A fresh tutorial field has no payload. Start a packed field on
        -- its first set bit, keeping an untouched empty value on a clear.
        if raw == "" and type(name) == "string" and BITFIELD[name:lower()] then raw = string.char(2) end
        local pos, mask = packedPosition(raw, index)
        if pos == false then return false end
        if pos then
            local byte = raw:byte(pos) or 64
            local on = math.floor(byte / mask) % 2 == 1
            if on == not not value then return true end
            local prefix = raw:sub(1, pos - 1) .. string.rep("@", math.max(0, pos - 1 - #raw))
            local changed = prefix .. string.char(byte + (value and mask or -mask)) .. raw:sub(pos + 1)
            set(name, (changed:gsub("@+$", "")))
            return true
        end
        local v = tonumber(raw)
        if not v then return false end
        local bit = 2 ^ (index - 1)
        local on = math.floor(v / bit) % 2 == 1
        if on ~= (value and true or false) then v = v + (value and bit or -bit) end
        set(name, tostring(v))
        return true
    end)
    -- The harness clock is UTC. time(table) uses the host timezone, so count days
    -- from the epoch before converting back with the same UTC reader as the clock.
    do
        local function yearDays(y)
            y = y - 1
            return 365 * y + math.floor(y / 4) - math.floor(y / 100) + math.floor(y / 400)
        end
        local function month(y, m, offset)
            local index = m - 1 + (offset or 0)
            return y + math.floor(index / 12), index % 12 + 1
        end
        local function monthDays(y, m)
            if m == 2 then return yearDays(y + 1) - yearDays(y) == 366 and 29 or 28 end
            return (m == 4 or m == 6 or m == 9 or m == 11) and 30 or 31
        end
        local function epoch(t)
            local days = yearDays(t.year) - yearDays(1970) + (t.monthDay or t.day) - 1
            for m = 1, t.month - 1 do days = days + monthDays(t.year, m) end
            return days * 86400 + (t.hour or 0) * 3600 + (t.minute or 0) * 60
        end
        local date = env.calendarAt
        def("C_DateAndTime.GetCalendarTimeFromEpoch", date)
        def("C_DateAndTime.AdjustTimeByDays", function(t, days) return date(epoch(t) + days * 86400) end)
        def("C_DateAndTime.AdjustTimeByMinutes", function(t, minutes) return date(epoch(t) + minutes * 60) end)
        def("C_DateAndTime.AdjustTimeByMonths", function(t, offset)
            local y, m = month(t.year, t.month, offset)
            return date(epoch({ year = y, month = m, monthDay = math.min(t.monthDay or t.day, monthDays(y, m)),
                hour = t.hour, minute = t.minute }))
        end)
        def("C_DateAndTime.CompareCalendarTime", function(lhs, rhs)
            local diff = epoch(rhs) - epoch(lhs)
            return diff == 0 and 0 or (diff > 0 and 1 or -1)
        end)
        -- CalendarFrame_OffsetMonth moves from the displayed month, not today's month.
        area("calendar", nil, {})
        local function displayed(offset)
            local t = S.calendar
            if not t.year then t = date(_G.GetServerTime()) end
            return month(t.year, t.month, offset)
        end
        def("C_Calendar.SetAbsMonth", function(m, y) S.calendar.year, S.calendar.month = y, m end)
        def("C_Calendar.SetMonth", function(offset) S.calendar.year, S.calendar.month = displayed(offset) end)
        def("C_Calendar.GetMonthInfo", function(offset)
            local y, m = displayed(offset)
            local first = epoch({ year = y, month = m, monthDay = 1 })
            return { year = y, month = m, numDays = monthDays(y, m), firstWeekday = date(first).weekday }
        end)
        local function events(offset, day)
            local y, m = displayed(offset)
            if day < 1 or day > monthDays(y, m) then return {} end
            return (S.calendar.days or {})[("%04d-%02d-%02d"):format(y, m, day)] or {}
        end
        def("C_Calendar.GetNumDayEvents", function(offset, day) return #events(offset, day) end)
        for name, key in pairs({ GetDayEvent = "event", GetHolidayInfo = "holiday", GetRaidInfo = "raid" }) do
            def("C_Calendar." .. name, function(offset, day, index)
                local row = events(offset, day)[index]
                if row and row[key] then return copy(row[key]) end
            end)
        end
        def("C_Calendar.OpenCalendar", function()
            for _, e in ipairs(S.queue) do if e[1] == "CALENDAR_UPDATE_EVENT_LIST" then return end end
            fire("CALENDAR_UPDATE_EVENT_LIST")
        end)
        -- CalendarDocumentation / Blizzard_Calendar Classic. Selection follows the row across
        -- month changes. Only UpdateEvent publishes draft settings. Invite replies apply immediately.
        local function cal(name, fn) def("C_Calendar." .. name, fn) end
        local function rows(calendar)
            local list = {}
            for key, day in pairs((calendar or S.calendar).days or {}) do
                local y, m, n = key:match("^(%d+)%-(%d+)%-(%d+)$")
                for i, r in ipairs(day) do
                    if r.event then
                        local t = r.event.startTime or { year = tonumber(y), month = tonumber(m), monthDay = tonumber(n) }
                        list[#list + 1] = { row = r, day = day, i = i, time = t, key = key }
                    end
                end
            end
            table.sort(list, function(a, b) return a.key < b.key or a.key == b.key and a.i < b.i end)
            return list
        end
        local function index(x)
            if not x then return end
            local y, m = displayed()
            return { offsetMonths = 12 * (x.time.year - y) + x.time.month - m, monthDay = x.time.monthDay, eventIndex = x.i }
        end
        local function find(r)
            if r then for _, x in ipairs(rows()) do if x.row == r then return x end end end
        end
        local function open() return S.calendar.open end
        local function selected() return S.calendar.context end
        local function pending(r)
            if not r then return false end
            if r.info and r.info.hasPendingInvite ~= nil then return r.info.hasPendingInvite end
            return r.event.inviteStatus == 0 and r.event.modStatus ~= "CREATOR"
        end
        local function editable(r)
            if not r then return false end
            if r.canEdit ~= nil then return r.canEdit end
            return r.event.modStatus == "CREATOR" or r.event.modStatus == "MODERATOR"
        end
        local function removable(r)
            return r ~= nil and (r.canRemove == true or r.canRemove == nil and r.event.modStatus == "CREATOR")
        end
        local function draft() return S.calendar.draft end
        local function details(r, t)
            local info = copy(r.info or {})
            for _, k in ipairs({ "title", "eventType", "calendarType", "inviteStatus", "inviteType", "isLocked" }) do
                if info[k] == nil then info[k] = r.event[k] end
            end
            info.time = info.time or copy(t)
            info.hasPendingInvite = pending(r)
            return info
        end
        local function selectRow(r, t)
            local c = S.calendar
            c.open, c.selectedInvite, c.changed = r, nil, false
            c.draft, c.club = r and details(r, t), r and r.event.clubID
        end
        cal("OpenEvent", function(offset, day, i)
            local r = events(offset, day)[i]
            if not r or not r.event then return false end
            selectRow(r, find(r).time)
            fire("CALENDAR_OPEN_EVENT", r.event.calendarType)
            return true
        end)
        cal("CloseEvent", function() selectRow(nil) end)
        cal("GetEventIndex", function() return index(find(open())) end)
        cal("GetEventIndexInfo", function(id, offset, day)
            for _, x in ipairs(rows()) do
                local loc = index(x)
                if x.row.event.eventID == id and (not day or loc.monthDay == day) and (not offset or loc.offsetMonths == offset) then return loc end
            end
        end)
        cal("ContextMenuSelectEvent", function(o, n, i) S.calendar.context = events(o, n)[i] end)
        cal("ContextMenuGetEventIndex", function() return index(find(selected())) end)
        cal("ContextMenuEventGetCalendarType", function() if selected() then return selected().event.calendarType end end)
        cal("ContextMenuEventCanEdit", function(o, n, i) return editable(events(o, n)[i]) end)
        cal("ContextMenuEventCanRemove", function(o, n, i) return removable(events(o, n)[i]) end)
        cal("ContextMenuEventCanComplain", function(o, n, i) local r = events(o, n)[i]; return r ~= nil and r.canComplain == true end)
        cal("IsEventOpen", function() return open() ~= nil end)
        cal("IsActionPending", function() return S.calendar.actionPending == true end)
        cal("AreNamesReady", function() return S.calendar.namesReady ~= false end)
        cal("GetEventInfo", function() return copy(draft()) end)
        cal("EventCanEdit", function() return editable(open()) end)
        cal("EventGetCalendarType", function() return draft() and draft().calendarType end)
        cal("EventHaveSettingsChanged", function() return S.calendar.changed == true end)
        cal("EventGetClubId", function() return S.calendar.club end)
        cal("GetNextClubId", function() return S.calendar.nextClubId end)
        cal("SetNextClubId", function(id) S.calendar.nextClubId = id end)
        cal("EventSetClubId", function(id)
            if editable(open()) and S.calendar.club ~= id then S.calendar.club, S.calendar.changed = id, true end
        end)
        for name, kind in pairs({ Player = "PLAYER", GuildAnnouncement = "GUILD_ANNOUNCEMENT", GuildSignUp = "GUILD_EVENT", CommunitySignUp = "COMMUNITY_EVENT" }) do
            cal("Create" .. name .. "Event", function()
                selectRow({ event = { calendarType = kind, modStatus = "CREATOR", eventType = 4, title = "",
                    inviteType = (kind == "GUILD_EVENT" or kind == "COMMUNITY_EVENT") and 1 or 0 },
                    info = { creator = _G.UnitName("player"), description = "", isLocked = false, isAutoApprove = false } }, date(_G.GetServerTime()))
            end)
        end
        local function change(key, v)
            if editable(open()) and draft()[key] ~= v then draft()[key], S.calendar.changed = v, true end
        end
        for name, key in pairs({ Type = "eventType", TextureID = "textureIndex", Description = "description", Title = "title" }) do
            cal("EventSet" .. name, function(v) change(key, v) end)
        end
        for name, key in pairs({ Locked = "isLocked", AutoApprove = "isAutoApprove" }) do
            cal("EventSet" .. name, function() change(key, true) end)
            cal("EventClear" .. name, function() change(key, false) end)
        end
        cal("EventSetDate", function(m, n, y)
            if not draft() or m < 1 or m > 12 or n < 1 or n > monthDays(y, m) then return end
            local t = copy(draft().time)
            t.year, t.month, t.monthDay = y, m, n
            if epoch(t) ~= epoch(draft().time) then change("time", date(epoch(t))) end
        end)
        cal("EventSetTime", function(h, m)
            if not draft() or h < 0 or h > 23 or m < 0 or m > 59 then return end
            local t = copy(draft().time)
            if h ~= t.hour or m ~= t.minute then t.hour, t.minute = h, m; change("time", t) end
        end)
        local function allowed(t)
            local c = S.calendar
            return (not c.minDate or epoch(t) >= epoch(c.minDate)) and (not c.maxCreateDate or epoch(t) <= epoch(c.maxCreateDate))
        end
        local function canAdd()
            return editable(open()) and not find(open()) and S.calendar.canAdd ~= false and not S.calendar.actionPending
                and draft().title:find("%S") ~= nil and allowed(draft().time)
        end
        cal("CanAddEvent", canAdd)
        local function publish(r, info, club, paste)
            local c, e, t = S.calendar, r.event, info.time
            local key = ("%04d-%02d-%02d"):format(t.year, t.month, t.monthDay)
            local old = find(r)
            if not old then
                for _, x in ipairs(rows()) do c.lastID = math.max(c.lastID or 0, tonumber(x.row.event.eventID) or 0) end
                c.lastID = (c.lastID or 0) + 1
                e.eventID = c.lastID
            end
            if not old or old.key ~= key then
                if old then table.remove(old.day, old.i) end
                c.days = c.days or {}
                c.days[key] = c.days[key] or {}
                table.insert(c.days[key], r)
            end
            r.info, e.startTime, e.clubID = copy(info), copy(t), club
            e.title, e.eventType, e.isLocked = info.title, info.eventType, info.isLocked
            local texture = ((c.textures or {})[info.eventType] or {})[info.textureIndex]
            if texture then e.iconTexture = texture.iconTexture end
            if not old then fire("CALENDAR_NEW_EVENT", paste) else fire("CALENDAR_UPDATE_EVENT") end
            fire("CALENDAR_UPDATE_EVENT_LIST")
            if not paste then selectRow(nil) end
        end
        cal("AddEvent", function()
            if canAdd() and (draft().calendarType ~= "COMMUNITY_EVENT" or S.calendar.club) then publish(open(), draft(), S.calendar.club, false) end
        end)
        cal("UpdateEvent", function()
            if editable(open()) and find(open()) and allowed(draft().time) then publish(open(), draft(), S.calendar.club, false) end
        end)
        cal("ContextMenuEventCopy", function() if editable(selected()) then S.calendar.clipboard = copy(selected()) end end)
        cal("ContextMenuEventClipboard", function() return S.calendar.clipboard ~= nil end)
        cal("ContextMenuEventPaste", function(offset, day)
            local r = copy(S.calendar.clipboard)
            local y, m = displayed(offset)
            if not r or day < 1 or day > monthDays(y, m) then return end
            local info = details(r, r.event.startTime or {})
            info.time.year, info.time.month, info.time.monthDay = y, m, day
            info.time = date(epoch(info.time))
            if allowed(info.time) then publish(r, info, r.event.clubID, true) end
        end)
        local function remove(r)
            local x = find(r)
            if not x then return end
            table.remove(x.day, x.i)
            if r == open() then selectRow(nil); fire("CALENDAR_CLOSE_EVENT") end
            if r == selected() then S.calendar.context = nil end
            fire("CALENDAR_UPDATE_EVENT_LIST")
        end
        cal("RemoveEvent", function() if removable(open()) then remove(open()) end end)
        cal("ContextMenuEventRemove", function() if removable(selected()) then remove(selected()) end end)
        cal("EventHasPendingInvite", function() return pending(open()) end)
        cal("GetNumPendingInvites", function()
            local n = 0
            for _, x in ipairs(rows()) do if pending(x.row) then n = n + 1 end end
            return n
        end)
        cal("GetFirstPendingInvite", function(o, n)
            for i, r in ipairs(events(o, n)) do if pending(r) then return i end end
        end)
        local function invites() return open() and open().invites or {} end
        local function canSend()
            return editable(open()) and draft().calendarType ~= "GUILD_ANNOUNCEMENT" and S.calendar.canSendInvite ~= false
                and not S.calendar.actionPending and (not draft().maxSize or draft().maxSize == 0 or #invites() < draft().maxSize)
        end
        cal("CanSendInvite", canSend)
        cal("GetNumInvites", function() return #invites() end)
        cal("EventGetInvite", function(i) return copy(invites()[i]) end)
        cal("EventGetInviteResponseTime", function(i) local r = invites()[i]; return r and copy(r.responseTime) end)
        cal("EventSelectInvite", function(i) S.calendar.selectedInvite = invites()[i] end)
        cal("EventGetSelectedInvite", function()
            for i, r in ipairs(invites()) do if S.calendar.selectedInvite == r then return i end end
        end)
        cal("EventGetStatusOptions", function(i)
            local r = invites()[i]
            return copy(r and (r.statusOptions or S.calendar.statusOptions) or {})
        end)
        local function invite(m)
            if not canSend() or not m.name or m.name == "" then return end
            for _, r in ipairs(invites()) do if r.name:lower() == m.name:lower() then return end end
            open().invites = open().invites or {}
            table.insert(invites(), { name = m.name, level = m.level, guid = m.guid, classFilename = m.classFilename or m.class,
                className = m.className, classID = m.classID, inviteStatus = 0, modStatus = "", inviteIsMine = false, type = 0 })
            fire("CALENDAR_UPDATE_INVITE_LIST", true)
        end
        cal("EventInvite", function(name) invite({ name = name }) end)
        local function mass(members, low, high, rank)
            for _, m in ipairs(members or {}) do
                local order = m.rankOrder or m.rankIndex
                if m.level and m.level >= low and m.level <= high and order and order <= rank then invite(m) end
            end
        end
        cal("MassInviteGuild", function(...) mass(C().guild and C().guild.members, ...) end)
        cal("MassInviteCommunity", function(id, ...) mass((S.calendar.communities or {})[id], ...) end)
        local function drop(i)
            local r = invites()[i]
            if editable(open()) and r and r.modStatus ~= "CREATOR" then
                table.remove(invites(), i)
                if S.calendar.selectedInvite == r then S.calendar.selectedInvite = nil end
                fire("CALENDAR_UPDATE_INVITE_LIST", true)
            end
        end
        cal("EventRemoveInvite", drop)
        cal("EventRemoveInviteByGuid", function(guid)
            for i, r in ipairs(invites()) do if guid and r.guid == guid then drop(i); return end end
        end)
        local function setInvite(i, key, value)
            local r = invites()[i]
            if editable(open()) and r and r.modStatus ~= "CREATOR" then
                r[key] = value
                fire("CALENDAR_UPDATE_INVITE_LIST", true)
            end
        end
        cal("EventSetModerator", function(i) setInvite(i, "modStatus", "MODERATOR") end)
        cal("EventClearModerator", function(i) setInvite(i, "modStatus", "") end)
        cal("EventSetInviteStatus", function(i, status) setInvite(i, "inviteStatus", status) end)
        cal("EventGetInviteSortCriterion", function() return S.calendar.criterion or "name", S.calendar.reverse == true end)
        cal("EventSortInvites", function(criterion, reverse)
            local field = ({ name = "name", class = "className", status = "inviteStatus" })[criterion]
            if not field then return end
            S.calendar.criterion, S.calendar.reverse = criterion, reverse
            table.sort(invites(), function(a, b)
                if reverse then a, b = b, a end
                local x, y = a[field], b[field]
                if x and y and x ~= y then return x < y end
                return a.name < b.name
            end)
            fire("CALENDAR_UPDATE_INVITE_LIST", true)
        end)
        local function respond(r, status)
            if not r or r.event.isLocked or r.event.modStatus == "CREATOR" then return end
            if status == 6 and r.event.inviteType ~= 1 then return end
            if status ~= 6 and not pending(r) and not r.event.inviteStatus then return end
            r.event.inviteStatus = status
            if r.info then r.info.inviteStatus, r.info.hasPendingInvite = status, false end
            if r == open() then draft().inviteStatus, draft().hasPendingInvite = status, false end
            for _, m in ipairs(r.invites or {}) do
                if m.inviteIsMine then m.inviteStatus, m.responseTime = status, date(_G.GetServerTime()) end
            end
            fire("CALENDAR_UPDATE_PENDING_INVITES")
            fire("CALENDAR_UPDATE_EVENT_LIST")
            if r == open() then fire("CALENDAR_UPDATE_EVENT"); fire("CALENDAR_UPDATE_INVITE_LIST", true) end
        end
        for name, status in pairs({ Available = 1, Decline = 2, Tentative = 8, SignUp = 6 }) do
            cal("Event" .. name, function() respond(open(), status) end)
            cal("ContextMenu" .. (name == "SignUp" and "Event" or "Invite") .. name, function() respond(selected(), status) end)
        end
        cal("ContextMenuInviteRemove", function()
            local r = selected()
            if r and r.event.inviteStatus and r.event.modStatus ~= "CREATOR" then remove(r); fire("CALENDAR_UPDATE_PENDING_INVITES") end
        end)
        local function guild(calendar)
            local out = {}
            for _, x in ipairs(rows(calendar)) do
                local kind = x.row.event.calendarType
                if kind == "GUILD_EVENT" or kind == "GUILD_ANNOUNCEMENT" then out[#out + 1] = x end
            end
            return out
        end
        -- GuildNews reads the guild subset independently of the calendar button.
        -- Compare the event and its position, never unrelated rows in x.day.
        local setCalendar = capi.areas.calendar
        capi.areas.calendar = function(v)
            assert(v == false or type(v) == "table", "calendar needs a table or false")
            local before, after = guild(), guild(v or {})
            local result = setCalendar(v)
            for i = 1, math.max(#before, #after) do
                local a, b = before[i], after[i]
                if not a or not b or a.key ~= b.key or a.i ~= b.i or not sameValue(a.row.event, b.row.event) then
                    return { { "CALENDAR_UPDATE_GUILD_EVENTS", n = 1 } }
                end
            end
            return result
        end
        cal("GetNumGuildEvents", function() return #guild() end)
        cal("GetGuildEventSelectionInfo", function(i) return index(guild()[i]) end)
        cal("GetGuildEventInfo", function(i)
            local x = guild()[i]
            if not x then return end
            local e, t = x.row.event, date(epoch(x.time))
            return { eventID = e.eventID, year = t.year, month = t.month, monthDay = t.monthDay, weekday = t.weekday,
                hour = t.hour, minute = t.minute, eventType = e.eventType, title = e.title, calendarType = e.calendarType,
                texture = e.iconTexture, inviteStatus = e.inviteStatus, clubID = e.clubID }
        end)
        cal("GetClubCalendarEvents", function(id, start, finish)
            local out = {}
            for _, x in ipairs(rows()) do
                if x.row.event.clubID == id and epoch(x.time) >= epoch(start) and epoch(x.time) <= epoch(finish) then
                    out[#out + 1] = copy(x.row.event)
                end
            end
            return out
        end)
        cal("GetDefaultGuildFilter", function() return copy(S.calendar.guildFilter) end)
        cal("GetMinDate", function() return copy(S.calendar.minDate) end)
        cal("GetMaxCreateDate", function() return copy(S.calendar.maxCreateDate) end)
        cal("EventGetTextures", function(kind) return copy((S.calendar.textures or {})[kind] or {}) end)
        local function types()
            if S.calendar.types then return copy(S.calendar.types) end
            local out = {}
            for i, key in ipairs({ "RAID", "DUNGEON", "PVP", "MEETING", "OTHER" }) do
                out[i] = { displayString = _G["CALENDAR_TYPE_" .. key] or key, eventType = i - 1 }
            end
            return out
        end
        cal("EventGetTypesDisplayOrdered", types)
        cal("EventGetTypes", function()
            local out = {}
            for _, t in ipairs(types()) do out[t.eventType + 1] = t.displayString end
            return out
        end)
        -- Weekly reset defaults to Tuesday at the daily boundary. Sunday = 1.
        local function weekStart(t)
            local hour = S.flags.weeklyResetHour
            local daily = hour and (t - t % 86400 + hour * 3600)
                or (t + _G.C_DateAndTime.GetSecondsUntilDailyReset() - 86400)
            if daily > t then daily = daily - 86400 end
            return daily - (date(daily).weekday - (S.flags.weeklyResetDay or 3)) % 7 * 86400
        end
        def("C_DateAndTime.GetWeeklyResetStartTime", function() return weekStart(_G.GetServerTime()) end)
        def("C_DateAndTime.GetSecondsUntilWeeklyReset", function()
            local t = _G.GetServerTime()
            return weekStart(t) + 604800 - t
        end)
        if client == "forever" then
            -- Diel.lua uses the query on startup and the event's value on transition.
            local gameClockIsDay = global("C_DateAndTime.IsDayTime")
            local function isDay()
                if S.dielCycle ~= nil then return S.dielCycle end
                return gameClockIsDay()
            end
            capi.areas.dielCycle = function(value)
                if type(value) ~= "boolean" then error("dielCycle needs a boolean", 0) end
                local before = isDay()
                S.dielCycle = value
                if before ~= value then return { { "DIEL_CYCLE_CHANGED", value, n = 2 } } end
                return {}
            end
            def("C_DateAndTime.IsDayTime", isDay)

            -- WeatherScriptDocumentation leaves idle intensity unmeasured.
            capi.areas.weather = function(value)
                if value == false then S.weather = nil; return {} end
                local kind = type(value) == "table" and value.type
                local types = _G.Enum.WeatherType
                if not nonnegativeInteger(kind) or kind < types.Clear or kind > types.Miscellaneous
                    or type(value.intensity) ~= "number" or not (math.abs(value.intensity) < math.huge) then
                    error("weather needs a WeatherType and finite intensity", 0)
                end
                local previous = S.weather
                if previous and previous.type == kind and previous.intensity == value.intensity then return {} end
                S.weather = { type = kind, intensity = value.intensity }
                return { { "WEATHER_CHANGED", n = 1 } }
            end
            def("C_Weather.GetCurrentWeather", function() return copy(S.weather) end)
        end
        -- ScenarioObjectiveTracker takes a variable number of timer IDs, then queries each one.
        S.worldTimers = {}
        capi.areas.worldTimers = function(v)
            local timers = copy(v or {})
            for id, t in pairs(timers) do
                if type(id) ~= "number" or type(t) ~= "table" or (t.elapsed ~= nil and type(t.elapsed) ~= "number") then
                    error("worldTimers needs numeric timer IDs and records with elapsed seconds", 0)
                end
                t.started = now()
            end
            local events = {}
            local function changes(before, after, event)
                local ids = {}
                for id in pairs(before) do if not after[id] then ids[#ids + 1] = id end end
                table.sort(ids)
                for _, id in ipairs(ids) do events[#events + 1] = { event, id, n = 2 } end
            end
            changes(S.worldTimers, timers, "WORLD_STATE_TIMER_STOP")
            changes(timers, S.worldTimers, "WORLD_STATE_TIMER_START")
            S.worldTimers = timers
            return events
        end
        def("GetWorldElapsedTimers", function()
            local ids = {}
            for id in pairs(S.worldTimers) do ids[#ids + 1] = id end
            table.sort(ids)
            return unpack(ids)
        end)
        def("GetWorldElapsedTime", function(id)
            local t = S.worldTimers[id]
            if t then return t.name, (t.elapsed or 0) + (t.paused and 0 or now() - t.started), t.type end
        end)
    end

    -- The daily reset comes once a day at S.flags.dailyResetHour (UTC, 15 by default; unmeasured, chosen (gap M2)).
    def("C_DateAndTime.GetSecondsUntilDailyReset", function()
        local f = global("GetServerTime")
        local t = f and f() or 0
        local reset = (S.flags.dailyResetHour or 15) * 3600
        local left = (reset - t % 86400) % 86400
        return left == 0 and 86400 or left
    end)
    -- Filters the aura against HELPFUL, HARMFUL, PLAYER and RAID; an aura that is not there is filtered out.
    def("C_UnitAuras.IsAuraFilteredOutByInstanceID", function(unit, id, filter)
        local get = global("C_UnitAuras.GetAuraDataByAuraInstanceID")
        local a = get and get(unit, id)
        if not a then return true end
        filter = tostring(filter or "")
        if filter:find("HELPFUL", 1, true) and a.isHelpful ~= true then return true end
        if filter:find("HARMFUL", 1, true) and a.isHarmful ~= true then return true end
        if filter:find("PLAYER", 1, true) and not (a.isFromPlayerOrPlayerPet == true or a.sourceUnit == "player" or a.sourceUnit == "pet") then return true end
        if filter:find("RAID", 1, true) and a.isRaid ~= true then return true end
        return false
    end)
    -- TransmogSetsDocumentation and Blizzard_TransmogShared: the primary
    -- appearanceID indexes source records. Additional sources can fill the slot.
    do
        local function api(name, fn) def("C_TransmogSets." .. name, fn) end
        local function sets() return S.transmog.sets or {} end
        local function slots(id) return (sets()[id] or {}).slots or {} end
        local function source(id) return (S.transmog.sources or {})[id] end
        local function appearance(row) return (S.transmog.appearances or {})[row.visualID] end
        local function keys(rows)
            local ids = {}
            for id in pairs(rows) do ids[#ids + 1] = id end
            table.sort(ids)
            return ids
        end
        local function partOwned(ids)
            for _, id in ipairs(ids) do
                local row = source(id)
                if row and (row.isCollected or (appearance(row) or {}).isCollected) then return true end
            end
            return false
        end
        local function collected(row)
            if row.collected ~= nil then return row.collected end
            if not next(row.slots or {}) then return false end
            for _, ids in pairs(row.slots) do if not partOwned(ids) then return false end end
            return true
        end
        local function base(id)
            local row = sets()[id]
            if row then return row.baseSetID or id end
        end
        api("GetBaseSetID", base)
        local function groupHas(id, field)
            for key, row in pairs(sets()) do if base(key) == id and field(row) then return true end end
            return false
        end
        local function complete(id) return groupHas(id, collected) end
        api("IsBaseSetCollected", complete)
        local function playerClass() return select(3, _G.UnitClass("player")) end
        local function classFilter() return S.transmog.setsClassFilter or playerClass() end
        local function allowed(row, class)
            return not class or class == 0 or not row.classMask or row.classMask == 0 or bit.band(row.classMask, bit.lshift(1, class - 1)) ~= 0
        end
        local function valid(row)
            if row.validForCharacter ~= nil then return row.validForCharacter end
            return allowed(row, playerClass()) and (not row.requiredFaction or row.requiredFaction == _G.UnitFactionGroup("player"))
        end
        local function info(id)
            local row = sets()[id]
            if not row then return end
            local data = { setID = id, collected = collected(row), favorite = row.favorite == true, validForCharacter = valid(row),
                classMask = row.classMask or 0, expansionID = row.expansionID or 0, patchID = row.patchID or 0, uiOrder = row.uiOrder or 0,
                hiddenUntilCollected = row.hiddenUntilCollected == true, limitedTimeSet = row.limitedTimeSet == true,
                grantAsPrecedingVariant = row.grantAsPrecedingVariant == true }
            data.name, data.baseSetID, data.description, data.label, data.requiredFaction = row.name, row.baseSetID, row.description, row.label, row.requiredFaction
            return data
        end
        api("GetSetInfo", info)
        api("GetValidClassForSet", function(id)
            local row = sets()[id]
            if not row then return end
            if allowed(row, playerClass()) then return playerClass() end
            for c = 1, 32 do if allowed(row, c) then return c end end
        end)
        api("GetTransmogSetsClassFilter", classFilter)
        api("SetTransmogSetsClassFilter", function(class) S.transmog.setsClassFilter = class end)
        api("GetCameraIDs", function() return S.transmog.detailsCameraID, S.transmog.vendorCameraID end)
        -- Classic Wardrobe and Transmog use distinct collected/uncollected and PvE/PvP checkboxes.
        for name, key in pairs({ BaseSets = "baseSetsFilters", Sets = "setsFilters" }) do
            api("Get" .. name .. "Filter", function(index)
                if index >= 1 and index <= 4 then return (S.transmog[key] or {})[index] ~= false end
            end)
            api("Set" .. name .. "Filter", function(index, checked)
                if index < 1 or index > 4 then return end
                local t = S.transmog
                t[key] = t[key] or {}
                t[key][index] = checked
            end)
            api("SetDefault" .. name .. "Filters", function() S.transmog[key] = nil end)
            api("IsUsingDefault" .. name .. "Filters", function()
                for _, v in pairs(S.transmog[key] or {}) do if v == false then return false end end
                return true
            end)
        end
        local function matches(row, owned, filters, searchType)
            if filters and (filters[owned and 1 or 2] == false or filters[row.isPvP and 4 or 3] == false) then return false end
            local term = (S.transmog.search or {})[searchType]
            return not term or (row.name or ""):lower():find(term:lower(), 1, true) ~= nil
        end
        local function shown(row) return not row.hiddenUntilCollected or collected(row) end
        -- Wardrobe counts a family once when any variant is complete. Compute
        -- this once per view so a full catalog does not scan all sets per row.
        local function completions()
            local owned = {}
            for id, row in pairs(sets()) do if collected(row) then owned[base(id)] = true end end
            return owned
        end
        local function visible(row, owned)
            return shown(row) and allowed(row, classFilter()) and matches(row, owned, S.transmog.baseSetsFilters, 2)
        end
        api("IsSetVisible", function(id)
            local row = sets()[id]
            return row ~= nil and shown(row) and visible(sets()[base(id)] or row, complete(base(id)))
        end)
        local function rows(query)
            local result = {}
            for _, key in ipairs(keys(sets())) do
                local row = sets()[key]
                if not query or query(key, row) then result[#result + 1] = info(key) end
            end
            return result
        end
        api("GetAllSets", function() return rows() end)
        api("GetBaseSets", function()
            local owned = completions()
            return rows(function(id, row) return base(id) == id and visible(row, owned[id]) end)
        end)
        api("GetVariantSets", function(id)
            if sets()[id] then return rows(function(key, row) return row.baseSetID == id and key ~= id and shown(row) end) end
        end)
        local function available(_, row)
            return shown(row) and valid(row) and matches(row, collected(row), S.transmog.setsFilters, 3)
        end
        local function usable(id, row) return available(id, row) and collected(row) and row.usable ~= false end
        local function any(predicate)
            for id, row in pairs(sets()) do if predicate(id, row) then return true end end
            return false
        end
        api("GetAvailableSets", function() return rows(available) end)
        api("GetUsableSets", function() return rows(usable) end)
        api("HasAvailableSets", function() return any(available) end)
        api("HasUsableSets", function() return any(usable) end)
        api("HasAnyValidSets", function() return any(function(_, row) return valid(row) and shown(row) end) end)
        local function counts(predicate)
            local owned, earned, total = completions(), 0, 0
            for id, row in pairs(sets()) do
                if base(id) == id and shown(row) and (not predicate or predicate(row, owned[id])) then
                    if owned[id] then earned = earned + 1 end
                    total = total + 1
                end
            end
            return earned, total
        end
        api("GetFullBaseSetsCounts", function() return counts() end)
        api("GetFilteredBaseSetsCounts", function() return counts(visible) end)
        api("GetValidBaseSetsCountsForCharacter", function() return counts(valid) end)
        api("GetIsFavorite", function(id)
            if sets()[id] then return sets()[id].favorite == true, groupHas(base(id), function(row) return row.favorite end) end
        end)
        api("SetIsFavorite", function(id, on)
            local row = sets()[id]
            if not row or (row.favorite == true) == on then return end
            row.favorite = on
            fire("TRANSMOG_SETS_UPDATE_FAVORITE")
        end)
        local function isNew(id)
            local row = source(id)
            return row ~= nil and (row.isNew == true or (appearance(row) or {}).isNew == true)
        end
        local function clear(id)
            local row = source(id)
            if row then
                row.isNew = false
                local visual = appearance(row)
                if visual then visual.isNew = false end
            end
        end
        local function idsFor(id, predicate)
            local out = {}
            for _, slot in ipairs(keys(slots(id))) do
                for _, key in ipairs(slots(id)[slot]) do
                    if not predicate or predicate(key) then out[#out + 1] = key end
                end
            end
            return out
        end
        api("GetSetPrimaryAppearances", function(id)
            if not sets()[id] then return end
            local out = {}
            for _, slot in ipairs(keys(slots(id))) do
                local ids = slots(id)[slot]
                if ids[1] then out[#out + 1] = { appearanceID = ids[1], collected = partOwned(ids) } end
            end
            return out
        end)
        api("GetSetsContainingSourceID", function(sourceID)
            local out = {}
            for _, id in ipairs(keys(sets())) do
                for _, key in ipairs(idsFor(id)) do
                    if key == sourceID then out[#out + 1] = id; break end
                end
            end
            return out
        end)
        api("GetAllSourceIDs", function(id) if sets()[id] then return idsFor(id) end end)
        api("GetSourceIDsForSlot", function(id, slot) if sets()[id] then return copy(slots(id)[slot] or {}) end end)
        api("GetSourcesForSlot", function(id, slot)
            if not sets()[id] then return end
            local out = {}
            for _, key in ipairs(slots(id)[slot] or {}) do
                local row = _G.C_TransmogCollection.GetSourceInfo(key)
                if row then out[#out + 1] = row end
            end
            return out
        end)
        api("IsNewSource", isNew)
        api("ClearNewSource", clear)
        api("GetSetNewSources", function(id) if sets()[id] then return idsFor(id, isNew) end end)
        api("SetHasNewSources", function(id) return #idsFor(id, isNew) > 0 end)
        api("SetHasNewSourcesForSlot", function(id, slot)
            for _, key in ipairs(slots(id)[slot] or {}) do if isNew(key) then return true end end
            return false
        end)
        api("ClearSetNewSourcesForSlot", function(id, slot)
            for _, key in ipairs(slots(id)[slot] or {}) do clear(key) end
        end)
        api("GetLatestSource", function() return S.transmog.latestSource or 0 end)
        api("ClearLatestSource", function() S.transmog.latestSource = nil end)
    end
    -- CommentatorFrameDocumentation and Blizzard_Commentator. Selected map
    -- indexes do not affect the live roster until EnterInstance succeeds.
    do
        area("commentator", nil, {})
        local api = {}
        local function state() return S.commentator end
        local function bucket(k)
            local s = state()
            s[k] = s[k] or {}
            return s[k]
        end
        local function has(ids, id)
            for _, v in ipairs(ids or {}) do if v == id then return true end end
            return false
        end
        local function map(i) return bucket("maps")[i] end
        local function instance(i, j) local m = map(i); return m and m.instances and m.instances[j] end
        local function match() return state().current or state() end
        local function teams() return match().teams or {} end
        local function players(i) local t = teams()[i]; return t and t.players or {} end
        local function cooldownsByUnit()
            local out = {}
            for _, team in ipairs(teams()) do
                for _, p in ipairs(team.players or {}) do
                    if type(p.unitToken) == "string" then out[p.unitToken] = p.cooldowns or {} end
                end
            end
            return out
        end
        local setCommentator = capi.areas.commentator
        capi.areas.commentator = function(value)
            local old = cooldownsByUnit()
            local events = setCommentator(value)
            if state().spectating ~= true then return events end
            local changed = {}
            for token, cooldowns in pairs(cooldownsByUnit()) do
                if not sameValue(old[token] or {}, cooldowns) then changed[#changed + 1] = token end
            end
            table.sort(changed)
            for _, token in ipairs(changed) do
                events[#events + 1] = { "UNIT_ARENA_COOLDOWNS_UPDATE", token, n = 2 }
            end
            return events
        end
        local function player(i, j) return players(i)[j] end
        local function locate(token)
            if not token then return end
            for i, team in ipairs(teams()) do
                for j, p in ipairs(team.players or {}) do
                    if p.unitToken == token then return j, i, false end
                    if p.pet and p.pet.unitToken == token then return j, i, true end
                end
            end
        end
        local function unit(token)
            local j, i, pet = locate(token)
            local p = player(i, j)
            return pet and p.pet or p
        end
        api.FindSpectatedUnit = locate
        api.GetNumMaps = function() return #bucket("maps") end
        api.GetMapInfo = function(i)
            local m = map(i)
            if m then return m.teamSize, m.minLevel, m.maxLevel, #(m.instances or {}) end
        end
        api.GetInstanceInfo = function(i, j)
            local m = instance(i, j)
            if m then return m.mapID, m.mapName, m.status, m.instanceIDLow, m.instanceIDHigh end
        end
        api.SetMapAndInstanceIndex = function(i, j) state().mapIndex, state().instanceIndex = i, j end
        api.EnterInstance = function()
            local s = state()
            local m = instance(s.mapIndex, s.instanceIndex)
            if not m then return end
            s.current, s.spectating, s.matchData = m, true, nil
            fire("COMMENTATOR_ENTER_WORLD")
        end
        api.ExitInstance = function()
            local s = state()
            s.current, s.spectating, s.matchData, s.follow, s.lookAt, s.weight = nil, false, nil, nil, nil, nil
        end
        api.IsSpectating = function() return state().spectating == true end
        api.GetMode = function() return match().mode or state().mode or 0 end
        api.GetCurrentMapID = function() return match().mapID end
        api.GetStartLocation = function(id) return copy(bucket("startLocations")[id]) end
        api.GetMatchDuration = function() return match().duration or 0 end
        api.GetTimeLeftInMatch = function()
            local m = match()
            if m.endsAt then return math.max(0, m.endsAt - now()) end
            return m.timeLeft
        end
        api.GetMaxNumTeams = function() return state().maxTeams or math.max(2, #teams()) end
        api.GetMaxNumPlayersPerTeam = function()
            local n = state().maxPlayersPerTeam or 0
            for i in ipairs(teams()) do n = math.max(n, #players(i)) end
            for _, m in ipairs(bucket("maps")) do n = math.max(n, m.teamSize or 0) end
            return n
        end
        api.GetNumPlayers = function(i) return #players(i) end
        api.GetPlayerData = function(i, j)
            local p = player(i, j)
            if not p then return end
            local data = { unitToken = p.unitToken, name = p.name }
            for _, k in ipairs({ "faction", "specialization", "damageDone", "damageTaken", "healingDone", "healingTaken",
                "kills", "deaths", "soloShuffleRoundWins", "soloShuffleRoundLosses" }) do data[k] = p[k] or 0 end
            return data
        end
        api.GetUnitData = function(token) local p = unit(token); return p and copy(p.unit) end
        api.GetTeamColor = function(i)
            local color = teams()[i] and teams()[i].color
            if color then return _G.CreateColor(color.r, color.g, color.b, color.a or 1) end
        end
        api.GetTeamColorByUnit = function(token) local _, i = locate(token); return api.GetTeamColor(i) end
        api.GetCombatEventInfo = function()
            local e = match().combatEvent
            if e then return unpack(e, 1, e.n or #e) end
        end
        api.GetWargameInfo = function(id)
            local w = bucket("wargames")[id]
            if w then return w.name, w.minPlayers, w.maxPlayers, w.isArena == true end
        end
        api.StartWargame = function(id, size, rules, a, b)
            local w = bucket("wargames")[id]
            if w and size >= w.minPlayers and size <= w.maxPlayers then
                state().wargameRequest = { listID = id, teamSize = size, tournamentRules = rules, teamOneCaptain = a, teamTwoCaptain = b }
            end
        end
        api.UpdateMapInfo = function(target) state().mapTarget = target; fire("COMMENTATOR_MAP_UPDATE") end
        api.UpdatePlayerInfo = function()
            local data = bucket("matchData")
            data.receivedPlayerInfo, data.setInstancePlayers = true, #teams() > 0
            fire("COMMENTATOR_PLAYER_UPDATE")
        end
        api.RequestPlayerCooldownInfo = function(i, j)
            if not player(i, j) then return end
            local data = bucket("matchData")
            data.requestedCooldownInfo = true
            data.requestedPlayerCooldowns = data.requestedPlayerCooldowns or {}
            local rows = data.requestedPlayerCooldowns
            for _, row in ipairs(rows) do
                if row.teamIndex == i and row.playerIndex == j then row.cooldownsRequested = row.cooldownsRequested + 1; return end
            end
            rows[#rows + 1] = { teamIndex = i, playerIndex = j, cooldownsRequested = 1 }
        end
        api.GetCommentatorMatchDataState = function()
            local m = bucket("matchData")
            return { receivedPlayerInfo = m.receivedPlayerInfo == true, setInstancePlayers = m.setInstancePlayers == true,
                requestedCooldownInfo = m.requestedCooldownInfo == true, requestedPlayerCooldowns = copy(m.requestedPlayerCooldowns or {}) }
        end
        for _, name in ipairs({ "SendAddonMessage", "SendAddonMessageLogged" }) do
            api[name] = function(prefix, text, channel, target)
                if not state().allowAddonMessages or _G.C_ChatInfo.AreOutgoingAddonChatMessagesRestricted() then
                    return _G.Enum.SendAddonMessageResult.AddOnMessageLockdown
                end
                return _G.C_ChatInfo[name](prefix, text, channel or "PARTY", target)
            end
        end

        -- The scoreboard matches scores by team name, independent of side.
        local function history()
            local h = bucket("history")
            for _, key in ipairs({ "series", "teamDirectory", "overrideNameDirectory" }) do h[key] = h[key] or {} end
            return h
        end
        api.GetCommentatorHistory = function() return copy(history()) end
        api.SetCommentatorHistory = function(h) state().history = copy(h) end
        api.FlushCommentatorHistory = function() state().history = nil; fire("COMMENTATOR_HISTORY_FLUSHED") end
        local function series(a, b)
            local rows = history().series
            for _, row in ipairs(rows) do
                local x, y = row.teams[1].name, row.teams[2].name
                if x == a and y == b or x == b and y == a then return row end
            end
            local row = { teams = { { name = a, score = 0 }, { name = b, score = 0 } } }
            rows[#rows + 1] = row
            return row
        end
        api.GetOrCreateSeries = function(a, b) return copy(series(a, b)) end
        api.SetSeriesScore = function(a, b, name, score)
            for _, team in ipairs(series(a, b).teams) do if team.name == name then team.score = score end end
        end
        api.SetSeriesScores = function(a, b, x, y)
            api.SetSeriesScore(a, b, a, x)
            api.SetSeriesScore(a, b, b, y)
        end
        api.ResetSeriesScores = function(a, b) api.SetSeriesScores(a, b, 0, 0) end
        local function directory(rows, key, name)
            for i, row in ipairs(rows) do if row[key] == name then return row, i end end
        end
        api.AssignPlayersToTeam = function(names, team)
            local rows = history().teamDirectory
            for _, name in ipairs(names) do
                local row = directory(rows, "playerName", name)
                if row then row.teamName = team else rows[#rows + 1] = { playerName = name, teamName = team } end
            end
            fire("COMMENTATOR_TEAM_NAME_UPDATE", team)
        end
        api.AssignPlayerToTeam = function(name, team) api.AssignPlayersToTeam({ name }, team) end
        local function names(i)
            local out = {}
            for _, p in ipairs(players(i)) do out[#out + 1] = p.name end
            return out
        end
        api.AssignPlayersToTeamInCurrentInstance = function(i, team) api.AssignPlayersToTeam(names(i), team) end
        api.FindTeamNameInDirectory = function(group)
            local team
            for _, name in ipairs(group) do
                local row = directory(history().teamDirectory, "playerName", name)
                if not row or team and row.teamName ~= team then return end
                team = row.teamName
            end
            return team
        end
        api.FindTeamNameInCurrentInstance = function(i) return api.FindTeamNameInDirectory(names(i)) or teams()[i] and teams()[i].name end
        api.AreTeamsSwapped = function() return state().swapped == true end
        api.SwapTeamSides = function()
            local s, rows = state(), teams()
            s.swapped = not s.swapped
            if rows[1] and rows[2] then rows[1], rows[2] = rows[2], rows[1] end
            fire("COMMENTATOR_TEAMS_SWAPPED", s.swapped)
        end
        api.AddPlayerOverrideName = function(name, value)
            local rows = history().overrideNameDirectory
            local row = directory(rows, "originalName", name)
            if row then row.newName = value else rows[#rows + 1] = { originalName = name, newName = value } end
            fire("COMMENTATOR_PLAYER_NAME_OVERRIDE_UPDATE", name, value)
        end
        api.GetPlayerOverrideName = function(name)
            local row = directory(history().overrideNameDirectory, "originalName", name)
            return row and row.newName
        end
        api.GetAllPlayerOverrideNames = function()
            local out = {}
            for i, row in ipairs(history().overrideNameDirectory) do out[i] = { originalName = row.originalName, overrideName = row.newName } end
            return out
        end
        api.RemovePlayerOverrideName = function(name)
            local rows = history().overrideNameDirectory
            local _, i = directory(rows, "originalName", name)
            if i then table.remove(rows, i); fire("COMMENTATOR_PLAYER_NAME_OVERRIDE_UPDATE", name, nil) end
        end
        api.RemoveAllOverrideNames = function() history().overrideNameDirectory = {} end
        -- Token and index APIs read the same cooldown snapshot. A pet token
        -- resolves its own data, while FindSpectatedUnit identifies its owner.
        local function byPlayer(name, fn)
            api[name] = function(i, j, ...) return fn(player(i, j), ...) end
            api[name .. "ByUnit"] = function(token, ...) return fn(unit(token), ...) end
        end
        api.SetBlocklistedAuras = function(ids) state().blockedAuras = copy(ids) end
        api.SetBlocklistedCooldowns = function(spec, ids) bucket("blockedSpells")[spec] = copy(ids) end
        api.SetBlocklistedItemCooldowns = function(ids) state().blockedItems = copy(ids) end
        api.SetRequestedItemCooldowns = function(ids) state().requestedItems = copy(ids) end
        api.SpellUsesItemCharges = function(id) return has(state().itemChargeSpells, id) end
        api.GetIndirectSpellID = function(id) return bucket("indirectSpells")[id] end
        api.GetTrackedSpellID = function(id)
            for spell, indirect in pairs(bucket("indirectSpells")) do if indirect == id then return spell end end
        end
        for _, category in ipairs({ "Offensive", "Defensive" }) do
            local key = category .. "Auras"
            api["AddTracked" .. key] = function(ids)
                local all = bucket(key)
                for _, id in ipairs(ids) do if not has(all, id) then all[#all + 1] = id end end
            end
            api["IsTracked" .. category .. "Aura"] = function(id)
                return has(state()[key], id) and not has(state().blockedAuras, id)
            end
        end
        api.ResetTrackedAuras = function() state().OffensiveAuras, state().DefensiveAuras = nil, nil end
        api.HasTrackedAuras = function(token)
            local p, offense, defense = unit(token), false, false
            for id, aura in pairs(p and p.auras or {}) do
                if aura.enable ~= false then
                    offense = offense or api.IsTrackedOffensiveAura(id)
                    defense = defense or api.IsTrackedDefensiveAura(id)
                end
            end
            return offense, defense
        end
        -- TrackedSpellCategory and TrackedSpellsResult values from the shared
        -- and frame documentation. Per-player snapshots override requested lists.
        for category, name in ipairs({ "Offensive", "Defensive", "Debuff" }) do
            api["SetRequested" .. name .. "Cooldowns"] = function(spec, ids)
                local requests = bucket("requested")
                requests[spec] = requests[spec] or {}
                requests[spec][category] = copy(ids)
            end
        end
        local function tracked(p, category)
            if not p then return nil, 1 end
            if p.cooldownSpecID and p.cooldownSpecID ~= p.specialization then return nil, 3 end
            local requested = bucket("requested")[p.specialization]
            local ids = p.tracked and p.tracked[category] or requested and requested[category]
            if not ids then return nil, 2 end
            local out = {}
            for _, id in ipairs(ids) do
                if not has(bucket("blockedSpells")[p.specialization], id) then out[#out + 1] = id end
            end
            return out, 0
        end
        byPlayer("GetTrackedSpells", tracked)
        byPlayer("IsTrackedSpell", function(p, id, category) return has(tracked(p, category), id) end)
        for name, key in pairs({ Aura = "auras", Cooldown = "cooldowns", ItemCooldown = "itemCooldowns" }) do
            byPlayer("GetPlayer" .. name .. "Info", function(p, id)
                local row = p and p[key] and p[key][id]
                if not row then return end
                if key == "auras" and has(state().blockedAuras, id) then return end
                if key == "cooldowns" and has(bucket("blockedSpells")[p.specialization], id) then return end
                if key == "itemCooldowns" and (has(state().blockedItems, id) or state().requestedItems and not has(state().requestedItems, id)) then return end
                return row.startTime, row.duration, row.enable ~= false
            end)
        end
        byPlayer("GetPlayerFlagInfo", function(p) return p ~= nil and p.hasFlag == true end)
        byPlayer("GetPlayerCrowdControlInfo", function(p)
            local cc = p and p.crowdControl
            if cc then return cc.spellID, cc.expiration, cc.duration end
        end)
        byPlayer("GetPlayerSpellCharges", function(p, id)
            local v = p and p.charges and p.charges[id]
            if v and not has(bucket("blockedSpells")[p.specialization], id) then return v.charges, v.maxCharges, v.startTime, v.duration end
        end)

        -- Camera controls store inputs and targets only. No rendering, terrain
        -- collision detection or interpolation occurs in the offline client.
        local function settings()
            local s = state()
            if not s.controls then s.controls = copy(s.settings or {}) end
            return s.controls
        end
        for _, key in ipairs({ "CameraCollision", "DistanceBeforeForcedHorizontalConvergence", "DurationToForceHorizontalConvergence",
            "ExcludeDistance", "HardlockWeight", "HorizontalAngleThresholdToSmooth", "LookAtLerpAmount", "MsToHoldForHorizontalMovement",
            "MsToHoldForVerticalMovement", "MsToSmoothHorizontalChange", "MsToSmoothVerticalChange", "PositionLerpAmount",
            "SmoothFollowTransitioning", "SoftlockWeight", "SpeedFactor", "SmartCameraLocked", "UseSmartCamera" }) do
            local getter = key == "SmartCameraLocked" and "IsSmartCameraLocked" or key == "UseSmartCamera" and "IsUsingSmartCamera" or "Get" .. key
            api["Set" .. key] = function(v) settings()[key] = v end
            api[getter] = function()
                local value = settings()[key]
                if value ~= nil then return value end
                if key == "CameraCollision" or key == "SmoothFollowTransitioning" or key == "SmartCameraLocked" or key == "UseSmartCamera" then return false end
                return key == "SpeedFactor" and 1 or 0
            end
        end
        api.SetMouseDisabled = function(v) settings().mouseDisabled = v end
        api.SetMoveSpeed = function(v) settings().moveSpeed = v end
        api.SetTargetHeightOffset = function(v) settings().targetHeightOffset = v end
        api.SetFollowCameraSpeeds = function(elastic, min) settings().elasticSpeed, settings().minSpeed = elastic, min end
        api.ResetSettings = function()
            state().controls, state().weight = nil, nil
            fire("COMMENTATOR_RESET_SETTINGS")
        end
        api.GetCameraPosition = function()
            local v = bucket("camera")
            return v.xPos or 0, v.yPos or 0, v.zPos or 0
        end
        api.GetCamera = function()
            local v = bucket("camera")
            local x, y, z = api.GetCameraPosition()
            return x, y, z, v.yaw or 0, v.pitch or 0, v.roll or 0, v.fov or 0
        end
        api.SetCameraPosition = function(x, y, z, snap)
            local v = bucket("camera")
            v.xPos, v.yPos, v.zPos, v.snapToLocation = x, y, z, snap
        end
        api.SetCamera = function(x, y, z, yaw, pitch, roll, fov)
            api.SetCameraPosition(x, y, z)
            local v = bucket("camera")
            v.yaw, v.pitch, v.roll, v.fov = yaw, pitch, roll, fov
            fire("COMMENTATOR_IMMEDIATE_FOV_UPDATE", fov)
        end
        api.ResetFoVTarget = function()
            local v = bucket("camera")
            v.fov = v.defaultFov or v.fov
            v.zoom = nil
        end
        for name, sign in pairs({ ZoomIn = 1, ZoomOut = -1 }) do
            api[name] = function()
                local v = bucket("camera")
                v.zoom = (v.zoom or 0) + sign
                if v.fovStep then v.fov = (v.fov or 0) - sign * v.fovStep end
            end
            api[name .. "_Position"] = function(amount)
                local v = bucket("camera")
                local step = sign * (amount or 1)
                v.positionZoom = (v.positionZoom or 0) + step
                if v.direction then
                    local x, y, z = api.GetCameraPosition()
                    api.SetCameraPosition(x + step * v.direction.x, y + step * v.direction.y, z + step * v.direction.z)
                end
            end
        end
        api.FollowPlayer = function(i, j, instant)
            local p = player(i, j)
            if p then state().follow, state().instant = p.unitToken, instant end
        end
        api.FollowUnit = function(token) if unit(token) then state().follow = token end end
        api.ForceFollowTransition = function() if state().follow then state().instant = true end end
        api.ClearFollowTarget = function() state().follow, state().instant = nil, nil end
        api.LookAtPlayer = function(i, j, index)
            local p = player(i, j)
            if p then bucket("lookAt")[index or 1] = p.unitToken end
        end
        api.ClearLookAtTarget = function(index) bucket("lookAt")[index or 1] = nil end
        api.ClearCameraTarget = function() api.ClearFollowTarget(); state().lookAt = nil end
        api.SnapCameraLookAtPoint = function() bucket("camera").snapTargets = copy(state().lookAt or {}) end
        api.SetAdditionalCameraWeight = function(i, j, weight)
            if player(i, j) then state().weight = { teamIndex = i, playerIndex = j, value = weight } end
        end
        api.SetAdditionalCameraWeightByToken = function(token, weight)
            local j, i = locate(token)
            if j then api.SetAdditionalCameraWeight(i, j, weight) end
        end
        api.GetAdditionalCameraWeight = function()
            local w = state().weight
            if w then return w.teamIndex, w.playerIndex end
        end
        api.GetAdditionalCameraWeightByToken = function(token)
            local j, i = locate(token)
            local w = state().weight
            return w and w.teamIndex == i and w.playerIndex == j and w.value or 0
        end
        api.CanUseCommentatorCheats = function() return state().canUseCheats == true end
        api.SetCheatsEnabled = function(v) state().cheatsEnabled = api.CanUseCommentatorCheats() and v end
        api.ToggleCheats = function() api.SetCheatsEnabled(not state().cheatsEnabled) end
        for name, fn in pairs(api) do def("C_Commentator." .. name, fn) end
    end
    -- ResearchInfoDocumentation specifies a four-number survey message.
    capi.areas.archaeologySurvey = function(v)
        local function integer(n, minimum)
            return type(n) == "number" and n >= minimum and n % 1 == 0
        end
        if type(v) ~= "table" or not integer(v.numFindsCompleted, 0) or not integer(v.totalFinds, 1)
            or v.numFindsCompleted > v.totalFinds or not integer(v.researchBranchID, 1)
            or not integer(v.successfulFind, 0) then
            error("archaeologySurvey needs valid numFindsCompleted, totalFinds, researchBranchID and successfulFind", 0)
        end
        return { { "ARCHAEOLOGY_SURVEY_CAST", v.numFindsCompleted, v.totalFinds, v.researchBranchID, v.successfulFind, n = 5 } }
    end
    if client == "era" then
        -- The shared action button refreshes on close. Era lacks CloseResearch.
        capi.areas.archaeologyOpen = function(open)
            if type(open) ~= "boolean" then error("archaeologyOpen needs a boolean", 0) end
            local closed = S.archaeologyOpen and not open
            S.archaeologyOpen = open
            if closed then return { { "ARCHAEOLOGY_CLOSED", n = 1 } } end
        end
    else
        -- Native inputs for Blizzard_ArchaeologyUI. Artifact rows use the race's display index.
        local research = { races = {} }
        local raceIndex, artifactIndex
        local function race(index) return research.races[index] end
        local function artifact(r, index)
            if not r then return end
            if index == nil then return r.current end
            return (r.artifacts or {})[index]
        end
        local function selected() return artifact(race(raceIndex), artifactIndex) end
        local function info(a)
            return a.name, a.description, a.rarity or 0, a.icon, a.spellDescription, a.sockets or 0, a.bgTexture, a.spellID
        end
        local function completionCount(branch, project)
            for _, row in ipairs(branch.artifacts or {}) do
                local same = row.name == project.name
                if row.spellID and project.spellID then same = row.spellID == project.spellID end
                if same and nonnegativeInteger(row.completionCount) then return row.completionCount end
            end
            return 0
        end
        capi.areas.archaeology = function(value)
            if value == false then value = { races = {} } end
            if type(value) ~= "table" or type(value.races) ~= "table" then
                error("archaeology needs a races list or false", 0)
            end
            if value.canScan ~= nil and type(value.canScan) ~= "boolean" then error("archaeology.canScan needs a boolean", 0) end
            local function checkArtifact(a)
                if type(a) ~= "table" or type(a.name) ~= "string"
                    or (a.cost ~= nil and type(a.cost) ~= "number") or (a.bonus ~= nil and type(a.bonus) ~= "number")
                    or (a.socketed ~= nil and type(a.socketed) ~= "table") then
                    error("archaeology projects need a name and valid progress fields", 0)
                end
                if a.fragmentsPerKeystone ~= nil then
                    if not nonnegativeInteger(a.fragmentsPerKeystone) or a.fragmentsPerKeystone == 0 then
                        error("archaeology fragmentsPerKeystone needs a positive fragment count", 0)
                    end
                    -- Blizzard_ArchaeologyUI exposes ARCHAEOLOGY_MAX_STONES = 4.
                    if not nonnegativeInteger(a.sockets) or a.sockets > 4 then
                        error("archaeology keystone capacity must be an integer from 0 to 4", 0)
                    end
                    for slot, used in pairs(a.socketed or {}) do
                        if not nonnegativeInteger(slot) or slot < 1 or slot > a.sockets or type(used) ~= "boolean" then
                            error("archaeology socketed needs boolean flags within capacity", 0)
                        end
                    end
                end
            end
            for index, r in pairs(value.races) do
                if type(index) ~= "number" or index % 1 ~= 0 or index < 1 or index > #value.races or
                    type(r) ~= "table" or type(r.id) ~= "number"
                    or (r.currencyAmount ~= nil and type(r.currencyAmount) ~= "number")
                    or (r.artifacts ~= nil and type(r.artifacts) ~= "table") then
                    error("archaeology races need ordered records with numeric branch IDs", 0)
                end
                if r.current ~= nil then checkArtifact(r.current) end
                for _, a in ipairs(r.artifacts or {}) do checkArtifact(a) end
            end
            local events = {}
            local branch, project = race(raceIndex), not artifactIndex and selected()
            if branch and project and research.historyAvailable == true and value.historyAvailable == true then
                for _, nextBranch in ipairs(value.races) do
                    if nextBranch.id == branch.id then
                        if completionCount(nextBranch, project) > completionCount(branch, project) then
                            -- Let the current page animate before it refreshes.
                            events[#events + 1] = { "RESEARCH_ARTIFACT_COMPLETE", project.name, n = 2 }
                        end
                        break
                    end
                end
            end
            research = copy(value)
            if not branch or not race(raceIndex) or branch.id ~= race(raceIndex).id or not selected() then
                raceIndex, artifactIndex = nil, nil
            end
            events[#events + 1] = { "RESEARCH_ARTIFACT_UPDATE", n = 1 }
            return events
        end
        def("GetArchaeologyInfo", function()
            local professions = C().professions
            local p = professions and professions.archaeology
            return p and p.name or _G.ARCHAEOLOGY
        end)
        def("GetNumArchaeologyRaces", function() return #research.races end)
        def("CanScanResearchSite", function() return research.canScan == true end)
        def("GetArchaeologyRaceInfo", function(index)
            local r = race(index)
            if r then return r.name, r.texture, r.itemID or 0, r.currencyAmount or 0, r.current and r.current.cost or 0 end
        end)
        def("GetArchaeologyRaceInfoByID", function(id)
            for i, r in ipairs(research.races) do
                if r.id == id then return d.GetArchaeologyRaceInfo(i) end
            end
            return nil
        end)
        def("GetNumArtifactsByRace", function(index)
            local r = race(index)
            return #(r and r.artifacts or {})
        end)
        def("IsArtifactCompletionHistoryAvailable", function() return research.historyAvailable == true end)
        def("SetSelectedArtifact", function(index, project)
            if artifact(race(index), project) then raceIndex, artifactIndex = index, project end
        end)
        def("GetArtifactInfoByRace", function(index, project)
            local a = project and artifact(race(index), project)
            if not a then return end
            local name, desc, rarity, icon, spellDesc, sockets, texture, spellID = info(a)
            return name, desc, rarity, icon, spellDesc, sockets, texture, spellID, a.firstCompletionTime, a.completionCount
        end)
        def("GetSelectedArtifactInfo", function()
            local a = selected()
            if a then return info(a) end
        end)
        def("GetActiveArtifactByRace", function(index, project)
            local a = artifact(race(index))
            if a and (project == nil or project == a.artifactIndex) then
                local name, description, rarity, icon, spellDescription, sockets, bgTexture = info(a)
                return name, description, rarity, icon, spellDescription, sockets, bgTexture
            end
        end)
        local visibleSites = {}
        def("ArchaeologyMapUpdateAll", function(mapID)
            visibleSites = _G.C_ResearchInfo.GetDigSitesForMap(mapID)
            return #visibleSites
        end)
        def("ArcheologyGetVisibleBlobID", function(index)
            local site = visibleSites[index]
            if site then return site.poiBlobID end
        end)
        local function progress()
            local a = not artifactIndex and selected()
            if a then return race(raceIndex).currencyAmount or 0, a.bonus or 0, a.cost end
            return nil, 0, 0
        end
        def("GetArtifactProgress", progress)
        local function canSolveArtifact()
            local base, bonus, cost = progress()
            return base ~= nil and cost ~= nil and base + bonus >= cost
        end
        def("CanSolveArtifact", canSolveArtifact)
        capi.areas.artifactSolveRequests = function(value)
            assert(value == false or (type(value) == "table" and next(value) == nil),
                "artifactSolveRequests needs an empty table or false")
            S.artifactSolveRequests = value ~= false and {} or nil
        end
        def("SolveArtifact", function(...)
            local requests = S.artifactSolveRequests
            if requests and select("#", ...) == 0 and canSolveArtifact() then
                requests[#requests + 1] = { branchID = race(raceIndex).id, spellID = selected().spellID }
            end
        end)
        def("ItemAddedToArtifact", function(index)
            local a = not artifactIndex and selected()
            return a and a.socketed and a.socketed[index] == true or false
        end)
        -- ArchaeologyFrame offers the first empty socket. Reserve bag keystones
        -- against the selected project. Fixture updates supply any consumption.
        local function sockets()
            local a = not artifactIndex and selected()
            if not a or not a.fragmentsPerKeystone or not nonnegativeInteger(a.sockets) then return end
            local used, first, last = 0, nil, nil
            for index = 1, a.sockets do
                if a.socketed and a.socketed[index] == true then
                    used, last = used + 1, index
                elseif not first then first = index end
            end
            return a, first, last, used
        end
        local function availableSocket(id)
            local a, index, _, used = sockets()
            local branch = race(raceIndex)
            if a and index and nonnegativeInteger(id) and id > 0 and id == branch.itemID and _G.C_Item.GetItemCount(id) > used then
                return a, index
            end
        end
        def("CanItemBeSocketedToArtifact", function(id) return availableSocket(id) ~= nil end)
        def("SocketItemToArtifact", function()
            local branch = race(raceIndex)
            local a, index = availableSocket(branch and branch.itemID)
            if not a then return false end
            a.socketed = a.socketed or {}
            a.socketed[index] = true
            a.bonus = (a.bonus or 0) + a.fragmentsPerKeystone
            return true
        end)
        def("RemoveItemFromArtifact", function()
            local a, _, last = sockets()
            if not last then return false end
            a.socketed[last] = nil
            a.bonus = math.max(0, (a.bonus or 0) - a.fragmentsPerKeystone)
            return true
        end)
        def("CloseResearch", function()
            if not raceIndex then return end
            raceIndex, artifactIndex = nil, nil
            event("ARCHAEOLOGY_CLOSED")
        end)
    end
    do
        local active = false
        capi.areas.immersiveInteraction = function(value)
            if type(value) ~= "boolean" then error("immersiveInteraction needs a boolean", 0) end
            if active == value then return {} end
            active = value
            return { { active and "IMMERSIVE_INTERACTION_BEGIN" or "IMMERSIVE_INTERACTION_END", n = 1 } }
        end
        def("C_ImmersiveInteraction.HasImmersiveInteraction", function() return active end)
    end
    -- ArrowCalloutCloseButtonMixin forwards the parent's ID. A request
    -- does not establish that the client hid the callout.
    do
        local path = "C_ArrowCalloutManager.AcknowledgeCallout"
        capi.areas.arrowCallouts = function(ids)
            if ids == false then S.arrowCallouts = nil; return end
            assert(type(ids) == "table", "arrowCallouts needs an ID set")
            for id, enabled in pairs(ids) do
                assert(nonnegativeInteger(id) and enabled == true, "invalid arrowCallouts ID")
            end
            S.arrowCallouts = { ids = copy(ids), requests = {} }
        end
        def(path, function(...)
            local id = ...
            local calls = S.arrowCallouts
            if calls and select("#", ...) == 1 and calls.ids[id] then
                calls.requests[#calls.requests + 1] = id
                if st.onChosen then st.onChosen(path) end
            elseif st.onEmpty then st.onEmpty(path, ...) end
        end)
    end
    if client == "forever" then
        -- Only the argument shapes are documented. Fixtures supply the exact
        -- option indices, including their base, and own dialog lifetime.
        capi.areas.prototypeDialog = function(value)
            if value == false then S.prototypeDialog = nil; return end
            assert(type(value) == "table" and type(value.options) == "table" and value.requests == nil,
                "prototypeDialog needs options keyed by instance ID and no prefilled requests")
            for id, options in pairs(value.options) do
                assert(nonnegativeInteger(id) and type(options) == "table", "invalid prototypeDialog instance")
                for index, enabled in pairs(options) do
                    assert(nonnegativeInteger(index) and enabled == true, "invalid prototypeDialog option")
                end
            end
            S.prototypeDialog = { options = copy(value.options), requests = {} }
        end
        for _, method in ipairs({ "SelectOption", "EnsureRemoved" }) do
            local path = "C_PrototypeDialog." .. method
            def(path, function(...)
                local id, index = ...
                local dialog = S.prototypeDialog
                local options = dialog and dialog.options[id]
                local count = select("#", ...)
                if options and (method == "SelectOption" and count == 2 and options[index]
                    or method == "EnsureRemoved" and count == 1) then
                    dialog.requests[#dialog.requests + 1] = { method, ... }
                elseif st.onEmpty then st.onEmpty(path, ...) end
            end)
        end
        capi.areas.playerSwing = function(value)
            local kind, duration
            if type(value) == "table" then kind, duration = value.swingType, value.swingDuration end
            local types = _G.Enum.PlayerSwingType
            if (kind ~= types.MainHand and kind ~= types.OffHand and kind ~= types.Ranged)
                or type(duration) ~= "number" or not (duration > 0 and duration < math.huge) then
                error("playerSwing needs a swingType and positive finite swingDuration", 0)
            end
            return { { "PLAYER_SWING", duration, kind, n = 3 } }
        end
        local function currentStyle()
            -- CTProbe 71346 measured Mkb before any interface transition.
            return S.inputInterfaceStyle or _G.Enum.InputDeviceInterfaceType.Mkb
        end
        capi.areas.inputInterfaceStyle = function(value)
            local styles = _G.Enum.InputDeviceInterfaceType
            if value ~= styles.Mkb and value ~= styles.Gamepad then
                error("inputInterfaceStyle needs an Enum.InputDeviceInterfaceType", 0)
            end
            local previous = currentStyle()
            S.inputInterfaceStyle = value
            if previous == value then return {} end
            return { { "INPUT_DEVICE_INTERFACE_TRANSITION", value, previous, n = 3 } }
        end
        def("C_InputInterfaceStyle.GetCurrentStyle", currentStyle)
    end
    return d
end
