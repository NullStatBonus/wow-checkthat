-- Offline level 9 (feat/bar-final): state models for calls addons make that no other fake file answers. Each answers FROM state or computes from
-- data (the character state st.character, the CVars, the item database, the census templates): the coverage report counts them modeled (source
-- "fake_final.lua"). Where the state holds nothing, a recording or a measured value fills the answer (tests/fake_recorded.lua, fake_measured.lua).
-- Areas this file adds to the character state S (a test sets them through ctx.character's state): sounds, portraits, journal, flyouts, trainer,
-- raidFrameSettings, encounterTimeline. A reset drops them with the rest of S.
--
-- return function(env) -> defs, as tests/fake_defaults.lua does. env.finalOverride lists the names that replace a picked answer of fake_defaults.lua
-- (the harness does this, H.level8). Each cites the wiki ("API <name>") or Blizzard's source (wow-ui-source).
return function(env)
    local debug = debug -- Strict runs hide the global while simulator callbacks still need caller information.
    local st, client = env.st, env.client
    local d = {}
    env.finalOverride = {}
    local function lookup(path)
        local v = _G
        for part in path:gmatch("[^%.]+") do
            if type(v) ~= "table" then return nil end
            v = rawget(v, part)
        end
        return v
    end
    local function call(path, ...) local f = lookup(path); if type(f) == "function" then return f(...) end end
    local function S() return st.character and st.character.state and st.character.state() or nil end
    local function area(name, make)
        local s = S()
        if not s then return make and make() or {} end
        if s[name] == nil then s[name] = make and make() or {} end
        return s[name]
    end
    local function def(path, fn, replaces) d[path] = fn; if replaces then env.finalOverride[path] = true end end
    local function fire(name, ...) if st.fireEvent then st.fireEvent(name, ...) end end
    -- The game answers a data request after the call returns (wiki: event ITEM_DATA_LOAD_RESULT, SPELL_DATA_LOAD_RESULT).
    local function later(fn)
        local t = rawget(_G, "C_Timer")
        if type(t) == "table" and type(t.After) == "function" then t.After(0, fn) else fn() end
    end

    -- LuaJIT only intercepts additions. Audit shallow contents for other changes.
    do
        local frozen = setmetatable({}, { __mode = "k" })
        -- Both LuaTable documentation files restrict addon callers to their own tables.
        -- Keep identities from before addon load, even if a global is later replaced.
        local shared = setmetatable({ [_G] = true }, { __mode = "k" })
        local function remember(name, children)
            local value = rawget(_G, name)
            if type(value) ~= "table" then return end
            shared[value] = true
            if children then
                for _, child in next, value do
                    if type(child) == "table" then shared[child] = true end
                end
            end
        end
        for _, name in ipairs({ "table", "string", "math", "bit", "coroutine" }) do remember(name) end
        for name in pairs(st.surface.namespaces) do remember(name) end
        remember("Enum", true)
        remember("Constants", true)
        for _, frame in ipairs(st.frames) do shared[frame] = true end
        -- Creating an addon widget can initialize a shared type for the first time.
        function st.frames.rememberWidgetMeta(mt)
            shared[mt] = true
            local methods = rawget(mt, "__index")
            if type(methods) == "table" then shared[methods] = true end
        end
        for _, mt in pairs(st.frames.meta8 or {}) do st.frames.rememberWidgetMeta(mt) end
        local meta, next, rawget, rawequal = debug.getmetatable, next, rawget, rawequal
        local function isFrozen(t)
            if type(t) ~= "table" then error("table expected, got " .. type(t), 3) end
            return frozen[t] ~= nil
        end
        function env.markFrozen(t)
            if isFrozen(t) then return end
            if shared[t] then error("cannot freeze a client-owned table", 2) end
            local mt = meta(t)
            if mt == nil then
                env.guardPlain(t)
                mt = env.freezeGuard
            end
            -- Mirror weakness only. Never copy addon handlers onto the snapshot.
            local mode = mt and rawget(mt, "__mode")
            local fields = type(mode) == "string" and setmetatable({}, { __mode = mode }) or {}
            for k, v in next, t do fields[k] = v end
            frozen[t] = { mt = mt, fields = fields }
        end
        def("table.isfrozen", isFrozen)
        local inspect, guard = getmetatable, env.freezeGuard
        -- Only the assignment uses this receiver. Evaluate the key and RHS
        -- before raising, and keep reads, iteration and length on t itself.
        local reject = setmetatable({}, guard)
        function st.writeTarget(t)
            local snapshot = frozen[t]
            if not snapshot then return t end
            if rawequal(snapshot.mt, guard) then return reject end
            return setmetatable({}, { __newindex = function(_, k, v)
                if rawget(t, k) ~= nil or not rawget(snapshot.mt, "__newindex") then
                    error("cannot modify a frozen table", 2)
                end
                t[k] = v
            end })
        end
        _G.getmetatable = function(...)
            local mt = inspect(...)
            if not rawequal(mt, guard) then return mt end
            return nil
        end
        -- Install before addon files cache these functions. H.snapshot restores the host library.
        local function guarded(fn, checkKey)
            return function(t, ...)
                if frozen[t] then error("cannot modify a frozen table", 2) end
                if checkKey and checkKey(t, ...) then error("cannot use a secret key", 2) end
                return fn(t, ...)
            end
        end
        _G.rawset, _G.setmetatable = guarded(rawset, env.disallowedSecretKey), guarded(setmetatable)
        table.insert, table.remove, table.sort = guarded(table.insert), guarded(table.remove), guarded(table.sort)
        -- The harness binds the global aliases before installing level 9.
        -- Unordered removal can overwrite the first slot before calling remove.
        if tinsert then _G.tinsert = table.insert end
        if tremove then _G.tremove = table.remove end
        if sort then _G.sort = table.sort end
        if wipe then
            _G.wipe = guarded(wipe)
            if table.wipe then table.wipe = wipe end
        end
        if tUnorderedRemove then _G.tUnorderedRemove = guarded(tUnorderedRemove) end
        if table.removeunordered then table.removeunordered = guarded(table.removeunordered) end
        if table.removemulti then table.removemulti = guarded(table.removemulti) end
        function st.frozenTableChanged()
            for t, snapshot in next, frozen do
                if not rawequal(meta(t), snapshot.mt) then return true end
                local fields = snapshot.fields
                for k, v in next, fields do
                    local value = rawget(t, k)
                    if not rawequal(v, value) and not (v ~= v and value ~= value) then return true end
                end
                for k in next, t do if fields[k] == nil then return true end end
            end
            return false
        end
    end

    -- Ordinary addon files run in the game globals. Stock files have a separate export table in fake_uisource.
    local addonGlobals = _G
    def("GetGlobalEnvironment", function() return addonGlobals end)
    -- Only run an existing addon Lua closure. Host and stock functions keep their own environments.
    do
        local getfenv, setfenv, pcall = getfenv, setfenv, pcall
        -- CatalogShop outbound files save the current scope before switching.
        -- Only a closure scoped by pcallwithenv may change its environment here.
        local scoped = {}
        local function current()
            local caller = debug.getinfo(3, "f")
            if caller and scoped[caller.func] then return getfenv(caller.func), caller.func end
            return addonGlobals
        end
        def("GetCurrentEnvironment", function() return (current()) end)
        def("IsInGlobalEnvironment", function() return rawequal(current(), addonGlobals) end)
        def("SwapToGlobalEnvironment", function()
            local scope, fn = current()
            if fn and not rawequal(scope, addonGlobals) then setfenv(fn, addonGlobals) end
        end)
        def("pcallwithenv", function(fn, scope, ...)
            local info = type(fn) == "function" and debug.getinfo(fn, "S")
            if not info or info.what ~= "Lua" or not env.isAddonSource(info.source) or type(scope) ~= "table" then
                env.onDefault("pcallwithenv", fn, scope, ...)
                return
            end
            local original = getfenv(fn)
            local mt = debug.getmetatable(original)
            if mt and rawget(mt, "__environment") ~= nil then error("protected function environment", 2) end
            local previous = scoped[fn]
            local function restore(...)
                scoped[fn] = previous
                setfenv(fn, original)
                return ...
            end
            setfenv(fn, scope)
            scoped[fn] = true
            return restore(pcall(fn, ...))
        end)
    end
    -- Simulate the client flag without creating FrameXML or GlueXML log files.
    local frameXMLDebug = 0
    def("C_Debug.FrameXMLDebug", function(level)
        if level == 0 or level == 1 then frameXMLDebug = level end
        return frameXMLDebug
    end)
    if st.moduleValue then
        def("import", function(name)
            if st.moduleDirectory then
                local value = st.moduleValue(st.moduleExports, st.moduleDirectory, name)
                if value ~= nil then return value end
            end
            env.onDefault("import", name)
        end, true)
    end

    -- FrameScript.CreateWindow is nullable. Only a fixture with extra displays can create one.
    def("CreateWindow", function(popupStyle, topMost)
        local screen = S() and S().screen
        if screen and screen.allowWindows then return env.state9.createWindow(st, popupStyle, topMost) end
    end)

    -- SlashCommands, GameDialogDefs and the client event handlers connect these
    -- requests to the stock dialogs. The fixture leaves the session running.
    local function requestExit(kind, event)
        if st.exitRequest then return end
        st.exitRequest = { kind = kind }
        fire(event)
    end
    local function forceExit(kind)
        if st.exitRequest and st.exitRequest.forced then return end
        st.exitRequest = { kind = kind, forced = true }
    end
    def("Logout", function() requestExit("logout", "PLAYER_CAMPING") end)
    def("Quit", function() requestExit("quit", "PLAYER_QUITING") end)
    def("ForceLogout", function() forceExit("logout") end)
    def("ForceQuit", function() forceExit("quit") end)
    def("CancelLogout", function()
        if not st.exitRequest or st.exitRequest.forced then return end
        st.exitRequest = nil
        fire("LOGOUT_CANCEL")
    end)

    -- Both clients' Blizzard_SharedXML/NineSlice.lua. Layouts can omit pieces.
    if not env.uiSource then
        local border = {"TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
            "TopEdge", "BottomEdge", "LeftEdge", "RightEdge"}
        def("NineSlicePanelMixin.SetBorderColor", function(self, r, g, b, a)
            for _, name in ipairs(border) do
                if self[name] then self[name]:SetVertexColor(r, g, b, a or 1) end
            end
        end)
        def("NineSlicePanelMixin.GetBorderColor", function(self)
            for _, name in ipairs(border) do
                if self[name] then return self[name]:GetVertexColor() end
            end
        end)
        def("NineSlicePanelMixin.SetCenterColor", function(self, r, g, b, a)
            if self.Center then self.Center:SetVertexColor(r, g, b, a or 1) end
        end)
        def("NineSlicePanelMixin.GetCenterColor", function(self)
            if self.Center then return self.Center:GetVertexColor() end
        end)
        def("NineSlicePanelMixin.SetVertexColor", function(self, ...)
            self:SetCenterColor(...)
            self:SetBorderColor(...)
        end)
        def("NineSlicePanelMixin.GetFrameLayoutType", function(self)
            return self.layoutType or self:GetParent().layoutType
        end)
        def("NineSlicePanelMixin.GetFrameLayoutTextureKit", function(self)
            return self.layoutTextureKit or self:GetParent()[self.atlasKey or "layoutTextureKit"]
        end)
        def("NineSlicePanelMixin.SetBlendMode", function(self, mode, excluded)
            for _, name in ipairs(border) do
                if self[name] and not (excluded and excluded[name]) then self[name]:SetBlendMode(mode) end
            end
            if self.Center and not (excluded and excluded.Center) then self.Center:SetBlendMode(mode) end
        end)
        def("NineSlicePanelMixin.SetBorderBlendMode", function(self, mode)
            self:SetBlendMode(mode, { Center = true })
        end)
        def("NineSliceUtil.DisableSharpening", function(container)
            local function disable(name)
                local piece = container.GetNineSlicePiece and container:GetNineSlicePiece(name) or container[name]
                if not piece then
                    piece = container:CreateTexture()
                    container[name] = piece
                end
                piece:SetTexelSnappingBias(0)
                piece:SetSnapToPixelGrid(false)
            end
            for _, name in ipairs(border) do disable(name) end
            disable("Center")
        end)

        -- Blizzard_SharedXML/SharedTooltipTemplates.lua. The tooltip delegates to its child.
        def("TooltipBackdropTemplateMixin.TooltipBackdropOnLoad", function(self)
            _G.NineSliceUtil.DisableSharpening(self.NineSlice)
            local r, g, b = (self.backdropColor or _G.TOOLTIP_DEFAULT_BACKGROUND_COLOR):GetRGB()
            self:SetBackdropColor(r, g, b, self.backdropColorAlpha or 1)
            if self.backdropBorderColor then
                r, g, b = self.backdropBorderColor:GetRGB()
                self:SetBackdropBorderColor(r, g, b, self.backdropBorderColorAlpha or 1)
            end
        end)
        def("TooltipBackdropTemplateMixin.SetBackdropColor", function(self, ...) self.NineSlice:SetCenterColor(...) end)
        def("TooltipBackdropTemplateMixin.GetBackdropColor", function(self) return self.NineSlice:GetCenterColor() end)
        def("TooltipBackdropTemplateMixin.SetBackdropBorderColor", function(self, ...) self.NineSlice:SetBorderColor(...) end)
        def("TooltipBackdropTemplateMixin.GetBackdropBorderColor", function(self) return self.NineSlice:GetBorderColor() end)
        def("TooltipBackdropTemplateMixin.SetBorderBlendMode", function(self, mode) self.NineSlice:SetBorderBlendMode(mode) end)

        -- Blizzard_SharedXML/Backdrop.lua. The edge file has eight equal strips, inset
        -- by half a texel on each side. Horizontal edges use the rotated coordinates.
        local strips = {"LeftEdge", "RightEdge", "TopEdge", "BottomEdge", "TopLeftCorner", "TopRightCorner",
            "BottomLeftCorner", "BottomRightCorner"}
        def("BackdropTemplateMixin.SetupTextureCoordinates", function(self)
            local edge, scale = self:GetEdgeSize(), self:GetEffectiveScale()
            local w, h = self:GetWidth() * scale, self:GetHeight() * scale
            local x, y = math.max(0, w / edge - 2.0625), math.max(0, h / edge - 2.0625)
            for i, name in ipairs(strips) do
                local t = self[name]
                if t then
                    local left, right = (i - 1) / 8 + 1/128, i / 8 - 1/128
                    if i == 3 or i == 4 then
                        t:SetTexCoord(left,x, right,x, left,.0625, right,.0625)
                    else
                        local bottom = i <= 2 and y or .9375
                        t:SetTexCoord(left,.0625, left,bottom, right,.0625, right,bottom)
                    end
                end
            end
            if self.Center then
                local info = self.backdropInfo
                local size = info.tileSize and info.tileSize ~= 0 and info.tileSize or edge
                local u, v = info.tile and w / size or 1, info.tile and h / size or 1
                self.Center:SetTexCoord(0,0, 0,v, u,0, u,v)
            end
        end)
        def("BackdropTemplateMixin.OnBackdropSizeChanged", function(self)
            if self.backdropInfo then self:SetupTextureCoordinates() end
        end)
        def("BackdropTemplateMixin.SetupPieceVisuals", function(self, piece, setup)
            local name, info = setup.pieceName, self.backdropInfo
            if name == "Center" then
                piece:SetTexture(info.bgFile, info.tile, info.tile)
                piece:SetSize(0, 0)
            else
                local edge, tile = self:GetEdgeSize(), info.tileEdge ~= false
                piece:SetTexture(info.edgeFile, tile, tile)
                piece:SetSize((name == "TopEdge" or name == "BottomEdge") and 0 or edge,
                    (name == "LeftEdge" or name == "RightEdge") and 0 or edge)
            end
        end)
        def("BackdropTemplateMixin.SetBorderBlendMode", function(self, mode)
            if not self.backdropInfo then return end
            for _, name in ipairs(border) do if self[name] then self[name]:SetBlendMode(mode) end end
        end)
    end

    if client == "forever" then
        -- UITimerDocumentation, TimedSignalMapAPI and Shared. TimerUtil uses this
        -- at load time to create the private aura button callback map.
        def("C_Timer.NewTimedSignalMap", function(callback)
            assert(type(callback) == "function", "expected a callback")
            local map, pending, count = {}, {}, 0
            function map:CancelSignal(key)
                if pending[key] then
                    pending[key].timer:Cancel()
                    pending[key], count = nil, count - 1
                end
            end
            function map:CancelAllSignals()
                for key in pairs(pending) do self:CancelSignal(key) end
            end
            function map:HasSignal(key) return pending[key] ~= nil end
            function map:GetSignalCount() return count end
            function map:GetSignalTime(key) return pending[key] and pending[key].time end
            function map:GetNextSignal()
                local key, time
                for k, row in pairs(pending) do
                    if not time or row.time < time then key, time = k, row.time end
                end
                return key, time
            end
            function map:SignalAt(key, time)
                assert(type(key) == "number" and key % 1 == 0 and type(time) == "number", "expected integer key and time")
                self:CancelSignal(key)
                local timer = _G.C_Timer.NewTimer(math.max(0, time - _G.GetTime()), function()
                    pending[key], count = nil, count - 1
                    callback(key)
                end)
                pending[key], count = {timer = timer, time = time}, count + 1
            end
            function map:SignalAfter(key, seconds) self:SignalAt(key, _G.GetTime() + seconds) end
            return map
        end)

        -- AuraContainerUtilDocumentation. Build fresh option structures before
        -- Blizzard_AuraContainerUtil applies them to its private tooltip.
        local function offsets(t)
            t = t or {}
            return {left = t.left or 0, right = t.right or 0, top = t.top or 0, bottom = t.bottom or 0}
        end
        local function color(c)
            if c then return _G.CreateColor(c.r, c.g, c.b, c.a) end
        end
        local function panel(t)
            return {anchorOffsets = offsets(t.anchorOffsets), borderColor = color(t.borderColor), centerColor = color(t.centerColor)}
        end
        def("C_AuraContainerUtil.ProcessAuraTooltipBackdropOptions", function(t)
            local out, b = panel(t), t.backdropInfo
            out.backdropInfo = {bgFile = b.bgFile, edgeFile = b.edgeFile, edgeSize = b.edgeSize, tile = b.tile,
                tileEdge = b.tileEdge, tileSize = b.tileSize, insets = b.insets and offsets(b.insets)}
            return out
        end)
        def("C_AuraContainerUtil.ProcessAuraTooltipNineSliceOptions", function(t)
            local out = panel(t)
            assert(type(t.layoutName) == "string", "expected a layout name")
            out.layoutName = t.layoutName
            return out
        end)
        def("C_AuraContainerUtil.ProcessAuraTooltipTextureSliceOptions", function(t)
            assert(type(t.asset) == "number" or type(t.asset) == "string", "expected a texture asset")
            return {asset = t.asset, anchorOffsets = offsets(t.anchorOffsets), color = color(t.color),
                drawLayer = t.drawLayer, drawLayerSublevel = t.drawLayerSublevel or 0,
                sliceMode = t.sliceMode, sliceMargins = t.sliceMargins and offsets(t.sliceMargins)}
        end)

        -- Blizzard_AuraButtonTooltip.xml keeps this tooltip in the secure environment.
        function st.getAuraTooltip()
            if not st.auraButtonTooltip then
                local tip = _G.CreateFrame("GameTooltip", nil, _G.UIParent)
                tip.NineSlice = _G.Mixin(_G.CreateFrame("Frame", nil, tip), _G.NineSlicePanelMixin)
                tip.NineSlice.layoutType = "TooltipDefaultLayout"
                tip.NineSlice:OnLoad()
                st.auraButtonTooltip = tip
            end
            return st.auraButtonTooltip
        end
        -- The late UI pass installs Blizzard's secure delegates when configured.
        if not env.uiSource then
            -- Blizzard_AuraContainerShared. Keep the same formatter across requests.
            local formatter
            def("AuraContainerInbound.GetDefaultAuraDurationFormatter", function()
                if formatter then return formatter end
                local curve, band = _G.C_CurveUtil.CreateCurve(), _G.Enum.SecondsFormatterInterval
                curve:SetType(_G.Enum.LuaCurveType.Step)
                curve:AddPoint(0, band.Seconds)
                curve:AddPoint(91, band.Minutes)
                curve:AddPoint(5401, band.Hours)
                curve:AddPoint(129601, band.Days)
                formatter = _G.C_StringUtil.CreateSecondsFormatter()
                formatter:SetDefaultAbbreviation(_G.Enum.SecondsFormatterAbbreviation.OneLetter)
                formatter:SetRounding(_G.Enum.SecondsFormatterRounding.Truncate)
                formatter:SetCanRoundUpLastUnit(true)
                formatter:SetMinInterval(band.Seconds)
                formatter:SetMaxIntervalCurve(curve)
                formatter:SetDesiredUnitCount(1)
                return formatter
            end)
            -- Blizzard_AuraContainerUtil and Blizzard_AuraContainerInbound. Each new
            -- style reuses its own region and clears the other two.
            local function clear()
                local tip = st.getAuraTooltip()
                local b, t, n = tip.BackdropContainer, tip.TextureSliceBackground, tip.NineSlice
                if b then
                    b:SetBackdropBorderColor(1, 1, 1, 1); b:SetBackdropColor(1, 1, 1, 1)
                    b:ClearBackdrop(); b:ClearAllPoints(); b:Hide()
                end
                if t then
                    t:SetDrawLayer("BACKGROUND", 0); t:SetVertexColor(1, 1, 1, 1)
                    t:SetTexture(nil); t:ClearTextureSlice(); t:ClearAllPoints(); t:Hide()
                end
                n:SetVertexColor(1, 1, 1, 1); n:ClearAllPoints(); n:Hide()
                return tip
            end
            local function anchor(region, tip, o)
                region:SetPoint("TOPLEFT", tip, o.left, o.top)
                region:SetPoint("BOTTOMRIGHT", tip, o.right, o.bottom)
            end
            def("AuraContainerInbound.SetTooltipBackdrop", function(options)
                local o = _G.C_AuraContainerUtil.ProcessAuraTooltipBackdropOptions(options)
                assert(o.backdropInfo.bgFile or o.backdropInfo.edgeFile, "expected a non-nil value for either bgFile or edgeFile")
                local tip = clear()
                local b = tip.BackdropContainer or _G.CreateFrame("Frame", nil, tip, "BackdropTemplate")
                tip.BackdropContainer = b
                b:SetUsingParentLevel(true)
                anchor(b, tip, o.anchorOffsets)
                b:SetBackdrop(o.backdropInfo)
                if o.borderColor then b:SetBackdropBorderColor(o.borderColor:GetRGBA()) end
                if o.centerColor then b:SetBackdropColor(o.centerColor:GetRGBA()) end
                b:Show()
            end)
            def("AuraContainerInbound.SetTooltipTextureSlice", function(options)
                local o = _G.C_AuraContainerUtil.ProcessAuraTooltipTextureSliceOptions(options)
                local tip = clear()
                local t = tip.TextureSliceBackground or tip:CreateTexture(nil, "BACKGROUND")
                tip.TextureSliceBackground = t
                anchor(t, tip, o.anchorOffsets)
                if not _G.CheckSetAtlas(t, o.asset) then t:SetTexture(o.asset) end
                local m = o.sliceMargins
                if m then t:SetTextureSliceMargins(m.left, m.top, m.right, m.bottom) end
                if o.sliceMode then t:SetTextureSliceMode(o.sliceMode) end
                if o.color then t:SetVertexColor(o.color:GetRGBA()) end
                if o.drawLayer then t:SetDrawLayer(o.drawLayer, o.drawLayerSublevel) end
                t:Show()
            end)
            def("AuraContainerInbound.SetTooltipNineSlice", function(options)
                local o = _G.C_AuraContainerUtil.ProcessAuraTooltipNineSliceOptions(options)
                local tip = clear()
                local n = tip.NineSlice
                anchor(n, tip, o.anchorOffsets)
                n.layoutType = o.layoutName
                n:OnLoad()
                if o.borderColor then n:SetBorderColor(o.borderColor:GetRGBA()) end
                if o.centerColor then n:SetCenterColor(o.centerColor:GetRGBA()) end
                n:Show()
            end)
            def("AuraContainerInbound.ResetTooltipStyle", function()
                _G.AuraContainerInbound.SetTooltipNineSlice({layoutName = "TooltipDefaultLayout", centerColor = _G.TOOLTIP_DEFAULT_BACKGROUND_COLOR})
            end)
        end
    end

    -- StringUtilDocumentation.lua. MathUtil.lua defines Round on Era and aliases math.round on Forever.
    local function integerText(value) return value == 0 and "0" or ("%.0f"):format(value) end
    def("C_StringUtil.FloorToNearestString", function(value) return integerText(math.floor(value)) end)
    def("C_StringUtil.RoundToNearestString", function(value) return integerText(_G.Round(value)) end)
    def("C_StringUtil.RemoveContiguousSpaces", function(text, limit)
        local count = math.max(0, math.floor(limit))
        return (text:gsub(" +", function(run) return run:sub(1, count) end))
    end)
    -- UIFileAssetAPIDocumentation.lua distinguishes shipped assets from known loose files.
    -- IsKnownFile checks the filesystem only under a configured addon root (fake_defaults.lua).
    def("C_UIFileAsset.GetFileID", function(asset)
        if type(asset) == "number" then return asset end
        return _G.GetFileIDFromPath(asset)
    end)
    def("C_UIFileAsset.IsLooseFile", function(asset)
        if type(asset) ~= "string" or not env.addonsRoot or not env.io then return false end
        local path = asset:gsub("\\", "/")
        if not path:match("^[Ii]nterface/[Aa]dd[Oo]ns/[^/]+/.+") or path:sub(-1) == "/" then return false end
        return _G.C_UIFileAsset.IsKnownFile(path)
    end)
    -- Quoted pipe pairs are literal. Consume complete tags without interpreting their payload as text.
    local function strip(text, looseOnly, color, brackets, newlines, atlases, textures)
        local out, pos, link = {}, 1, false
        while pos <= #text do
            local i = text:find("|", pos, true) or (#text + 1)
            local plain = text:sub(pos, i - 1)
            if not looseOnly and not brackets then plain = plain:gsub("[%[%]]", "") end
            out[#out + 1] = plain
            if i > #text then break end
            local code = text:sub(i + 1, i + 1)
            local last, remove
            if code == "|" then last = i + 1
            elseif code == "T" then
                local _, stop, asset = text:find("^|T([^:|]+)[^|]*|t", i)
                last = stop
                if last then
                    if looseOnly then remove = _G.C_UIFileAsset.IsLooseFile(asset)
                    else remove = not textures end
                end
            elseif not looseOnly then
                if code == "A" then
                    local _, stop = text:find("^|A[^|]*|a", i)
                    if stop then last, remove = stop, not atlases end
                elseif code == "H" then
                    local _, stop = text:find("^|H[^|]*|h", i)
                    if stop and text:find("|h", stop + 1, true) then last, remove, link = stop, true, true end
                elseif code == "h" and link then last, remove, link = i + 1, true, false
                elseif code == "c" then
                    local token = text:match("^|c%x%x%x%x%x%x%x%x", i) or text:match("^|cn[%w_]+:", i)
                    if token then last, remove = i + #token - 1, not color end
                elseif code == "r" and not color or code == "n" and newlines then
                    last, remove = i + 1, true
                end
            end
            pos = (last or i) + 1
            if not remove then out[#out + 1] = text:sub(i, pos - 1) end
        end
        return table.concat(out)
    end
    def("C_StringUtil.StripHyperlinks", function(text, ...) return strip(text, false, ...) end, true)
    def("C_StringUtil.StripTextureMarkupForLooseFiles", function(text) return strip(text, true) end)
    -- TextureInfoGenerator sends an atlas name here. Only its file branch calls CopyToClipboard.
    def("HandleAtlasMemberCommand", function(name, ...)
        if type(name) == "string" and name ~= "" and select("#", ...) == 0 then
            S().atlasMemberRequest = name
        end
    end)
    -- OsDocumentation.lua and ScrollingMessageFrame.lua use the copied text length.
    def("CopyToClipboard", function(text, removeMarkup)
        assert(type(text) == "string", "CopyToClipboard: expected text")
        assert(removeMarkup == nil or type(removeMarkup) == "boolean", "CopyToClipboard: expected boolean for removeMarkup")
        if removeMarkup then text = strip(text, false, false, true) end
        S().clipboardText = text
        return #text
    end)
    -- StringUtilDocumentation. Consume complete UTF-8 scalars only. Invalid
    -- leading bytes and stray continuation bytes each receive their own escape.
    def("C_StringUtil.EscapeDecimalNonPrintables", function(text)
        local parts, start, i = {}, 1, 1
        while i <= #text do
            local a, b, c, d = text:byte(i, i + 3)
            local n = 0
            if a < 128 then
                if a == 9 or a == 10 or a == 13 or (a >= 32 and a < 127) then n = 1 end
            elseif b and b >= 128 and b <= 191 then
                if a >= 194 and a <= 223 then n = 2
                elseif c and c >= 128 and c <= 191 then
                    if a >= 224 and a <= 239 and (a ~= 224 or b >= 160) and (a ~= 237 or b < 160) then n = 3
                    elseif d and d >= 128 and d <= 191 and a >= 240 and a <= 244
                        and (a ~= 240 or b >= 144) and (a ~= 244 or b < 144) then n = 4 end
                end
            end
            if n == 0 then
                parts[#parts + 1] = text:sub(start, i - 1)
                parts[#parts + 1] = ("\\%03d"):format(a)
                start, n = i + 1, 1
            end
            i = i + n
        end
        if start == 1 then return text end
        parts[#parts + 1] = text:sub(start)
        return table.concat(parts)
    end)
    def("C_StringUtil.EscapeQuotedCodes", function(text) return (text:gsub("|", "||")) end)
    def("C_StringUtil.EscapeLuaFormatString", function(text) return (text:gsub("%%", "%%%%")) end)
    def("C_StringUtil.EscapeLuaPatterns", function(text) return (text:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")) end)
    -- RestrictedExecution copies GetFrameMetatable().__index. Use the same method table as CreateFrame.
    def("GetFrameMetatable", function() return st.frames.meta8.frame or getmetatable(_G.UIParent) end)
    def("GetButtonMetatable", function() return env.sharedMeta(st.frames, "Button") end)
    -- SlashCommands checks type and visibility restrictions after resolving the name.
    do
        local clicks = {}
        def("GetClickFrame", function(name)
            if type(name) ~= "string" or name == "" then return nil end
            if clicks[name] then return clicks[name] end
            local frame = rawget(_G, name)
            if d["C_Widget.IsWidget"](frame) and st.frames.widgetName(frame) == name and call("C_Widget.IsFrameWidget", frame) then
                clicks[name] = frame
                return frame
            end
        end)
    end
    def("C_Widget.IsWidget", function(o) return type(o) == "table" and rawget(o, "_frames8") == st.frames end)
    -- Both censuses expose IsVisible on region types, including hidden frames.
    def("C_Widget.IsRenderableWidget", function(...)
        if select("#", ...) ~= 1 then
            if st.onEmpty then st.onEmpty("C_Widget.IsRenderableWidget", ...) end
            return
        end
        if st.onChosen then st.onChosen("C_Widget.IsRenderableWidget") end
        local object = ...
        return d["C_Widget.IsWidget"](object) and env.isRegion(object)
    end)
    local limitedInput
    -- UISystemVisibilityManager, LimitedInput, InterfaceFileManifest and CurveUtil documentation.
    -- Keep the typed fallback for absent fixtures. The stock data and idle policies are unmeasured. (gap M14)
    do
        local capi = st.capi
        local function fallback(path, value, ...)
            if st.onDefault then st.onDefault(path, ...) end
            return value
        end
        local function booleanMap(name, path, max, event)
            local values = {}
            capi.areas[name] = function(input)
                assert(input == false or type(input) == "table", name .. " needs a table or false")
                local nextValues = {}
                for id, value in pairs(input or {}) do
                    assert(type(id) == "number" and id >= 0 and id <= max and id % 1 == 0 and type(value) == "boolean",
                        name .. " needs enum IDs mapped to booleans")
                    nextValues[id] = value
                end
                local previous = values
                values = nextValues
                -- InGameNavigation (0) is the only documented UISystemType.
                if event and (previous[0] == true) ~= (values[0] == true) then
                    return {{ event, n = 1 }}
                end
            end
            def(path, function(id)
                if values[id] ~= nil then return values[id] end
                return fallback(path, false, id)
            end)
            return function() return values end
        end
        booleanMap("systemVisibility", "C_SystemVisibilityManager.IsSystemVisible", 0, "SYSTEM_VISIBILITY_CHANGED")
        limitedInput = booleanMap("limitedInput", "C_LimitedInput.LimitedInputAllowed", 3)

        local interfaceArtFiles
        capi.areas.interfaceArtFiles = function(input)
            if input == false then interfaceArtFiles = nil; return end
            assert(type(input) == "table", "interfaceArtFiles needs an ordered list of strings or false")
            local files, length = {}, #input
            for i, name in pairs(input) do
                assert(type(i) == "number" and i >= 1 and i <= length and i % 1 == 0 and type(name) == "string",
                    "interfaceArtFiles needs an ordered list of strings")
                files[i] = name
            end
            for i = 1, length do assert(files[i] ~= nil, "interfaceArtFiles cannot have holes") end
            interfaceArtFiles = files
        end
        def("C_InterfaceFileManifest.GetInterfaceArtFiles", function()
            if not interfaceArtFiles then return fallback("C_InterfaceFileManifest.GetInterfaceArtFiles", {}) end
            local files = {}
            for i, name in ipairs(interfaceArtFiles) do files[i] = name end
            return files
        end)

        local gameCurves = {}
        local function finite(value)
            return type(value) == "number" and value > -math.huge and value < math.huge
        end
        capi.areas.gameCurves = function(input)
            assert(input == false or type(input) == "table", "gameCurves needs a table or false")
            local curves = {}
            for id, points in pairs(input or {}) do
                assert(finite(id) and type(points) == "table", "gameCurves needs numeric IDs mapped to sample tables")
                local samples = {}
                for x, y in pairs(points) do
                    assert(finite(x) and finite(y), "gameCurves sample coordinates must be finite numbers")
                    samples[x] = y
                end
                curves[id] = samples
            end
            gameCurves = curves
        end
        def("C_CurveUtil.EvaluateGameCurve", function(id, x)
            local samples = gameCurves[id]
            if samples and samples[x] ~= nil then return samples[x] end
            return fallback("C_CurveUtil.EvaluateGameCurve", 0, id, x)
        end)
    end
    -- SystemDocumentation returns ScriptRegions, including ones that do not receive mouse clicks.
    def("C_System.GetFrameStack", function() return env.state9.mouseFoci(true) end, true)
    -- Recorded atlas rows are applied last and take priority over fixture metadata.
    def("C_Texture.GetAtlasElements", function()
        local names, seen = {}, {}
        for name in pairs(env.recorded and env.recorded.atlases or {}) do names[#names + 1], seen[name:lower()] = name, true end
        for name, row in pairs(st.capi.get().textures.atlases or {}) do
            if row and not seen[name:lower()] then names[#names + 1], seen[name:lower()] = name, true end
        end
        table.sort(names)
        return names
    end, true)

    ---------------------------------------------------------------- sounds and portraits
    -- API GetSoundEntryCount returns the optional number of entries for a sound kit ID.
    def("GetSoundEntryCount", function(kitID) return (area("sounds").entryCounts or {})[kitID] end)
    -- wiki: API StopSound(soundHandle [, fadeoutTime]): the handle PlaySound gave. The area keeps the handles stopped and their fade times.
    def("StopSound", function(handle, fade)
        if type(handle) ~= "number" then return end
        area("sounds").stopped = area("sounds").stopped or {}
        area("sounds").stopped[handle] = fade or 0
        st.activeSounds[handle] = nil
    end)
    def("C_Sound.IsPlaying", function(h) return st.activeSounds[h] ~= nil end)
    def("C_Sound.GetSoundScaledVolume", function(h)
        local sound = st.activeSounds[h]
        return sound and sound.volume or 0
    end)
    def("Sound_GameSystem_RestartSoundSystem", function() st.activeSounds = {} end)
    -- Both clients' Blizzard_SettingsDefinitions_Shared/Audio.lua enumerates game output drivers from zero.
    for _, kind in ipairs({ "Input", "Output" }) do
        local key = kind:lower() .. "Drivers"
        for _, system in ipairs({ "Sound_GameSystem_", "Sound_ChatSystem_" }) do
            def(system .. "GetNum" .. kind .. "Drivers", function() return #(area("sounds")[key] or {}) end)
            def(system .. "Get" .. kind .. "DriverNameByIndex", function(i)
                return (area("sounds")[key] or {})[i + 1]
            end)
        end
    end
    -- Classic InterfaceOverrides uses independent, initially checked display proxies.
    for _, part in ipairs({ "Helm", "Cloak" }) do
        def("Showing" .. part, function() return area("gearVisibility")[part] ~= false end)
        def("Show" .. part, function(show)
            if type(show) == "boolean" then area("gearVisibility")[part] = show end
        end)
    end
    -- wiki: API SetPortraitTexture(textureObject, unit): the texture shows the unit's portrait, none for a unit that does not exist. Keyed by the texture.
    local portraits = {}
    def("SetPortraitTextureFromCreatureDisplayID", function(texture, id)
        if type(texture) ~= "table" or type(id) ~= "number" then return end
        portraits[texture] = { creatureDisplayID = id }
        area("portraits")[texture] = portraits[texture]
        if texture.SetTexCoord then texture:SetTexCoord(0, 1, 0, 1) end
    end)
    def("SetPortraitTexture", function(texture, unit)
        if type(texture) ~= "table" then return end
        if call("UnitExists", unit) then
            portraits[texture] = { unit = unit, guid = call("UnitGUID", unit) }
            if texture.SetTexCoord then texture:SetTexCoord(0, 1, 0, 1) end
        else
            portraits[texture] = nil
        end
        area("portraits")[texture] = portraits[texture]
    end)
    -- wiki: API SetPortraitToTexture(texture, asset): shows a texture file or id as the portrait, the whole image.
    def("SetPortraitToTexture", function(texture, asset)
        if type(texture) ~= "table" then return end
        portraits[texture] = nil
        if texture.SetTexture then texture:SetTexture(asset) end
        if texture.SetTexCoord then texture:SetTexCoord(0, 1, 0, 1) end
        area("portraits")[texture] = nil
    end)

    ---------------------------------------------------------------- specialization and talents (the tabs of the character state)
    -- The role of each specialization by class, in the order of the specialization index (wiki: API GetSpecializationRole, GetSpecializationInfoForClassID).
    local ROLES = {
        WARRIOR = { "DAMAGER", "DAMAGER", "TANK" }, PALADIN = { "HEALER", "TANK", "DAMAGER" }, HUNTER = { "DAMAGER", "DAMAGER", "DAMAGER" },
        ROGUE = { "DAMAGER", "DAMAGER", "DAMAGER" }, PRIEST = { "HEALER", "HEALER", "DAMAGER" }, DEATHKNIGHT = { "TANK", "DAMAGER", "DAMAGER" },
        SHAMAN = { "DAMAGER", "DAMAGER", "HEALER" }, MAGE = { "DAMAGER", "DAMAGER", "DAMAGER" }, WARLOCK = { "DAMAGER", "DAMAGER", "DAMAGER" },
        MONK = { "TANK", "HEALER", "DAMAGER" }, DRUID = { "DAMAGER", "DAMAGER", "TANK", "HEALER" }, DEMONHUNTER = { "DAMAGER", "TANK" },
        EVOKER = { "DAMAGER", "HEALER", "DAMAGER" },
    }
    -- Classic Era's druid has Balance, Feral Combat and Restoration; its trees have no tank flag, so only the caster and healer tabs answer a role.
    local ERA_ROLES = { DRUID = { "DAMAGER", "DAMAGER", "HEALER" } }
    local function tabs() local s = S(); return s and s.talents and s.talents.tabs or {} end
    local function specIndex(i)
        if type(i) == "number" then return i end
        return call("C_SpecializationInfo.GetSpecialization") or call("GetPrimaryTalentTree")
    end
    def("GetSpecializationRole", function(index, inspect)
        if client == "forever" and inspect then return 0 end -- measured
        local i = specIndex(index)
        if not i then return nil end
        local tab = tabs()[i]
        if tab and tab.role then return tab.role end
        if client == "forever" and not tab and i > call("GetNumSpecializations") then return end
        local class = select(2, call("UnitClass", "player"))
        local list = (client == "era" and ERA_ROLES[class]) or ROLES[class]
        return list and list[i] or nil
    end)
    -- wiki: API GetNumSpecializations: the number of specializations of the player's class (the talent tabs the state holds, else the class count).
    -- Era answers 0, and so does Forever for an inspected unit (a true first argument; measured).
    def("GetNumSpecializations", function(...)
        if client == "era" or (...) then return 0 end
        local n = #tabs()
        if n > 0 then return n end
        local classID = select(3, call("UnitClass", "player"))
        return call("C_SpecializationInfo.GetNumSpecializationsForClassID", classID) or 0
    end)
    -- wiki: API GetTalentGroupRole(group): the role of the specialization the group has spent the most points in; the state keeps one set of points.
    def("GetTalentGroupRole", function(group)
        local g = tonumber(group)
        if g and g ~= (call("GetActiveTalentGroup") or 1) then return nil end
        local best, most = nil, 0
        for i, tab in ipairs(tabs()) do
            local n = 0
            for _, x in ipairs(tab.talents or {}) do n = n + (x.rank or 0) end
            if n > most then best, most = i, n end
        end
        local s = S()
        return call("GetSpecializationRole", s and s.talents and s.talents.selectedSpec or best)
    end)
    -- wiki: API GetTalentInfoByID(talentID [, specGroup]): found in the tabs by the talent's id; nothing for an id the state lacks.
    def("GetTalentInfoByID", function(id)
        for ti, tab in ipairs(tabs()) do
            for i, t in ipairs(tab.talents or {}) do
                if t.id == id or t.talentID == id then
                    return t.id or id, t.name, t.icon or t.texture, (t.rank or 0) > 0, true, t.spellID, t.tier, t.column, ti, i
                end
            end
        end
    end)
    ---------------------------------------------------------------- unit state
    -- wiki: API UnitGetDetailedHealPrediction(unit [, healer]): the heals on their way, own and others', the absorbs, from the unit's state.
    def("UnitGetDetailedHealPrediction", function(unit, healer)
        local total = call("UnitGetIncomingHeals", unit) or 0
        local mine = healer and call("UnitGetIncomingHeals", unit, healer) or 0
        local absorb = call("UnitGetTotalAbsorbs", unit) or 0
        local healAbsorb = call("UnitGetTotalHealAbsorbs", unit) or 0
        return mine, math.max(0, total - mine), absorb, healAbsorb, 1
    end)
    -- CTProbe: absent units return nil. The idle player returned 0 on Era and 1 on Forever.
    def("UnitBattlePetLevel", function(unit)
        if not call("UnitExists", unit) then return nil end
        local battle = call("C_PetBattles.IsInBattle")
        if battle then return call("UnitLevel", unit) or 0 end
        if client == "forever" and unit == "player" then return 1 end
        return 0
    end, true)
    -- wiki: API UnitSelectionType(unit [, useExtendedColors]): 0 hostile, 1 unfriendly, 2 neutral, 3 friendly, 4 player (5 with extended colors), 6 party,
    -- 9 dead (extended only); a unit that does not exist answers 4 (5 extended). The reaction is the unit's UnitReaction toward the player.
    local function selectionType(unit, extended)
        if not call("UnitExists", unit) then return extended and 5 or 4 end
        local isPlayer = call("UnitIsUnit", unit, "player")
        if extended and not isPlayer and call("UnitIsDeadOrGhost", unit) then return 9 end
        if isPlayer or call("UnitIsUnit", unit, "pet") then return extended and 5 or 4 end
        if call("UnitInParty", unit) or call("UnitInRaid", unit) then return 6 end
        local reaction = call("UnitReaction", unit, "player")
        if not reaction then return call("UnitCanAttack", "player", unit) and 0 or 3 end
        if reaction <= 2 then return 0 elseif reaction == 3 then return 1 elseif reaction == 4 then return 2 end
        return 3
    end
    -- wiki: API UnitSelectionColor examples give player 0,0,1 and a friendly NPC 0,1,0; the rest are the red, orange, yellow and grey of the circle types
    -- Measured (CTProbe v19, Era 1.15.9 and Forever 1.60.1, gap U6): a friendly NPC 0,1,0; a neutral, tapped or dead mob 1,1,0 (type 2); the player 0,0,1 and, with
    -- extended colors, 0.37647059559822, 0.37647059559822, 1; a dead mob with extended colors the grey 0.50196081399918. Measured (CTProbe v20,
    -- Era 1.15.9 and Forever 1.60.1, gap U6): a hostile mob (reaction 2) is type 0 and red 1,0,0; an attackable neutral mob (reaction 4) is type 2 and 1,1,0.
    -- Orange (unfriendly) and party blue are chosen (gap U6): no unfriendly mob was read (the colors sit in HighlightColor.db2, which no census holds).
    -- The pet answers the player's blue (CTProbe values, both clients).
    local SELECTION_COLORS = { [0] = { 1, 0, 0 }, { 1, 0.5, 0 }, { 1, 1, 0 }, { 0, 1, 0 }, { 0, 0, 1 }, { 0.37647059559822, 0.37647059559822, 1 }, { 0.667, 0.667, 1 }, nil, nil,
        { 0.50196081399918, 0.50196081399918, 0.50196081399918 } }
    def("UnitSelectionType", function(unit, extended) return selectionType(unit, extended) end)
    def("UnitSelectionColor", function(unit, extended)
        local c = SELECTION_COLORS[selectionType(unit, extended)] or SELECTION_COLORS[4]
        return c[1], c[2], c[3], 1
    end)
    -- wiki: API UnitInBattleground(unit): the unit's place in the battleground raid, nil outside one (the scoreboard of the pvp area holds the raid).
    def("UnitInBattleground", function(unit)
        local s = S()
        local scores = s and s.pvp and s.pvp.scores
        local name = call("UnitName", unit)
        if not scores or not name then return nil end
        for i, row in ipairs(scores) do if row.name == name then return i end end
        return nil
    end)

    ---------------------------------------------------------------- the cursor and data requests
    -- wiki: API C_Spell.PickupSpell(spell): the spell goes onto the cursor when the character knows it.
    def("C_Spell.PickupSpell", function(spell)
        local s = S()
        local id = tonumber(spell)
        if not id and type(spell) == "string" then local info = call("C_Spell.GetSpellInfo", spell); id = info and info.spellID end
        if not s or not id then return end
        local known = call("IsSpellKnown", id) or call("C_SpellBook.IsSpellKnown", id)
        if not known then return end
        s.cursor = { type = "spell", id = id, index = 1, bookType = "spell" }
        fire("CURSOR_CHANGED")
    end)
    -- wiki: API C_Spell.RequestLoadSpellData: the data arrives with SPELL_DATA_LOAD_RESULT, true when the client has data for the spell.
    def("C_Spell.RequestLoadSpellData", function(spellID)
        if type(spellID) ~= "number" then return end
        local function respond()
            local info = call("C_Spell.GetSpellInfo", spellID)
            fire("SPELL_DATA_LOAD_RESULT", spellID, info ~= nil)
        end
        -- CTProbe M16 saw one OnUpdate before the spell result on Era 1.15.9.71313,
        -- and none on Forever 1.60.1.71346. Keep the observed frame order on the virtual clock.
        if client == "era" then later(function() later(respond) end) else later(respond) end
    end)
    -- Measured (CTProbe gaps M16, Forever 1.60.1.71346): C_QuestLog.RequestLoadQuestByID(1) answers nothing and QUEST_DATA_LOAD_RESULT(1, true) follows
    -- before the next OnUpdate, as the spell event does. Era has neither the function nor the event.
    def("C_QuestLog.RequestLoadQuestByID", function(questID)
        if type(questID) ~= "number" then return end
        -- M16 on Forever 71427 recorded five intervening updates. Capture the
        -- fixture at request time so unrelated quest changes cannot retime it.
        local delays = area("quests").loadFrames
        local remaining = delays and delays[questID] or 0
        local function respond()
            if remaining == 0 then return fire("QUEST_DATA_LOAD_RESULT", questID, true) end
            remaining = remaining - 1
            later(respond)
        end
        later(respond)
    end)
    -- An item goes through the fake client's item queue, as C_Item.RequestLoadItemDataByID does (measured, CTProbe v11: ITEM_DATA_LOAD_RESULT(id, true) comes
    -- after the call returns, also for an item that has data, and its data is cached from then on), so an addon that asks again for an uncached item stops.
    def("C_Item.RequestLoadItemData", function(item)
        local id
        if type(item) == "table" then id = call("C_Item.GetItemID", item)
        else id = call("C_Item.GetItemInfoInstant", item) end
        if id and st.requestItem then st.requestItem(id, true) end
    end)

    ---------------------------------------------------------------- the trainer (area trainer: { services = { { name, rank, category, cost } }, filter = {} })
    -- Blizzard_TrainerUI indexes the visible rows. A collapsed header or a disabled filter hides its services.
    local function trainerRows()
        local t = S() and S().trainer
        local rows, hidden = {}, false
        for _, r in ipairs(t and t.services or {}) do
            if r.category == "header" then hidden = r.expanded == false end
            if r.category == "header" or (not hidden and (not t.filter or t.filter[r.category] ~= false)) then rows[#rows + 1] = r end
        end
        return rows
    end
    local function service(i) return trainerRows()[tonumber(i)] end
    def("GetNumTrainerServices", function() return #trainerRows() end)
    def("GetTrainerGreetingText", function() local t = S().trainer; return t and t.greeting end)
    def("C_Trainer.GetTrainerType", function() local t = S().trainer; return t and t.trainerType end)
    -- TrainerUI's filter menu stores this preference independently of the open trainer.
    def("C_Trainer.GetCategorizeTrainerUI", function() return S().categorizeTrainerUI == true end)
    def("C_Trainer.SetCategorizeTrainerUI", function(value)
        if type(value) == "boolean" then S().categorizeTrainerUI = value end
    end)
    def("GetTrainerServiceInfo", function(i)
        local r = service(i)
        if not r then return end
        if lookup("C_Trainer.GetTrainerType") then return r.name, r.category, r.icon, r.requiredLevel, r.rank, r.skillLine or "" end
        return r.name, r.rank or (r.category == "header" and "" or nil), r.category, r.expanded ~= false and 1 or nil
    end)
    def("GetTrainerServiceLevelReq", function(i)
        local r = service(i)
        if r then return r.requiredLevel or 0 end
    end)
    def("GetTrainerServiceSkillReq", function(i)
        local r = service(i)
        if not r then return end
        local req = r.skillRequirement
        if req then return req.name, req.rank, req.met end
        return nil, 0, true
    end)
    def("GetTrainerServiceCost", function(i)
        local r = service(i)
        if not r then return end
        if r.isProfession == nil then return r.cost or 0 end
        return r.cost or 0, r.isProfession
    end)
    def("GetTrainerServiceDescription", function(i) local r = service(i); return r and r.description end)
    def("GetTrainerServiceIcon", function(i) local r = service(i); return r and r.icon end)
    -- Era Blizzard_TrainerUI.xml passes the selected visible service's link to HandleModifiedItemClick.
    def("GetTrainerServiceItemLink", function(i)
        local r = service(i)
        if r and r.category ~= "header" then return r.itemLink end
    end)
    -- Forever Blizzard_TrainerUI.lua reads the rank, cap and modifier for its status bar.
    def("GetTrainerTradeskillRankValues", function()
        local t = S().trainer
        if t and t.rank ~= nil then return t.rank, t.max, t.rankModifier or 0 end
    end)
    def("GetTrainerServiceSkillLine", function(i) local r = service(i); return r and r.skillLine end)
    def("GetTrainerServiceStepIndex", function()
        for i, r in ipairs(trainerRows()) do if r.step then return i end end
    end)
    def("GetTrainerServiceNumAbilityReq", function(i) local r = service(i); return r and #(r.abilities or {}) or 0 end)
    def("GetTrainerServiceAbilityReq", function(i, j)
        local r = service(i)
        local a = r and r.abilities and r.abilities[j]
        if a then return a.name, a.met == true end
    end)
    def("IsTrainerServiceLearnSpell", function(i)
        local r = service(i)
        if r then return r.learnSpell == true, r.petLearnSpell == true end
    end)
    def("SelectTrainerService", function(i)
        local r = service(i)
        if r and r.category ~= "header" then S().trainer.selected = r end
    end)
    def("GetTrainerSelectionIndex", function()
        for i, r in ipairs(trainerRows()) do if r == S().trainer.selected then return i end end
        return 0
    end)
    local function expand(i, value)
        local changed = false
        for n, r in ipairs(trainerRows()) do
            if (i == 0 or i == n) and r.category == "header" and (r.expanded ~= false) ~= value then
                r.expanded, changed = value, true
            end
        end
        if changed then fire("TRAINER_UPDATE") end
    end
    def("ExpandTrainerSkillLine", function(i) expand(i, true) end)
    def("CollapseTrainerSkillLine", function(i) expand(i, false) end)
    -- Both pins declare synchronous TRAINER_SHOW. The transition requires an explicit fixture.
    def("OpenTrainer", function(...)
        local t = S().trainer
        if select("#", ...) ~= 0 or not t or type(t.open) ~= "boolean" then
            if st.onEmpty then st.onEmpty("OpenTrainer", ...) end
            return
        end
        if st.onChosen then st.onChosen("OpenTrainer") end
        if not t.open then
            t.open = true
            fire("TRAINER_SHOW")
        end
    end)
    def("CloseTrainer", function()
        local trainer = S().trainer
        if not trainer then return end
        S().trainer = nil
        if not st.ensureTrainerHost or trainer.open then fire("TRAINER_CLOSED") end
    end)
    st.server.define("train", { -- tools/server-rules/trainer.md, Learn
        failures = { ["trainer-unreachable"] = true, ["not-your-trainer"] = true, ["not-available"] = true, ["not-enough-money"] = true },
        done = "learned", dead = "trainer-unreachable",
        stage = function(v, p)
            if p.service.category ~= "available" or st.server.gone[p.service] then return "not-available" end
            return st.server.kit.pay(v, p.service.cost or 0)
        end,
        accepted = function(p) st.server.gone[p.service] = true end,
        commit = function(p) p.service.category = "used" end,
        events = function() fire("TRAINER_UPDATE") end,
        failed = function(_, result) if result == "not-enough-money" then st.server.sayError("ERR_NOT_ENOUGH_MONEY") end end,
    })
    -- wiki: API BuyTrainerService(index): learns the service for its cost when it is available and the money is enough.
    def("BuyTrainerService", function(index)
        local s = S()
        local service = service(index)
        if st.server.on then
            if service and service.category ~= "header" then st.server.send("train", { service = service }, { index = index, name = service.name }) end
            return
        end
        if not service or service.category ~= "available" then return end
        local cost = service.cost or 0
        if (s.money or 0) < cost then return end
        s.money = (s.money or 0) - cost
        service.category = "used"
        fire("PLAYER_MONEY")
        fire("TRAINER_UPDATE")
    end)
    -- wiki: API SetTrainerServiceTypeFilter(type, enabled): the "available", "unavailable" and "used" filters; GetTrainerServiceTypeFilter reads them.
    def("SetTrainerServiceTypeFilter", function(kind, enabled)
        if type(kind) ~= "string" then return end
        area("trainer").filter = area("trainer").filter or {}
        area("trainer").filter[kind:lower()] = (enabled == 1 or enabled == true)
        fire("TRAINER_UPDATE")
    end)
    def("GetTrainerServiceTypeFilter", function(kind)
        local f = S() and S().trainer and S().trainer.filter
        local v = f and type(kind) == "string" and f[kind:lower()]
        if v == nil then return 1 end
        return v and 1 or 0
    end)

    ---------------------------------------------------------------- the Encounter Journal (area journal: { tiers = { { name, instances = { ... } } }, tier = 1 })
    -- instance = { id, name, description, bgImage, buttonImage1, loreImage, buttonImage2, dungeonAreaMapID, link, shouldDisplayDifficulty, mapID,
    -- isRaid, encounters = { { id, name, description, link, rootSectionID, creatures = { { id, name, description, displayInfo, iconImage } } } } }
    local function journal() return area("journal", function() return { tiers = {}, tier = 1 } end) end
    def("GetBaseDifficultyID", function(id) return (journal().baseDifficulties or {})[id] or id end)
    def("EJ_GetNumTiers", function() return #journal().tiers end)
    def("EJ_GetTierInfo", function(i) local t = journal().tiers[tonumber(i)]; if t then return t.name, t.link end end)
    local function instances(isRaid)
        local t = journal().tiers[journal().tier or 1]
        local out = {}
        for _, inst in ipairs(t and t.instances or {}) do
            if (inst.isRaid and true or false) == (isRaid and true or false) then out[#out + 1] = inst end
        end
        return out
    end
    local function instInfo(i)
        return i.id, i.name, i.description, i.bgImage, i.buttonImage1, i.loreImage, i.buttonImage2, i.dungeonAreaMapID, i.link,
            i.shouldDisplayDifficulty, i.mapID
    end
    def("EJ_GetInstanceByIndex", function(index, isRaid) local i = instances(isRaid)[tonumber(index)]; if i then return instInfo(i) end end)
    local function findInstance(id)
        for _, t in ipairs(journal().tiers) do for _, i in ipairs(t.instances or {}) do if i.id == id then return i end end end
    end
    def("EJ_GetInstanceInfo", function(id)
        local i = findInstance(id or journal().instanceID)
        if i then return i.name, i.description, i.bgImage, i.buttonImage1, i.loreImage, i.buttonImage2, i.dungeonAreaMapID, i.link, i.shouldDisplayDifficulty, i.mapID end
    end)
    local function findEncounter(id)
        for _, t in ipairs(journal().tiers) do
            for _, i in ipairs(t.instances or {}) do for _, e in ipairs(i.encounters or {}) do if e.id == id then return e, i end end end
        end
    end
    def("EJ_GetEncounterInfo", function(id)
        local e, i = findEncounter(id)
        if e then return e.name, e.description, id, e.rootSectionID, e.link, i.id, id, i.mapID end
    end)
    def("EJ_GetEncounterInfoByIndex", function(index, instanceID)
        local i = findInstance(instanceID or journal().instanceID)
        local e = i and i.encounters and i.encounters[tonumber(index)]
        if e then return e.name, e.description, e.id, e.rootSectionID, e.link, i.id, e.id, i.mapID end
    end)
    def("EJ_GetCreatureInfo", function(index, encounterID)
        local e = findEncounter(encounterID or journal().encounterID)
        local c = e and e.creatures and e.creatures[tonumber(index)]
        if c then return c.id, c.name, c.description, c.displayInfo, c.iconImage, c.uiModelSceneID end
    end)
    -- wiki: API C_EncounterJournal.GetSectionInfo(sectionID): the section the state holds (journal.sections[id]).
    def("C_EncounterJournal.GetSectionInfo", function(id) return journal().sections and journal().sections[id] end, true)
    -- Blizzard_EncounterJournal enumerates a filtered list once, then
    -- requests alternate encounters for a shared drop by a second index.
    do
        local function noFilter() return _G.Enum.ItemSlotFilterType.NoFilter end
        def("EJ_SetLootFilter", function(class, spec) local j = journal(); j.classID, j.specID = class, spec end)
        def("EJ_GetLootFilter", function() local j = journal(); return j.classID or 0, j.specID or 0 end, true)
        def("C_EncounterJournal.SetSlotFilter", function(slot) journal().slot = slot end)
        def("C_EncounterJournal.GetSlotFilter", function() return journal().slot or noFilter() end)
        def("C_EncounterJournal.ResetSlotFilter", function() journal().slot = nil end)
        local function sources(row) return row.encounterIDs or { row.encounterID } end
        local function drops(row, id)
            if not id then return true end
            for _, source in ipairs(sources(row)) do if source == id then return true end end
        end
        local function loot(index)
            local j, n = journal(), 0
            local i = findInstance(j.instanceID)
            for _, r in ipairs(i and i.loot or {}) do
                if (not r.difficultyID or r.difficultyID == j.difficulty)
                    and (not j.slot or j.slot == noFilter() or j.slot == r.filterType)
                    and (not j.classID or j.classID == 0 or not r.classID or r.classID == j.classID)
                    and (not j.specID or j.specID == 0 or not r.specID or r.specID == j.specID)
                    and drops(r, j.encounterID) then
                    n = n + 1
                    if n == index then return r end
                end
            end
            if not index then return n end
        end
        def("EJ_GetNumLoot", function() return loot() end, true)
        def("EJ_GetNumEncountersForLootByIndex", function(index) local r = loot(index); return r and #sources(r) or 0 end)
        local function lootInfo(r, source)
            if not r then return end
            local ids = sources(r)
            if source and not ids[source] then return end
            local out = {}
            for k, v in pairs(r) do out[k] = v end
            out.encounterIDs, out.classID, out.specID, out.difficultyID = nil, nil, nil, nil
            out.encounterID, out.lootID = ids[source or 1], nil
            return out
        end
        def("C_EncounterJournal.GetLootInfoByIndex", function(index, source) return lootInfo(loot(index), source) end, true)
        def("C_EncounterJournal.GetLootInfo", function(id)
            for _, tier in ipairs(journal().tiers) do
                for _, inst in ipairs(tier.instances or {}) do
                    for _, row in ipairs(inst.loot or {}) do
                        if (row.lootID or row.itemID) == id then return lootInfo(row) end
                    end
                end
            end
        end)
        def("C_EncounterJournal.GetSectionIconFlags", function(id)
            local section = (journal().sections or {})[id]
            return { unpack(section and section.iconFlags or {}) }
        end, true)
        -- EncounterJournalDocumentation, Blizzard_EncounterJournal and map
        -- providers. UI map IDs can differ from the instance's game map ID.
        local function api(name, fn) def("C_EncounterJournal." .. name, fn) end
        local function selected() return findInstance(journal().instanceID) or {} end
        api("InstanceHasLoot", function(id)
            local inst = findInstance(id or journal().instanceID)
            return inst ~= nil and #(inst.loot or {}) > 0
        end)
        api("IsEncounterComplete", function(id)
            local e = findEncounter(id)
            return e ~= nil and e.complete == true
        end)
        api("GetEncounterJournalLink", function(kind, id, text, difficulty)
            return ("|cff66bbff|Hjournal:%d:%d:%d|h[%s]|h|r"):format(kind, id, difficulty, text)
        end)
        api("GetDungeonEntrancesForMap", function(map)
            local rows = {}
            for i, v in ipairs((journal().entrances or {})[map] or {}) do
                local p = v.position
                rows[i] = { areaPoiID = v.areaPoiID, journalInstanceID = v.journalInstanceID, name = v.name,
                    description = v.description, atlasName = v.atlasName, position = p and _G.CreateVector2D(p.x, p.y) }
            end
            return rows
        end)
        local function pins(map, index)
            local rows = {}
            for _, tier in ipairs(journal().tiers) do
                for _, inst in ipairs(tier.instances or {}) do
                    for _, e in ipairs(inst.encounters or {}) do
                        if e.mapX and e.mapY and map == (e.uiMapID or inst.dungeonAreaMapID or inst.mapID) then
                            if #rows + 1 == index then
                                return e.mapX, e.mapY, inst.id, e.name, e.description, e.id, e.rootSectionID, e.link
                            end
                            rows[#rows + 1] = { encounterID = e.id, mapX = e.mapX, mapY = e.mapY }
                        end
                    end
                end
            end
            if index == nil then return rows end
        end
        api("GetEncountersOnMap", function(map) return pins(map) end)
        def("EJ_GetMapEncounter", pins)
        def("EJ_InstanceIsRaid", function() return selected().isRaid == true end)
        def("EJ_GetContentTuningID", function() return selected().contentTuningID or 0 end)
        def("EJ_ResetLootFilter", function() local j = journal(); j.classID, j.specID = nil, nil end)
        def("EJ_IsLootListOutOfDate", function() return journal().lootOutOfDate == true end)
        -- API EJ_GetInvTypeSortOrder uses inventory types offset by one.
        local order = { 0, 10, 11, 12, 0, 14, 17, 18, 19, 15, 16, 20, 21, 4, 6, 5, 13, 1,
            0, 0, 14, 2, 3, 7, 0, 8, 5, 0, 9 }
        def("EJ_GetInvTypeSortOrder", function(kind) return order[kind] or 0 end)
        api("SetTab", function(tab) journal().tab = tab end)
        api("GetBaseDifficultyID", d.GetBaseDifficultyID)
        api("InstanceHasDifficultyID", function(id) return _G.EJ_IsValidInstanceDifficulty(id) end)
        api("InitalizeSelectedTier", function()
            local j = journal()
            if not j.tiers[j.tier] then _G.EJ_SelectTier(j.defaultTier or math.max(#j.tiers, 1)) end
        end)
        api("OnOpen", function() journal().open = true end)
        api("OnClose", function()
            local j = journal()
            j.open, j.previewMythicPlusLevel, j.previewPvpTier, j.lootOutOfDate, j.search = false, nil, nil, false, nil
        end)
        api("StartArathiRPE", function() journal().arathiRPE = true end)
        local function preview(key, value)
            local j = journal()
            if j[key] ~= value then j[key], j.lootOutOfDate = value, true end
        end
        api("SetPreviewMythicPlusLevel", function(level) preview("previewMythicPlusLevel", level) end)
        api("SetPreviewPvpTier", function(tier) preview("previewPvpTier", tier) end)

        -- A sibling shares the same parent. Follow each section ID once, even
        -- if a malformed fixture links a sibling back to an ancestor.
        local function visitSections(root, visit)
            local seen, sections = {}, journal().sections or {}
            local function walk(id, parent)
                while id and not seen[id] and sections[id] do
                    seen[id] = true
                    local row = sections[id]
                    visit(id, row, parent)
                    walk(row.firstChildSectionID, id)
                    id = row.siblingSectionID
                end
            end
            walk(root)
        end
        def("EJ_GetSectionPath", function(id)
            local _, boss = d.EJ_HandleLinkPath(_G.Enum.JournalLinkTypes.Section, id)
            local encounter = boss and findEncounter(boss)
            if not encounter then return end
            local parents, path = {}, {}
            visitSections(encounter.rootSectionID, function(key, _, parent) parents[key] = parent end)
            while id do path[#path + 1] = id; id = parents[id] end
            return unpack(path)
        end)
        -- The UI uses result type 0 for a journal loot record, not an item ID.
        -- Simulate a complete search synchronously, in fixture order.
        def("EJ_SetSearch", function(query)
            local j, needle = journal(), query:lower()
            local search = { size = 0, results = {} }
            j.search = search
            for _, tier in ipairs(j.tiers) do
                for _, inst in ipairs(tier.instances or {}) do
                    local function match(row, id, kind, boss)
                        search.size = search.size + 1
                        if needle ~= "" and (row.name or row.title or ""):lower():find(needle, 1, true) then
                            search.results[#search.results + 1] = { id, kind, row.difficultyID or j.difficulty or 0,
                                inst.id, boss, kind == 0 and row.link or nil }
                        end
                    end
                    match(inst, inst.id, 4)
                    for _, e in ipairs(inst.encounters or {}) do
                        match(e, e.id, 1, e.id)
                        for _, c in ipairs(e.creatures or {}) do match(c, c.id, 2, e.id) end
                        visitSections(e.rootSectionID, function(id, row) match(row, id, 3, e.id) end)
                    end
                    for _, row in ipairs(inst.loot or {}) do match(row, row.lootID or row.itemID, 0, sources(row)[1]) end
                end
            end
        end)
        local function search() return journal().search end
        def("EJ_ClearSearch", function() if search() then search().results = {} end end)
        def("EJ_EndSearch", function() journal().search = nil end)
        def("EJ_GetNumSearchResults", function() return search() and #search().results or 0 end)
        def("EJ_GetSearchSize", function() return search() and search().size or 0 end)
        def("EJ_GetSearchProgress", d.EJ_GetSearchSize)
        def("EJ_IsSearchFinished", function() return search() ~= nil end)
        def("EJ_GetSearchResult", function(index)
            local row = search() and search().results[index]
            if row then return unpack(row, 1, 6) end
        end)

        -- AdventureGuideUtil resolves a section link back to its owning boss.
        def("EJ_HandleLinkPath", function(kind, id)
            local types, j, seen = _G.Enum.JournalLinkTypes, journal(), {}
            local function contains(key)
                if not key or seen[key] then return false end
                if key == id then return true end
                seen[key] = true
                local section = (j.sections or {})[key]
                return section and (contains(section.firstChildSectionID) or contains(section.siblingSectionID))
            end
            for tier, t in ipairs(j.tiers) do
                if kind == types.Tier and tier == id then return nil, nil, nil, tier end
                for _, i in ipairs(t.instances or {}) do
                    if kind == types.Instance and i.id == id then return i.id, nil, nil, tier end
                    for _, e in ipairs(i.encounters or {}) do
                        if kind == types.Encounter and e.id == id then return i.id, id, nil, tier end
                        if kind == types.Section and contains(e.rootSectionID) then return i.id, e.id, id, tier end
                    end
                end
            end
        end, true)
    end


    ---------------------------------------------------------------- spell flyouts (area flyouts: { [id] = { name, description, slots = { spellID, ... } } })
    do
        local function catalog() return (S() or {}).flyouts end
        local function row(id) return (catalog() or {})[id] end
        local function ids()
            local out = {}
            for id in pairs(catalog() or {}) do out[#out + 1] = id end
            table.sort(out)
            return out
        end
        local function count()
            -- CTProbe 71346 measured the count only. Never synthesize unknown IDs.
            if not catalog() and client == "forever" then return 19 end
            return #ids()
        end
        local function indexed(i) return ids()[i] end
        local function slotData(id, index, knownOnly)
            local f = row(id)
            local slot = f and f.slots and f.slots[tonumber(index)]
            if not slot then return end
            if type(slot) == "number" then slot = { spellID = slot } end
            local base = slot.spellID
            local override = slot.overrideSpellID or d["C_Spell.GetOverrideSpell"](base)
            local known = slot.isKnown
            if known == nil then known = call("IsSpellKnown", base) or (override ~= base and call("IsSpellKnown", override)) or false end
            if knownOnly then return known end
            local info = not slot.name and call("C_Spell.GetSpellInfo", override)
            return { spellID = base, overrideSpellID = override, isKnown = known, name = slot.name or (info and info.name), specID = slot.specID }
        end
        local function has(id, spell)
            local f = row(id)
            for _, v in ipairs(f and f.slots or {}) do
                if (type(v) == "table" and v.spellID or v) == spell then return true end
            end
            return false
        end
        local function info(id)
            local f = row(id)
            if not f then return end
            local n, known = #(f.slots or {}), false
            for i = 1, n do if slotData(id, i, true) then known = true; break end end
            return { name = f.name, description = f.description, numSlots = n, isKnown = known }
        end
        def("FlyoutHasSpell", has)
        def("GetNumFlyouts", count)
        def("GetFlyoutID", indexed)
        def("FindFlyoutSlotBySpellID", function(id) return call("C_SpellBook.FindFlyoutSlotBySpellID", id) end)
        def("GetFlyoutInfo", function(id)
            local r = info(id)
            if not r and client == "forever" then return end
            if not r then return nil, nil, 0, false end
            return r.name, r.description, r.numSlots, r.isKnown
        end)
        def("GetFlyoutSlotInfo", function(id, index)
            local r = slotData(id, index)
            if not r and client == "forever" and not row(id) then return end
            if not r then return nil, nil, false, nil end
            return r.spellID, r.overrideSpellID, r.isKnown, r.name, r.specID
        end)
        if client == "forever" then
            def("C_Flyout.GetNumFlyouts", count)
            def("C_Flyout.GetFlyoutID", indexed)
            def("C_Flyout.GetFlyoutInfo", info)
            def("C_Flyout.GetFlyoutSlotInfo", function(id, i) return slotData(id, i) end)
            def("C_Flyout.FlyoutHasSpell", function(id, spell) if row(id) then return has(id, spell) end end)
            def("C_Flyout.GetFlyoutTexture", function(id) local f = row(id); if f then return f.textureID end end)
        end
    end

    ---------------------------------------------------------------- items
    -- wiki: API C_Item.GetItemFamily: the bag family bits the item fits (quiver 1, ammo pouch 2, soul bag 4, leatherworking 8, herb 32, enchanting 64,
    -- engineering 128, gem 512, mining 1024), from the item's class and subclass in the item database; nothing for an item it lacks.
    def("C_Item.GetItemFamily", function(item)
        local id, _, _, _, _, classID, subClassID = call("C_Item.GetItemInfoInstant", item)
        if not id then return nil end
        if classID == 6 then return subClassID == 2 and 1 or subClassID == 3 and 2 or 0 end -- projectile: arrow, bullet
        if classID == 3 then return 512 end -- gem
        if classID == 7 then
            local by = { [4] = 8, [6] = 32, [7] = 1024, [8] = 64, [3] = 128, [1] = 128 }
            return by[subClassID] or 0
        end
        return 0
    end, true)
    -- wiki: API C_Container.GetContainerItemQuestInfo(bag, slot): { isQuestItem, questID, isActive }; a quest-class item (class 12) is a quest item.
    def("C_Container.GetContainerItemQuestInfo", function(bag, slot)
        local link = call("C_Container.GetContainerItemLink", bag, slot)
        local classID = link and select(6, call("C_Item.GetItemInfoInstant", link))
        return { isQuestItem = classID == 12, isActive = false } -- the struct is not nilable: an empty slot is no quest item
    end)
    -- wiki: API C_Item.GetItemLink(itemLocation): the link of the item in the bag slot or the equipment slot the location names.
    def("C_Item.GetItemLink", function(loc)
        if type(loc) ~= "table" then return nil end
        local id = call("C_Item.GetItemID", loc)
        if id and not call("C_Item.IsItemDataCachedByID", id) then return nil end
        if loc.bagID and loc.slotIndex then return call("C_Container.GetContainerItemLink", loc.bagID, loc.slotIndex) end
        if loc.equipmentSlotIndex then return call("GetInventoryItemLink", "player", loc.equipmentSlotIndex) end
    end, true)
    -- Measured (CTProbe v19, Era 1.15.9 and Forever 1.60.1, gap U9): a GUID is 28 characters, "Item-", a four digit server, "-0-" and 16 hex digits.
    -- Moves and gear swaps retain the record. A split or replacement gets a new record.
    -- Weak keys keep identity private and let removed stacks be collected.
    st.itemGUIDs = setmetatable({}, { __mode = "k" })
    local function itemAt(s, bag, slot)
        if bag ~= nil then
            local b = s.bags[bag]
            return b and b.slots[slot]
        end
        return st.character.worn("player", slot)
    end
    def("C_Item.GetItemGUID", function(loc)
        if type(loc) ~= "table" then return nil end
        local bag, slot = loc.bagID, loc.slotIndex
        if loc.equipmentSlotIndex then bag, slot = nil, loc.equipmentSlotIndex
        elseif type(bag) ~= "number" then return nil end
        if type(slot) ~= "number" then return nil end
        local s = S()
        local item = s and itemAt(s, bag, slot)
        if not item then return nil end
        if not st.itemGUIDs[item] then
            st.itemGUIDSerial = (st.itemGUIDSerial or 0) + 1
            st.itemGUIDs[item] = ("Item-0000-0-%016X"):format(st.itemGUIDSerial)
        end
        return st.itemGUIDs[item]
    end, true)
    local function locationByGUID(guid)
        local s, ids = S(), st.itemGUIDs
        if not s or type(guid) ~= "string" then return nil end
        for bag, b in pairs(s.bags) do
            for slot, item in pairs(b.slots) do
                if ids[item] == guid then return _G.ItemLocation:CreateFromBagAndSlot(bag, slot) end
            end
            if bag > 0 and ids[b.item] == guid then return _G.ItemLocation:CreateFromEquipmentSlot(bag + 19) end
        end
        for slot, item in pairs(s.equipment) do
            if ids[item] == guid and itemAt(s, nil, slot) == item then return _G.ItemLocation:CreateFromEquipmentSlot(slot) end
        end
        return nil
    end
    def("C_Item.GetItemLocation", locationByGUID)
    def("C_Item.IsItemGUIDInInventory", function(guid) return locationByGUID(guid) ~= nil end)
    def("C_Item.LockItemByGUID", function(guid) local loc = locationByGUID(guid); if loc then _G.C_Item.LockItem(loc) end end)
    def("C_Item.UnlockItemByGUID", function(guid) local loc = locationByGUID(guid); if loc then _G.C_Item.UnlockItem(loc) end end)
    def("C_Item.GetItemLinkByGUID", function(guid) local loc = locationByGUID(guid); if loc then return _G.C_Item.GetItemLink(loc) end end, true)
    -- A GUID that names no item answers one nil (measured on Forever 1.60.1; Era has no such call).
    def("C_Item.GetItemIDByGUID", function(guid) local loc = locationByGUID(guid); return loc and _G.C_Item.GetItemID(loc) end, true)

    ---------------------------------------------------------------- game logic
    -- wiki: API C_CurveUtil.EvaluateColorValueFromBoolean(boolean, valueIfTrue, valueIfFalse): the value that matches the boolean.
    def("C_CurveUtil.EvaluateColorValueFromBoolean", function(flag, whenTrue, whenFalse)
        if flag then return whenTrue end
        return whenFalse
    end, true)
    -- wiki: API C_CombatLog.GetCurrentEventInfo: the same answer CombatLogGetCurrentEventInfo gives.
    def("C_CombatLog.GetCurrentEventInfo", function(...) return call("CombatLogGetCurrentEventInfo", ...) end)
    ---------------------------------------------------------------- the raid frame manager and encounter timeline: settings the call keeps
    def("CompactRaidFrameManager_SetSetting", function(name, value)
        if type(name) ~= "string" then return end
        area("raidFrameSettings")[name] = value
    end)
    -- SetViewType writes the encounters area, where C_EncounterTimeline.GetViewType reads it (tests/fake_capi_state.lua).
    def("C_EncounterTimeline.SetViewType", function(viewType) area("encounters").viewType = viewType; fire("ENCOUNTER_TIMELINE_VIEW_ACTIVATED", viewType) end)
    def("C_EncounterTimeline.SetEventIconTextures", function(eventID, mask) area("encounterTimeline").icons = area("encounterTimeline").icons or {}; area("encounterTimeline").icons[eventID] = mask end)

    ---------------------------------------------------------------- spellbook
    -- wiki: API C_Spell.GetOverrideSpell: the spell id of the active version of the spell, the id itself when no override replaces it. The state
    -- keeps the overrides (spellOverrides = { [baseID] = overrideID }).
    local function overrides()
        local state = S()
        return state and (state.spellOverrides or (state.spellbook and state.spellbook.overrides))
    end
    local function baseSpell(id)
        for base, replacement in pairs(overrides() or {}) do if replacement == id then return base end end
        return nil
    end
    local function overrideSpell(id) local o = overrides(); return o and o[id] end
    def("C_SpellBook.FindBaseSpellByID", baseSpell, true)
    def("C_SpellBook.FindSpellOverrideByID", overrideSpell, true)
    def("FindBaseSpellByID", baseSpell)
    def("FindSpellOverrideByID", overrideSpell)
    def("C_Spell.GetBaseSpell", function(spell)
        local id = tonumber(spell) or call("C_Spell.GetSpellIDForSpellIdentifier", spell)
        return baseSpell(id) or id
    end)
    def("C_Spell.GetOverrideSpell", function(spell)
        local id = tonumber(spell)
        if not id and type(spell) == "string" then local info = call("C_Spell.GetSpellInfo", spell); id = info and info.spellID end
        if not id then return nil end
        local o = overrides()
        return o and o[id] or id
    end)
    -- wiki: API C_SpellBook.IsSpellKnownOrInSpellBook(spellID [, spellBank [, includeOverrides]]): known, or in a spellbook slot, or its override is.
    def("C_SpellBook.IsSpellKnownOrInSpellBook", function(id, bank, includeOverrides)
        if type(id) ~= "number" then return false end
        return call("C_SpellBook.IsSpellKnown", id, bank) or call("C_SpellBook.IsSpellInSpellBook", id, bank, includeOverrides)
    end)
    -- wiki: API C_SpellBook.GetSpellBookItemType(slot, bank): itemType (1 spell), the base spell id, the overriding spell id; from the slot's item info.
    def("C_SpellBook.GetSpellBookItemType", function(slot, bank)
        local info = call("C_SpellBook.GetSpellBookItemInfo", slot, bank)
        if type(info) ~= "table" then return nil end
        return info.itemType, info.actionID, info.spellID
    end)

    ---------------------------------------------------------------- tracking, waypoints, nameplates, cinematics, taxi
    -- SuperTrackManagerDocumentation and Blizzard_QuestSuperTracking.lua (questID 0 clears the selection).
    do
        -- ContentTrackingDocumentation and Blizzard_ContentTracking/ContentTrackingManager.lua.
        -- Tracking membership is separate from the single selected navigation target.
        local function catalog() return st.capi.get().contentTracking end
        local function entry(kind, id) return ((catalog().entries or {})[kind] or {})[id] end
        local function track(kind, id, subtype)
            local a = area("supertrack")
            if a.kind == kind and a.id == id and a.subtype == subtype then return end
            a.kind, a.id, a.subtype = kind, id, subtype
            a.userWaypoint = kind == "UserWaypoint"
            a.questID = kind == "Quest" and id or nil
            fire("SUPER_TRACKING_CHANGED")
        end
        local function clear(kind)
            if area("supertrack").kind == kind then track(nil) end
        end
        local function selected()
            if area("location").corpse and S().player.ghost then return "Corpse" end
            return area("supertrack").kind
        end
        def("C_SuperTrack.ClearAllSuperTracked", function() track(nil) end)
        def("C_SuperTrack.SetSuperTrackedUserWaypoint", function(on)
            if on then track("UserWaypoint") else clear("UserWaypoint") end
        end)
        def("C_SuperTrack.SetSuperTrackedQuestID", function(id)
            if id and id > 0 then track("Quest", id) else clear("Quest") end
        end)
        def("C_SuperTrack.GetSuperTrackedQuestID", function() return area("supertrack").questID end, true)
        def("C_SuperTrack.SetSuperTrackedVignette", function(guid) track("Vignette", guid) end)
        def("C_SuperTrack.GetSuperTrackedVignette", function()
            local a = area("supertrack")
            return a.kind == "Vignette" and a.id or nil
        end)
        for _, kind in ipairs({"Content", "MapPin"}) do
            def("C_SuperTrack.SetSuperTracked" .. kind, function(subtype, id) track(kind, id, subtype) end)
            def("C_SuperTrack.ClearSuperTracked" .. kind, function() clear(kind) end)
            def("C_SuperTrack.GetSuperTracked" .. kind, function()
                local a = area("supertrack")
                if a.kind == kind then return a.subtype, a.id end
            end)
        end
        for _, kind in ipairs({"Content", "MapPin", "Quest", "UserWaypoint", "Corpse"}) do
            def("C_SuperTrack.IsSuperTracking" .. kind, function() return selected() == kind end)
        end
        def("C_SuperTrack.IsSuperTrackingAnything", function() return selected() ~= nil end)
        def("C_SuperTrack.GetHighestPrioritySuperTrackingType", function()
            return _G.Enum.SuperTrackingType[selected()]
        end)
        local function point(r)
            if r then return r.mapID, r.x, r.y, r.waypointText or r.name or "" end
        end
        local function target(a)
            local loc = area("location")
            if a.kind == "Content" then return entry(a.subtype, a.id) end
            if a.kind == "Vignette" then return call("C_VignetteInfo.GetVignetteInfo", a.id) end
            if a.kind == "MapPin" and a.subtype == _G.Enum.SuperTrackingMapPinType.AreaPOI then
                for map, layer in pairs(loc.maps or {}) do
                    for _, r in ipairs(layer.pois or {}) do
                        if r.areaPoiID == a.id then return r, map end
                    end
                end
            end
        end
        local function destination()
            local a = area("supertrack")
            if selected() == "Corpse" then return point(area("location").corpse) end
            if a.userWaypoint then
                local p = call("C_Map.GetUserWaypoint")
                if p and p.position then return p.uiMapID, p.position.x, p.position.y end
            elseif a.questID then
                local map, x, y = call("C_QuestLog.GetNextWaypoint", a.questID)
                local text = call("C_QuestLog.GetNextWaypointText", a.questID)
                if map then return map, x, y, text end
                for _, q in ipairs(S().quests) do if q.id == a.questID then return q.mapID, q.x, q.y, text end end
            else
                local r, map = target(a)
                if r and not r.pending then
                    if map then return map, r.x, r.y, r.name end
                    return point(r.waypoint or r)
                end
            end
        end
        local function navigation() return area("location").navigation or {} end
        def("C_Navigation.GetFrame", function()
            local name = navigation().frameName
            return name and rawget(_G, name)
        end)
        def("C_Navigation.GetTargetState", function() return navigation().state or 0 end)
        def("C_Navigation.GetNearestPartyMemberToken", function() return navigation().nearest or "" end)
        def("C_Navigation.HasValidScreenPosition", function() return navigation().valid == true end)
        def("C_Navigation.WasClampedToScreen", function() return navigation().clamped == true end)
        local function nextWaypoint(map)
            local id, x, y, text = destination()
            if id and id == map and x and y then return x, y, text or "" end
        end
        def("C_Navigation.GetNextWaypointForMap", nextWaypoint)
        def("C_SuperTrack.GetNextWaypointForMap", nextWaypoint) -- Deprecated_12_1_0.lua
        def("C_Navigation.GetDistance", function()
            local map, x, y = destination()
            if not (map and x and y) then return end
            local pos = call("C_Map.GetPlayerMapPosition", map, "player")
            local w, h = call("C_Map.GetMapWorldSize", map)
            if pos and w and h and w > 0 and h > 0 then return math.sqrt(((x - pos.x) * w)^2 + ((y - pos.y) * h)^2) end
        end)
        def("C_SuperTrack.GetSuperTrackedItemName", function()
            local a = area("supertrack")
            if a.questID then return call("C_QuestLog.GetTitleForQuestID", a.questID), call("C_QuestLog.GetNextWaypointText", a.questID) or "" end
            local r = target(a)
            if r and (r.title or r.name) then return r.title or r.name, (r.waypoint or r).waypointText or "" end
        end)
        -- wiki: API C_NamePlateManager.SetNamePlateHitTestInsets(type, left, right, top, bottom): the insets of each nameplate type's click area.
        def("C_NamePlateManager.SetNamePlateHitTestInsets", function(kind, left, right, top, bottom)
            local a = area("nameplateInsets")
            a[kind or 0] = { left or 0, right or 0, top or 0, bottom or 0 }
        end)
        def("C_NamePlateManager.GetNamePlateHitTestInsets", function(kind)
            local v = area("nameplateInsets")[kind or 0]
            if v then return v[1], v[2], v[3], v[4] end
            return 0, 0, 0, 0
        end)
        local function content(name, fn) def("C_ContentTracking." .. name, fn) end
        local function enabled() return catalog().enabled ~= false end
        content("GetCollectableSourceTrackingEnabled", enabled)
        content("GetCollectableSourceTypes", function()
            local kinds = _G.Enum.ContentTrackingType
            return _G.CopyTable(catalog().sourceTypes or {kinds.Appearance, kinds.Mount, kinds.Decor})
        end)
        local function trackable(kind, id)
            local row = entry(kind, id)
            if kind ~= _G.Enum.ContentTrackingType.Achievement and not enabled() then return false end
            return type(kind) == "number" and kind >= 0 and kind <= _G.Enum.ContentTrackingTypeMeta.MaxValue
                and type(id) == "number" and id > 0 and (catalog().entries == nil or row ~= nil and row.trackable ~= false)
        end
        content("IsTrackable", trackable)
        local function ids(kind)
            local out = {}
            for id, on in pairs((catalog().tracked or {})[kind] or {}) do if on then out[#out + 1] = id end end
            table.sort(out)
            return out
        end
        def("C_ContentTracking.GetTrackedIDs", ids, true)
        local function tracked(kind, id) return ((catalog().tracked or {})[kind] or {})[id] == true end
        content("IsTracking", tracked)
        local function start(kind, id)
            local c, errors = catalog(), _G.Enum.ContentTrackingError
            if tracked(kind, id) then return errors.AlreadyTracked end
            if not trackable(kind, id) then return errors.Untrackable end
            if c.limit and #ids(kind) >= c.limit then return errors.MaxTracked end
            c.tracked = c.tracked or {}
            c.tracked[kind] = c.tracked[kind] or {}
            c.tracked[kind][id] = true
            fire("CONTENT_TRACKING_UPDATE", kind, id, true)
            return nil
        end
        local function stop(kind, id)
            if not tracked(kind, id) then return end
            catalog().tracked[kind][id] = nil
            local a = area("supertrack")
            if a.kind == "Content" and a.id == id and a.subtype == kind then clear("Content") end
            fire("CONTENT_TRACKING_UPDATE", kind, id, false)
        end
        content("StartTracking", start)
        content("StopTracking", stop)
        content("ToggleTracking", function(kind, id)
            if tracked(kind, id) then stop(kind, id); return nil end
            return start(kind, id)
        end)
        content("GetCurrentTrackingTarget", function(kind, id)
            local r = entry(kind, id)
            if r and r.targetType and r.targetID then return r.targetType, r.targetID end
        end)
        content("GetObjectiveText", function(kind, id, links)
            local r = ((catalog().targets or {})[kind] or {})[id]
            if r then return links ~= false and r.hyperlink or r.text end
        end)
        content("GetTitle", function(kind, id)
            local r = entry(kind, id)
            if r and r.title then return r.title end
        end)
        content("GetWaypointText", function(kind, id)
            local r = entry(kind, id)
            if r and (r.waypoint or r).waypointText then return (r.waypoint or r).waypointText end
        end)
        for name, field in pairs({GetVendorTrackingInfo = "vendors", GetEncounterTrackingInfo = "encounters"}) do
            content(name, function(id)
                local r = (catalog()[field] or {})[id]
                if r then return _G.CopyTable(r) end
            end)
        end
        local function route(kind, id, ignoreWaypoint)
            local r, result = entry(kind, id), _G.Enum.ContentTrackingResult
            if r and r.pending then return result.DataPending end
            local p = r and (not ignoreWaypoint and r.waypoint or r)
            if not p or not p.mapID then return result.Failure end
            return result.Success, p, r
        end
        content("GetBestMapForTrackable", function(...)
            local result, p = route(...)
            return result, p and p.mapID
        end)
        content("IsNavigable", function(kind, id)
            local result, p = route(kind, id)
            return result, p ~= nil and p.mapID == call("C_Map.GetBestMapForUnit", "player")
        end)
        local function mapInfo(kind, id, map, ignoreWaypoint)
            local result, p, r = route(kind, id, ignoreWaypoint)
            if p and p.mapID == map and p.x and p.y and r.targetType and r.targetID then
                return result, { trackableType = kind, trackableID = id, targetType = r.targetType, targetID = r.targetID,
                    x = p.x, y = p.y, waypointText = p.waypointText or "" }
            end
            return result, nil
        end
        content("GetNextWaypointForTrackable", function(kind, id, map) return mapInfo(kind, id, map, false) end)
        content("GetTrackablesOnMap", function(kind, map)
            local result, out = _G.Enum.ContentTrackingResult.Success, {}
            for _, id in ipairs(ids(kind)) do
                local status, row = mapInfo(kind, id, map, true)
                if row then out[#out + 1] = row elseif status ~= _G.Enum.ContentTrackingResult.Success then result = status end
            end
            return result, out
        end)
    end
    -- wiki: API StopCinematic: ends a playing cinematic (the cinematic area holds playing = true) and fires CINEMATIC_STOP.
    def("StopCinematic", function()
        local a = area("cinematic")
        if a.playing then a.playing = false; fire("CINEMATIC_STOP") end
    end)
    -- wiki: API TaxiRequestEarlyLanding: on a taxi flight the next node becomes the last stop (location.taxiEarlyLanding).
    def("TaxiRequestEarlyLanding", function()
        local s = S()
        if s and s.location and s.location.taxi then s.location.taxiEarlyLanding = true end
    end)
    -- wiki: API ConfirmAcceptQuest: accepts the quest a group member shares (the area quests keeps it in sharedQuest after QUEST_ACCEPT_CONFIRM).
    def("ConfirmAcceptQuest", function()
        local s = S()
        local shared = s and s.sharedQuest
        if not shared then return end
        s.quests = s.quests or {}
        s.quests[#s.quests + 1] = { id = shared.id, title = shared.title or ("Quest " .. tostring(shared.id)), level = shared.level or 1, objectives = {} }
        s.sharedQuest = nil
        if client == "era" then fire("QUEST_ACCEPTED", #s.quests, shared.id) else fire("QUEST_ACCEPTED", shared.id) end
        fire("QUEST_LOG_UPDATE")
    end)
    -- wiki: API HasArtifactEquipped: the main hand holds an item of Artifact quality (6) in the equipment state.
    def("HasArtifactEquipped", function()
        local s = S()
        local main = s and s.equipment and s.equipment[16]
        if type(main) ~= "table" then return false end
        local quality = main.quality or select(3, call("C_Item.GetItemInfo", main.id or main.link))
        return quality == 6
    end)
    -- wiki: API C_Reputation.GetGuildFactionData: the guild faction (id 1168) from the reputation state, nothing for an unguilded character.
    def("C_Reputation.GetGuildFactionData", function()
        local s = S()
        if not (s and s.guild) then return nil end
        for _, f in ipairs(s.reputation and s.reputation.factions or {}) do
            if f.factionID == 1168 or f.name == s.guild.name then
                return { factionID = 1168, name = f.name, description = f.description or "", reaction = f.standingID, currentReactionThreshold = f.min,
                    nextReactionThreshold = f.max, currentStanding = f.value }
            end
        end
        return nil
    end, true)
    if client == "era" then
        -- Legacy tuple kept on Era. Both versions read the same faction state.
        def("GetGuildFactionInfo", function()
            local faction = call("C_Reputation.GetGuildFactionData")
            if faction then
                return faction.name, faction.description, faction.reaction,
                    faction.currentReactionThreshold, faction.nextReactionThreshold, faction.currentStanding
            end
        end, true)
    end

    ---------------------------------------------------------------- numbers and templates
    -- wiki: API AbbreviateLargeNumbers(number [, options]): options.breakpointData (largest first) of { breakpoint, abbreviation, significandDivisor,
    -- fractionDivisor, abbreviationIsGlobal }; Blizzard_FrameXMLUtil's AbbreviateNumbers computes floor(value / significandDivisor) / fractionDivisor
    -- and appends the abbreviation. Without breakpoint data it counts in thousands and millions (see below).
    def("AbbreviateLargeNumbers", function(value, options)
        if type(value) ~= "number" then return nil end
        local data = type(options) == "table" and options.breakpointData
        if type(data) ~= "table" then
            -- Without breakpoint data (measured by CTProbe, Era 1.15.9.71313 and Forever 1.60.1.71309, gap M8): from 100,000 the thousands (" K"), from
            -- 100,000,000 the millions (" M"), each as a whole number with no separator; below that BreakUpLargeNumbers (1234 on Era, 1,234 on Forever).
            if value >= 100000000 then return ("%d%s"):format(math.floor(value / 1000000), rawget(_G, "SECOND_NUMBER_CAP") or " M") end
            if value >= 100000 then return ("%d%s"):format(math.floor(value / 1000), rawget(_G, "FIRST_NUMBER_CAP") or " K") end
            return call("BreakUpLargeNumbers", value) or tostring(value)
        end
        for _, bp in ipairs(data) do
            if value >= (bp.breakpoint or 0) then
                local final = math.floor(value / (bp.significandDivisor or 1)) / (bp.fractionDivisor or 1)
                local abbr = bp.abbreviationIsGlobal and rawget(_G, bp.abbreviation) or bp.abbreviation or ""
                return tostring(final) .. abbr
            end
        end
        return tostring(math.floor(value))
    end)
    -- wiki: API CreateFontFamily(name, members): a font object named name whose font is the first member { alphabet, file, height, flags }; the members
    -- are kept on it for the alphabet the client uses.
    def("CreateFontFamily", function(name, members)
        if type(name) ~= "string" or type(members) ~= "table" or type(rawget(_G, "CreateFont")) ~= "function" then return nil end
        local font = _G.CreateFont(name)
        local first = members[1]
        if type(font) == "table" and type(first) == "table" and font.SetFont then font:SetFont(first.file, first.height or 12, first.flags or "") end
        if type(font) ~= "table" then return font end
        font.members = members
        -- Font:GetFontObjectForAlphabet(alphabet): the member's own font object, or the family for an alphabet it does not list.
        local byAlphabet = {}
        function font:GetFontObjectForAlphabet(alphabet)
            if byAlphabet[alphabet] then return byAlphabet[alphabet] end
            for _, m in ipairs(members) do
                if m.alphabet == alphabet then
                    local member = _G.CreateFont(name .. "_" .. alphabet)
                    member:SetFont(m.file, m.height or 12, m.flags or "")
                    byAlphabet[alphabet] = member
                    return member
                end
            end
            return self
        end
        return font
    end)
    -- wiki: API C_ChallengeMode.GetDungeonScoreRarityColor(score) and GetSpecificDungeonOverallScoreRarityColor(score): the color of the highest rarity step at or
    -- under the score. The steps are a season's data: the area challenge.scoreColors = { { score, r, g, b }, ... }. Classic Era has no Mythic+ and the idle
    -- character has no steps, so the color is nothing (Blizzard's UI falls back to HIGHLIGHT_FONT_COLOR, LFGList.lua:2081).
    local function rarityColor(score, key)
        local s = S()
        local challenge = st.capi and st.capi.get().challenge
        local steps = challenge and challenge[key or "scoreColors"] or s and s.challenge and s.challenge[key or "scoreColors"]
        if type(score) ~= "number" or type(steps) ~= "table" then return nil end
        local best
        for _, step in ipairs(steps) do if score >= step[1] and (not best or step[1] >= best[1]) then best = step end end
        if best and type(rawget(_G, "CreateColor")) == "function" then return _G.CreateColor(best[2], best[3], best[4], 1) end
        return nil
    end
    def("C_ChallengeMode.GetDungeonScoreRarityColor", rarityColor, true)
    def("C_ChallengeMode.GetSpecificDungeonOverallScoreRarityColor", rarityColor, true)
    def("C_ChallengeMode.GetSpecificDungeonScoreRarityColor", function(score) return rarityColor(score, "dungeonColors") end, true)
    def("C_ChallengeMode.GetKeystoneLevelRarityColor", function(level) return rarityColor(level, "levelColors") end, true)
    -- Enumerate the client census, not the subset of templates with parsed XML.
    def("C_XMLUtil.GetTemplates", function()
        local frames, rows = st.frames, {}
        local game = frames.surface.game
        local addon = frames.addonTemplates or {}
        for name, kind in pairs(game and game.templateNames or {}) do
            if not rawget(addon, name) then rows[#rows + 1] = { name = name, type = kind } end
        end
        for name, defn in pairs(addon) do
            rows[#rows + 1] = { name = name, type = defn.type }
        end
        table.sort(rows, function(a, b) return a.name < b.name end)
        return rows
    end)
    -- wiki: API C_XMLUtil.GetTemplateInfo(name): the template's frame type, size and key values from the census templates the fake client builds from.
    def("C_XMLUtil.GetTemplateInfo", function(name)
        local frames = st.frames
        local function template(key)
            return frames and (frames.addonTemplates and frames.addonTemplates[key] or frames.templates8 and frames.templates8[key])
        end
        local t = type(name) == "string" and template(name)
        if type(t) ~= "table" then return nil end
        local info = { type = t.type, width = 0, height = 0, keyValues = {} }
        -- Match XML inheritance order: bases first, later bases and the child override.
        -- AuctionHouseFavoritableLineTemplate inherits its row's 20-unit height; the stock ScrollBox uses this metadata.
        local seen = {}
        local function size(def, depth)
            if type(def) ~= "table" or seen[def] or depth > 20 then return end
            seen[def] = true
            for base in tostring(def.inherits or ""):gmatch("[^,%s]+") do size(template(base), depth + 1) end
            info.width = def.width or def.size and def.size[1] or info.width
            info.height = def.height or def.size and def.size[2] or info.height
        end
        size(t, 0)
        for _, kv in ipairs(t.keyValues or {}) do
            info.keyValues[#info.keyValues + 1] = { key = kv.key or kv[1], value = kv.value or kv[2], type = kv.type or kv[3] }
        end
        return info
    end, true)

    ---------------------------------------------------------------- duration objects (secret-value era): a span from the cooldown, charge, totem or aura state
    local function newDuration(start, total, mod)
        local u = rawget(_G, "C_DurationUtil")
        local mk = type(u) == "table" and u.CreateDuration
        if type(mk) ~= "function" then return nil end
        local o = mk()
        if start and total and total > 0 then o:SetTimeFromStart(start, total, mod or 1) end
        return o
    end
    -- wiki: API C_ActionBar.GetActionCooldownDuration(slot), GetActionChargeDuration(slot), GetActionLossOfControlCooldownDuration(slot): the span of the
    -- slot's cooldown, of its charge recharge and of its loss-of-control lock, nothing for an empty slot.
    def("C_ActionBar.GetActionCooldownDuration", function(slot)
        if st.rejectedActionSlot(slot) then return end
        local info = call("C_ActionBar.GetActionCooldown", slot)
        if type(info) ~= "table" or not call("C_ActionBar.HasAction", slot) then return nil end -- an empty slot answers a table (gap S1), but no span
        return newDuration(info.startTime, info.duration, info.modRate)
    end)
    def("C_ActionBar.GetActionChargeDuration", function(slot)
        if st.rejectedActionSlot(slot) then return end
        local info = call("C_ActionBar.GetActionCharges", slot)
        if type(info) ~= "table" or info.maxCharges == 0 then return nil end
        return newDuration(info.cooldownStartTime, info.cooldownDuration, info.chargeModRate)
    end)
    def("C_ActionBar.GetActionLossOfControlCooldownDuration", function(slot)
        if st.rejectedActionSlot(slot) then return end
        local info = call("C_ActionBar.GetActionLossOfControlCooldown", slot)
        if type(info) == "table" then return newDuration(info.startTime, info.duration) end
        if not call("C_ActionBar.HasAction", slot) then return nil end -- an empty slot answers 0 and 0, but no span
        local start, duration = call("GetActionLossOfControlCooldown", slot)
        if type(start) == "number" then return newDuration(start, duration) end
        return nil
    end)
    -- wiki: API GetTotemDuration(slot): the span of the totem GetTotemInfo reports, nothing for an empty slot.
    def("GetTotemDuration", function(slot)
        local have, _, start, duration = call("GetTotemInfo", slot)
        if not have then return nil end
        return newDuration(start, duration)
    end)
    -- wiki: API C_UnitAuras.GetAuraDuration(unit, auraInstanceID): the span of the aura's data (expirationTime - duration to expirationTime).
    def("C_UnitAuras.GetAuraDuration", function(unit, auraInstanceID)
        local data = call("C_UnitAuras.GetAuraDataByAuraInstanceID", unit, auraInstanceID)
        if type(data) ~= "table" then return end
        if not data.duration or data.duration <= 0 or not data.expirationTime then return nil end
        return newDuration(data.expirationTime - data.duration, data.duration)
    end, true)
    -- wiki: API C_UnitAuras.GetAuraDispelTypeColor(unit, auraInstanceID, curve): the color the curve gives the aura's dispel type; without a curve the
    -- color of Blizzard's DebuffTypeColor table (Blizzard_FrameXML) for the type's name.
    def("C_UnitAuras.GetAuraDispelTypeColor", function(unit, auraInstanceID, curve)
        local data = call("C_UnitAuras.GetAuraDataByAuraInstanceID", unit, auraInstanceID)
        if type(data) ~= "table" then return nil end
        local name = data.dispelName
        if type(curve) == "table" and type(curve.Evaluate) == "function" then
            local enum = rawget(_G, "Enum")
            local types = type(enum) == "table" and enum.SpellDispelType
            local n = name and type(types) == "table" and types[name] or 0
            return curve:Evaluate(n)
        end
        local c = rawget(_G, "DebuffTypeColor")
        c = type(c) == "table" and (c[name or "none"] or c.none)
        if c and type(rawget(_G, "CreateColor")) == "function" then return _G.CreateColor(c.r, c.g, c.b, c.a or 1) end
        return nil
    end, true)
    -- wiki: API C_UnitAuras.AddPrivateAuraAppliedSound / RemovePrivateAuraAppliedSound / SetPrivateWarningTextAnchor: the sounds registered by id and the
    -- anchor of the warning text, kept in the area privateAuras.
    def("C_UnitAuras.AddPrivateAuraAppliedSound", function(args)
        if type(args) ~= "table" then return nil end
        local a = area("privateAuras")
        a.sounds = a.sounds or {}
        a.nextSound = (a.nextSound or 0) + 1
        a.sounds[a.nextSound] = args
        return a.nextSound
    end)
    def("C_UnitAuras.RemovePrivateAuraAppliedSound", function(id) local a = area("privateAuras"); if a.sounds then a.sounds[id] = nil end end)
    def("C_UnitAuras.SetPrivateWarningTextAnchor", function(parent, anchor) local a = area("privateAuras"); a.warningParent, a.warningAnchor = parent, anchor end)

    ---------------------------------------------------------------- execution, popups, inspect, artifacts
    -- wiki: API issecure: true when the running code is secure. Code of Blizzard's own files is secure; code from anywhere else (an addon, the test) is not.
    -- The caller's chunk name tells which. Taint by a replaced game global is not read here (st.tainted holds the runner's own item gates).
    do
        local dropped = setmetatable({}, { __mode = "k" })
        local function secureCaller(info)
            return not st.taintedExec and info ~= nil and info.source:find("Interface/AddOns/Blizzard_", 1, true) ~= nil
        end
        -- True when Blizzard's code, or our copy of it for the raid frames, called the game function that asks. Our own layers do not count.
        function st.blizzardCaller()
            for level = 3, 9 do
                local info = debug.getinfo(level, "S")
                if not info then return false end
                local source = info.source
                if secureCaller(info) or source:find("fake_compact", 1, true) then return true end
                if info.what ~= "C" and not source:find("tests/fake_", 1, true) and not source:find("tests/harness.lua", 1, true) then return false end
            end
            return false
        end
        local function block(name, reason)
            st.blockedActions = st.blockedActions or {}
            st.blockedActions[#st.blockedActions + 1] = { action = name, restriction = reason }
        end
        -- These protected functions deny addon callers even outside combat.
        -- The native effects of secure calls are unknown and remain unresolved.
        for _, name in ipairs({ "SetMoveEnabled", "SetTurnEnabled", "Stuck", "PortGraveyard" }) do
            def(name, function(...)
                if secureCaller(debug.getinfo(2, "S")) then
                    env.onDefault(name, ...)
                    return
                end
                block(name, "secureOnly")
            end)
        end
        -- InputDocumentation and LimitedInputDocumentation. Account for a supplied
        -- gamepad input allowance without dispatching input or moving the cursor.
        local function limited(name, kind, valid, second)
            def(name, function(...)
                local allowed = limitedInput()
                if secureCaller(debug.getinfo(2, "S")) or not valid(...)
                    or allowed[kind] == nil or (second and allowed[second] == nil) then
                    env.onDefault(name, ...)
                    return
                end
                if not allowed[kind] or (second and not allowed[second]) then
                    block(name, "limitedInput")
                    return
                end
                allowed[kind] = false
                if second then allowed[second] = false end
            end)
        end
        local function button(b)
            return b == "LeftButton" or b == "RightButton" or b == "MiddleButton" or b == "Button4" or b == "Button5"
        end
        local function number(n) return type(n) == "number" and math.abs(n) < math.huge end
        local kind = _G.Enum.LimitedInputType
        if kind then
            limited("SetCursorPosition", kind.MouseMove, function(x, y) return number(x) and number(y) end)
            limited("SimulateMouseWheel", kind.MouseWheel, number)
            limited("SimulateMouseDown", kind.MouseDown, button)
            limited("SimulateMouseUp", kind.MouseUp, button)
            limited("SimulateMouseClick", kind.MouseDown, button, kind.MouseUp)
        end
        def("forceinsecure", function() st.taintedExec = true end)
        def("issecure", function() return secureCaller(debug.getinfo(2, "S")) end)
        -- The wiki specifies the immediate function for these two APIs.
        def("dropsecretaccess", function()
            local caller = debug.getinfo(2, "Sf")
            if secureCaller(caller) then dropped[caller.func] = true end
        end)
        def("canaccesssecrets", function()
            local caller = debug.getinfo(2, "Sf")
            return secureCaller(caller) and not dropped[caller.func]
        end)
        def("issecurevalue", function()
            -- An insecure caller always gets false. The simulator cannot infer
            -- a value's taint from its identity when a secure helper checks it.
            if not secureCaller(debug.getinfo(2, "S")) then return false end
            env.onDefault("issecurevalue")
        end)
    end
    -- wiki: API RegisterUnitWatch(frame [, asState]), UnregisterUnitWatch(frame), UnitWatchRegistered(frame): the frames watched for their unit. The
    -- registry is the area unitWatch (frame to true); the fake client shows no frame by itself, so a watched frame is only recorded.
    def("RegisterUnitWatch", function(frame, asState)
        if type(frame) ~= "table" then return end
        area("unitWatch")[frame] = asState and "state" or true
    end, "noop")
    def("UnregisterUnitWatch", function(frame)
        if type(frame) == "table" then area("unitWatch")[frame] = nil end
    end, "noop")
    def("UnitWatchRegistered", function(frame) return type(frame) == "table" and area("unitWatch")[frame] ~= nil end)
    -- Blizzard_StaticPopup (StaticPopup_ForEachShownDialog): calls func(dialog) for each shown StaticPopup frame, in reverse when asked.
    def("StaticPopup_ForEachShownDialog", function(func, reverse)
        if type(func) ~= "function" then return end
        if st.visitPopups and (#st.shownPopups > 0 or (st.specialPopups and #st.specialPopups > 0)) then
            return st.visitPopups(func, reverse)
        end
        -- Legacy fixtures can supply their own named frames outside the dialog pool.
        local first, last, step = 1, 4, 1
        if reverse then first, last, step = 4, 1, -1 end
        for i = first, last, step do
            local dialog = rawget(_G, "StaticPopup" .. i)
            if type(dialog) == "table" and dialog.IsShown and dialog:IsShown() then func(dialog) end
        end
    end)
    -- wiki: API C_SpecializationInfo.GetInspectSpecialization(unit): the specialization id of the unit; the player's own from the talent tabs, another
    -- unit's from GetInspectSpecialization when the inspect data holds it, 0 when nothing is known.
    def("C_SpecializationInfo.GetInspectSpecialization", function(unit)
        if call("UnitIsUnit", unit, "player") then
            local index = call("C_SpecializationInfo.GetSpecialization")
            return index and (call("C_SpecializationInfo.GetSpecializationInfo", index)) or 0
        end
        return call("GetInspectSpecialization", unit) or 0
    end)
    -- wiki: API C_ArtifactUI.IsEquippedArtifactDisabled: the equipped artifact is disabled when its item record says so (an artifact of another spec).
    def("C_ArtifactUI.IsEquippedArtifactDisabled", function()
        local s = S()
        local main = s and s.equipment and s.equipment[16]
        if type(main) ~= "table" or main.artifactDisabled == nil then return client == "forever" end -- true without an artifact (measured on Forever)
        return main.artifactDisabled == true
    end)
    -- OverrideActionBar wires pitch button presses and releases to native requests.
    -- Record the request without changing aim or simulated input state.
    local function requestVehicleAim(direction, phase)
        if call("IsUsingVehicleControls") then S().vehicleAimRequest = { direction = direction, phase = phase } end
    end
    def("VehicleAimUpStart", function() requestVehicleAim("up", "start") end)
    def("VehicleAimUpStop", function() requestVehicleAim("up", "stop") end)
    def("VehicleAimDownStart", function() requestVehicleAim("down", "start") end)
    def("VehicleAimDownStop", function() requestVehicleAim("down", "stop") end)
    -- The 3.0.2 API changelog lists the scalar requests. Preserve the
    -- supplied power snapshot and leave angle and power control to the client.
    local function finiteAimValue(value)
        return type(value) == "number" and math.abs(value) < math.huge
    end
    local function requestVehicleAimValue(kind, value)
        if finiteAimValue(value) and call("IsUsingVehicleControls") then
            S().vehicleAimRequest = { kind = kind, value = value }
        end
    end
    def("VehicleAimIncrement", function(amount) requestVehicleAimValue("increment", amount) end)
    def("VehicleAimDecrement", function(amount) requestVehicleAimValue("decrement", amount) end)
    def("VehicleAimRequestAngle", function(angle) requestVehicleAimValue("angle", angle) end)
    def("VehicleAimSetNormPower", function(power) requestVehicleAimValue("power", power) end)
    def("VehicleAimGetNormPower", function()
        if not call("IsUsingVehicleControls") then return end
        return S().player.vehicleAimNormPower
    end)

    ---------------------------------------------------------------- macro icons, console commands, trait export, scrapping, bind rules, achievements (feat/bar-forever-last)
    -- SecureTemplates dispatches saved macros or text. SlashCommands can request a stop.
    -- Record the dispatch only. The harness never executes macro content.
    def("RunMacro", function(macro, button)
        if (type(macro) == "number" or type(macro) == "string") and (button == nil or type(button) == "string") then
            S().macroRequest = { kind = "run", macro = macro, button = button }
        end
    end)
    def("C_Macro.RunMacroText", function(text, button)
        if type(text) == "string" and type(button) == "string" then
            S().macroRequest = { kind = "text", text = text, button = button }
        end
    end)
    def("StopMacro", function()
        S().macroRequest = { kind = "stop" }
    end)
    -- SlashCommands sends script text to FrameScript. Keep it opaque.
    local function recordScript(text)
        if type(text) == "string" then S().scriptRequest = text end
    end
    st.recordScript = recordScript
    def("RunScript", recordScript)
    -- SecureTemplates dispatches a resolved unit, button and modifier mask.
    if client == "forever" then
        def("C_ClickBindings.ExecuteBinding", function(targetToken, button, modifiers)
            if type(targetToken) == "string" and type(button) == "string" and type(modifiers) == "number" then
                S().clickBindingRequest = { targetToken = targetToken, button = button, modifiers = modifiers }
            end
        end)
    end

    -- Measured (CTProbe v21, gap C2; tools/clients/macro-icons.json): GetMacroIcons and GetMacroItemIcons append the game's full picker icon list in
    -- real picker order to the given table and return it (Era: 1,106 / 4,532; Forever: 2,688 / 25,038).
    local measuredIcons
    local function loadMacroIcons()
        if measuredIcons then return measuredIcons end
        local root, load, io_ = env.root or ".", env.loadfile or loadfile, env.io or io
        local path = root .. "/tools/clients/macro-icons.json"
        local f = io_ and io_.open(path, "r")
        local chunk = load and load(root .. "/CheckThat/Model/Json.lua")
        if not (f and chunk) then error("GetMacroIcons: cannot read " .. (f and "CheckThat/Model/Json.lua" or path), 0) end
        local jns = {}
        chunk("CheckThat", jns)
        local ok, data = pcall(jns.Json.Decode, f:read("*a"))
        f:close()
        local entry = ok and type(data) == "table" and type(data.clients) == "table" and data.clients[client] or nil
        if type(entry) ~= "table" then error("GetMacroIcons: " .. path .. " has no icons for " .. tostring(client), 0) end
        measuredIcons = entry
        return measuredIcons
    end
    -- C2: the shorter Forever 71346 capture omits twelve IDs without reordering
    -- any other icons. The 71427 capture inserts one ID in the longer list.
    local omittedIcons = { [7949968]=true, [7967615]=true, [7949948]=true, [7949969]=true,
        [7967612]=true, [7949967]=true, [7967614]=true, [7967613]=true,
        [7949947]=true, [7949972]=true, [7949949]=true, [7949946]=true }
    local function fillMeasuredIcons(fnName)
        return function(t)
            if type(t) ~= "table" then return nil end
            local list = loadMacroIcons()[fnName]
            local state = fnName == "GetMacroItemIcons" and S()
            local profile = state and state.macros and state.macros.itemIconProfile
            for i = 1, #(list or {}) do
                if i == 8108 and profile == "71427-25039" then t[#t + 1] = 7957679 end
                if profile ~= "71346-25026" or not omittedIcons[list[i]] then t[#t + 1] = list[i] end
            end
            return t
        end
    end
    def("GetMacroIcons", fillMeasuredIcons("GetMacroIcons"))
    def("C_Macro.GetNumIcons", function() return #loadMacroIcons().GetMacroIcons end)
    def("GetMacroItemIcons", fillMeasuredIcons("GetMacroItemIcons"))
    def("GetLooseMacroIcons", fillMeasuredIcons("GetLooseMacroIcons"))
    def("GetLooseMacroItemIcons", fillMeasuredIcons("GetLooseMacroItemIcons"))
    -- wiki: API ConsoleGetAllCommands(): a list of ConsoleCommandInfo { command, help, category, commandType }.
    -- Measured (CTProbe v21, gap C1; tools/clients/console-commands.json): every command row the game listed (1,644 Era, 1,876 Forever) with its
    -- measured category, commandType and help text. Any extra CVar a test or addon set joins with Default category and empty help. Sorted by name.
    -- The file is read once for each client. A harness without root, loadfile or io reads from the working directory with the host's own, as
    -- fake_encoding does; a file that cannot be read or decoded raises an error, as the rows would otherwise vanish without a trace.
    local measuredRows
    local function measuredCommands()
        if measuredRows then return measuredRows end
        local root, load, io_ = env.root or ".", env.loadfile or loadfile, env.io or io
        local path = root .. "/tools/clients/console-commands.json"
        local f = io_ and io_.open(path, "r")
        local chunk = load and load(root .. "/CheckThat/Model/Json.lua")
        if not (f and chunk) then error("ConsoleGetAllCommands: cannot read " .. (f and "CheckThat/Model/Json.lua" or path), 0) end
        local jns = {}
        chunk("CheckThat", jns)
        local ok, data = pcall(jns.Json.Decode, f:read("*a"))
        f:close()
        local entry = ok and type(data) == "table" and type(data.clients) == "table" and data.clients[client] or nil
        if type(entry) ~= "table" or type(entry.commands) ~= "table" then error("ConsoleGetAllCommands: " .. path .. " has no commands for " .. tostring(client), 0) end
        measuredRows = entry.commands
        return measuredRows
    end
    -- Classic/Constants.lua passes an empty table. Keep the census values separate from caller writes.
    local constants = {}
    for k, v in pairs(rawget(_G, "STATIC_CONSTANTS") or {}) do
        if type(v) == "number" then constants[k] = v end
    end
    def("RegisterStaticConstants", function(target)
        for k, v in pairs(constants) do target[k] = v end
    end)
    -- ScriptErrors uses this with debugstack. Never inspect simulator or host frames.
    def("debuglocals", function(level, skipObjects)
        level = tonumber(level) or 1
        if level < 1 or level > 200 or level % 1 ~= 0 then return nil end
        local frame = debug.getinfo(level + 1, "S")
        if not frame or not env.isAddonSource(frame.source) then return nil end
        local out = {}
        for index = 1, 200 do
            local name, value = debug.getlocal(level + 1, index)
            if not name then break end
            local kind = type(value)
            if name:sub(1, 1) ~= "(" and not (skipObjects and (kind == "function" or kind == "userdata")) then
                local text
                if kind == "string" then text = ("%q"):format(value:sub(1, 256))
                elseif kind == "boolean" or kind == "number" or kind == "nil" then text = tostring(value)
                else text = "<" .. kind .. ">" end
                out[#out + 1] = name .. " = " .. text
            end
        end
        return table.concat(out, "\n")
    end)
    -- Only simulate registered CVars and the local reload signal. Never pass text to a host interpreter.
    def("ConsoleExec", function(text, history)
        if type(text) ~= "string" or text:find("[;%c]") then return false end
        local name, value = text:match("^%s*(%S+)%s*(.-)%s*$")
        if not name then return false end
        if name:lower() == "set" then
            name, value = value:match("^(%S+)%s+(.+)$")
            if not name then return false end
        end
        if name:lower() == "reloadui" and value == "" then
            call("C_UI.Reload")
        else
            local known = call("GetCVar", name) ~= nil
            if not known then
                for _, row in ipairs(measuredCommands()) do
                    if row.commandType == 0 and row.command:lower() == name:lower() then known = true; break end
                end
            end
            if not known then
                if st.onDefault then st.onDefault("ConsoleExec", text, history) end
                return false
            end
            if value ~= "" and not call("SetCVar", name, value) then return false end
        end
        if history then
            st.consoleHistory = st.consoleHistory or {}
            st.consoleHistory[#st.consoleHistory + 1] = text
        end
        return true
    end)
    -- C3 records metadata, never a player's current value. Some listed CVars return
    -- nothing, while others return seven results even with a nil default.
    do
        local flags
        def("C_CVar.GetCVarInfo", function(name)
            if not flags then
                flags = {}
                for _, row in ipairs(measuredCommands()) do
                    if row.flags then flags[row.command:lower()] = row.flags end
                end
            end
            local key = type(name) == "string" and name:lower()
            local bits = flags[key]
            if key == "autorangedcombat" and st.has71427CVarMetadata() then bits = "01010" end
            if bits == "nnnnn" then return end
            local value = call("C_CVar.GetCVar", name)
            if not bits and value == nil then return nil end
            bits = bits or "00000"
            return value, call("C_CVar.GetCVarDefault", name), bits:sub(1, 1) == "1", bits:sub(2, 2) == "1",
                bits:sub(3, 3) == "1", bits:sub(4, 4) == "1", bits:sub(5, 5) == "1"
        end, true)
    end
    def("ConsoleGetAllCommands", function()
        local names, seen = {}, {}
        for _, source in ipairs({ env.cvars or {}, st.cvars or {} }) do
            for name in pairs(source) do
                if type(name) == "string" and not seen[name:lower()] then seen[name:lower()] = true; names[#names + 1] = name end
            end
        end
        table.sort(names, function(a, b) return a:lower() < b:lower() end)
        local enum = rawget(_G, "Enum")
        local typ = type(enum) == "table" and type(enum.ConsoleCommandType) == "table" and enum.ConsoleCommandType.Cvar or 0
        local cat = type(enum) == "table" and type(enum.ConsoleCategory) == "table" and enum.ConsoleCategory.Default or 5
        local out, measured = {}, {}
        for _, row in ipairs(measuredCommands()) do
            if type(row) == "table" and type(row.command) == "string" then measured[row.command:lower()] = row end
        end
        for i, name in ipairs(names) do
            local row = measured[name:lower()]
            if row then measured[name:lower()] = nil end
            out[i] = { command = name, help = row and row.help or "", category = row and row.category or cat, commandType = row and row.commandType or typ }
        end
        for _, row in pairs(measured) do out[#out + 1] = { command = row.command, help = row.help or "", category = row.category, commandType = row.commandType } end
        table.sort(out, function(a, b) return a.command:lower() < b.command:lower() end)
        return out
    end)
    -- ConsoleDocumentation gives the event payloads. Blizzard_Console starts at 14 pixels
    -- and feeds the font event back through the setter, so only changes emit the event.
    def("ConsoleGetFontHeight", function() return st.consoleFontHeight or 14 end)
    def("ConsoleSetFontHeight", function(height)
        if type(height) ~= "number" or height <= 0 or height >= math.huge or height ~= height then return end
        if height == (st.consoleFontHeight or 14) then return end
        st.consoleFontHeight = height
        fire("CONSOLE_FONT_SIZE_CHANGED")
    end)
    def("SetConsoleKey", function(key)
        if type(key) == "string" then st.consoleKey = key end
    end)
    def("ConsoleIsActive", function()
        local console = rawget(_G, "DeveloperConsole")
        if not console then return false end
        local saved = rawget(console, "savedVars")
        if saved then return saved.isShown == true end
        return console:IsShown()
    end)
    def("ConsoleEcho", function(text, history, prefix)
        if type(text) ~= "string" then return false end
        if history then
            st.consoleHistory = st.consoleHistory or {}
            st.consoleHistory[#st.consoleHistory + 1] = text
        end
        fire("CONSOLE_MESSAGE", (prefix or "") .. text, Enum.ConsoleColorType.EchoColor)
        return true
    end)
    def("ConsolePrintAllMatchingCommands", function(partial)
        if type(partial) ~= "string" then return end
        partial = partial:lower()
        for _, row in ipairs(ConsoleGetAllCommands()) do
            if row.command:sub(1, #partial):lower() == partial then
                fire("CONSOLE_MESSAGE", row.command, Enum.ConsoleColorType.DefaultColor)
            end
        end
    end)
    do
        -- LogDocumentation gives priorities and message types. Retain the records in the
        -- fake session and publish the ConsoleDocumentation text payload.
        local function log(priority, message)
            if type(priority) ~= "number" or type(message) ~= "string" then return end
            st.consoleLog = st.consoleLog or {}
            st.consoleLog[#st.consoleLog + 1] = { priority = priority, message = message }
            fire("CONSOLE_LOG", message)
        end
        def("C_Log.LogMessageWithPriority", log)
        def("C_Log.LogMessage", function(message) log(Enum.LogPriority.Normal, message) end)
        def("C_Log.LogErrorMessage", function(message) log(Enum.LogPriority.Error, message) end)
        def("C_Log.LogWarningMessage", function(message) log(Enum.LogPriority.Warning, message) end)
    end
    -- ErrorUtil sets an override relative to the current stack and then clears it
    -- with nil. ScriptErrors uses the same frame numbering as debugstack.
    def("GetCallstackHeight", function()
        local height = 0
        while debug.getinfo(height + 2, "f") do height = height + 1 end
        return height
    end)
    def("GetErrorCallstackHeight", function() return st.errorCallstackHeight end)
    def("SetErrorCallstackHeight", function(height)
        if height == nil or type(height) == "number" then st.errorCallstackHeight = height end
    end)
    -- wiki: API C_Traits.GenerateImportString(configID); the layout of Blizzard_ClassTalentImportExport (ClassTalentImportExportMixin:WriteLoadoutContent):
    -- serialization version 2 (8 bits), specID (16), the tree hash (128 bits), then for every node of the tree in the tree's order: selected (1);
    -- if selected: purchased (1), partially ranked (1) and its ranks (6), choice node (1) and the selected entry's index (2). Written little-endian
    -- six bits to the character of the base64 alphabet. A config the state lacks gives "" (an empty loadout of the idle character has no tree).
    local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    def("C_Traits.GenerateImportString", function(configID)
        local tr = S() and S().traits
        local config = type(tr) == "table" and type(tr.configs) == "table" and tr.configs[configID] or nil
        if type(config) ~= "table" then return "" end
        local bits = {}
        local function put(value, width) for i = 0, width - 1 do bits[#bits + 1] = math.floor(value / 2 ^ i) % 2 end end
        put(tr.serializationVersion or 2, 8); put(tonumber(config.specID) or 0, 16)
        local treeID = type(config.treeIDs) == "table" and config.treeIDs[1] or config.treeID
        local tree = type(tr.trees) == "table" and tr.trees[treeID] or nil
        local hash = type(tree) == "table" and type(tree.hash) == "table" and tree.hash or {}
        for i = 1, 16 do put(tonumber(hash[i]) or 0, 8) end
        for _, nodeID in ipairs(type(tree) == "table" and tree.nodes or {}) do
            local nodes = config.nodes or tr.nodes
            local node = type(nodes) == "table" and nodes[nodeID] or {}
            local ranks = tonumber(node.ranksPurchased) or 0
            local active = tonumber(node.activeRank) or ranks
            local granted = active - ranks > 0
            local purchased = ranks > 0
            if granted or purchased then
                put(1, 1); put(purchased and 1 or 0, 1)
                if purchased then
                    local max = tonumber(node.maxRanks) or ranks
                    if ranks < max then put(1, 1); put(ranks, 6) else put(0, 1) end
                    local choice = type(node.entryIDs) == "table" and #node.entryIDs > 1
                    if choice then
                        put(1, 1)
                        local index = 0
                        for i, id in ipairs(node.entryIDs) do if node.activeEntry and node.activeEntry.entryID == id then index = i - 1 end end
                        put(index, 2)
                    else put(0, 1) end
                end
            else put(0, 1) end
        end
        local out = {}
        for i = 1, #bits, 6 do
            local v = 0
            for j = 0, 5 do v = v + (bits[i + j] or 0) * 2 ^ j end
            out[#out + 1] = B64:sub(v + 1, v + 1)
        end
        return table.concat(out)
    end)
    -- Match the scrapping machine slot check. Keep the legacy ID fixture as a fallback.
    def("C_Item.CanScrapItem", function(loc)
        if type(loc) ~= "table" or loc.equipmentSlotIndex then return false end
        local id = call("C_Item.GetItemID", loc)
        local state = S()
        local item = state and loc.bagID and itemAt(state, loc.bagID, loc.slotIndex)
        if item and item.scrappable ~= nil then return item.scrappable == true end
        local s = state and state.scrapping
        return id ~= nil and type(s) == "table" and type(s.items) == "table" and s.items[id] == true
    end)
    -- wiki: API C_Item.IsBoundToAccountUntilEquip(itemLoc): true for an item in a bag that binds to the account until equipped (the bind type of its
    -- item record is Enum.ItemBind.ToBnetAccountUntilEquipped); a worn item is bound already. False when the record has no bind type.
    def("C_Item.IsBoundToAccountUntilEquip", function(loc)
        if type(loc) ~= "table" or loc.equipmentSlotIndex then return false end
        local id = call("C_Item.GetItemID", loc)
        if id == nil then return false end
        return call("C_Item.IsItemBindToAccountUntilEquip", call("C_Item.GetItemLink", loc) or id)
    end)
    -- CUF profile options and positions are independent per name. Older callers omit the left anchor.
    -- The legacy CUF panel saves one copy when it selects or applies a profile, then restores it on cancel.
    do
        local function profiles() return area("raidProfiles") end
        local function profile(name)
            for i, p in ipairs(profiles()) do if p.name == name then return p, i end end
        end
        def("GetMaxNumCUFProfiles", function() return profiles().max or 5 end)
        def("HasLoadedCUFProfiles", function() return profiles().loaded ~= false end)
        def("GetNumRaidProfiles", function() return #profiles() end)
        def("GetRaidProfileName", function(i) local p = profiles()[i]; return p and p.name end)
        def("RaidProfileExists", function(name) return profile(name) ~= nil end)
        def("CreateNewRaidProfile", function(name)
            local rows = profiles()
            if type(name) == "string" and name ~= "" and not profile(name) and #rows < d.GetMaxNumCUFProfiles() then
                rows[#rows + 1] = { name = name, options = {} }
            end
        end)
        def("DeleteRaidProfile", function(name)
            local _, i = profile(name)
            if i then
                local rows = profiles()
                table.remove(rows, i)
                if rows.savedCopy and rows.savedCopy.name == name then rows.savedCopy = nil end
            end
        end)
        def("SaveRaidProfileCopy", function(name)
            local p = profile(name)
            if p then
                profiles().savedCopy = {
                    name = name,
                    options = p.options and _G.CopyTable(p.options),
                    position = p.position and _G.CopyTable(p.position),
                }
            end
        end)
        def("RaidProfileHasUnsavedChanges", function()
            local saved = profiles().savedCopy
            local p = saved and profile(saved.name)
            if not p then return false end
            return not _G.tCompare(p.options or {}, saved.options or {})
                or not _G.tCompare(p.position or {}, saved.position or {})
        end)
        def("RestoreRaidProfileFromCopy", function()
            local saved = profiles().savedCopy
            local p = saved and profile(saved.name)
            if p then
                p.options = saved.options and _G.CopyTable(saved.options)
                p.position = saved.position and _G.CopyTable(saved.position)
            end
        end)
        def("SetRaidProfileOption", function(name, key, value)
            local p = profile(name)
            if p then p.options = p.options or {}; p.options[key] = value end
        end)
        def("GetRaidProfileOption", function(name, key)
            local p = profile(name)
            if p then return (p.options or {})[key] end
        end)
        def("GetRaidProfileFlattenedOptions", function(name)
            local p = profile(name)
            if not p then return end
            local t = {}
            for k, v in pairs(p.options or {}) do t[k] = v end
            return t
        end)
        def("SetRaidProfileSavedPosition", function(name, ...)
            local p = profile(name)
            if p then p.position = { n = select("#", ...), ... } end
        end)
        def("GetRaidProfileSavedPosition", function(name)
            local p = profile(name)
            if p and p.position then return unpack(p.position, 1, p.position.n or #p.position) end
        end)
    end

    -- PaperDollFrame walks sparse title IDs. C_Texture title icons instead identify game programs.
    do
        def("GetNumTitles", function()
            local last = 0
            for i in pairs(S().titles or {}) do if type(i) == "number" then last = math.max(last, i) end end
            return last
        end)
        def("IsTitleKnown", function(id) local t = (S().titles or {})[id]; return t ~= nil and t.known == true end)
        def("GetTitleName", function(id)
            local t = (S().titles or {})[id]
            if t then return t.name, t.playerTitle ~= false end
        end)
        def("GetCurrentTitle", function() return (S().titles or {}).current or -1 end)
        def("SetCurrentTitle", function(id)
            if id ~= -1 and not d.IsTitleKnown(id) then return end
            if d.GetCurrentTitle() == id then return end
            area("titles").current = id
            fire("UNIT_NAME_UPDATE", "player")
        end)
        local function icon(program, version, sub)
            local versions = area("titleIcons")[program]
            local value = versions and versions[version]
            if type(value) == "table" then return value[sub or "default"] end
            return value
        end
        def("C_Texture.SetTitleIconTexture", function(texture, program, version, sub)
            texture:SetTexture(icon(program, version, sub))
        end)
        def("C_Texture.ClearTitleIconTexture", function(texture) texture:SetTexture(nil) end)
        def("C_Texture.IsTitleIconTextureReady", function(program, version, sub) return icon(program, version, sub) ~= nil end)
        def("C_Texture.GetTitleIconTexture", function(program, version, callback, sub)
            local id = icon(program, version, sub)
            later(function() callback(id ~= nil, id or 0) end)
        end)
    end

    -- AchievementUI and LegacySystemUtil use both category/index and direct ID queries.
    do
        local function records() return area("achievements") end
        def("CanShowAchievementUI", function() return records().available == true end)
        local function ids(category, text)
            local out = {}
            for id, row in pairs(records()) do
                if type(id) == "number" and (not category or row.categoryID == category)
                    and (not text or (row.name or ""):lower():find(text, 1, true)) then out[#out + 1] = id end
            end
            table.sort(out)
            return out
        end
        -- AchievementInfoDocumentation, GuildNews and PVPUI. The guild feature flag
        -- does not change which records are guild achievements.
        local function achievement(id)
            if type(id) == "number" then return records()[id] end
        end
        def("C_AchievementInfo.AreGuildAchievementsEnabled", function() return records().guildEnabled == true end)
        def("C_AchievementInfo.IsValidAchievement", function(id) return achievement(id) ~= nil end)
        def("C_AchievementInfo.IsGuildAchievement", function(id)
            local row = achievement(id)
            return row ~= nil and row.isGuild == true
        end)
        def("C_AchievementInfo.GetRewardItemID", function(id)
            local row = achievement(id)
            return row and row.rewardItemID
        end)
        def("C_AchievementInfo.GetSupercedingAchievements", function(id)
            local row = achievement(id)
            return _G.CopyTable(row and row.supercedingAchievements or {})
        end)
        local function points(rows, guild)
            local total, any = 0, false
            for id, row in pairs(records()) do
                if type(id) == "number" and (row.isGuild == true) == guild and rows[id] and rows[id].completed then
                    total, any = total + (row.points or 0), true
                end
            end
            return total, any
        end
        def("GetTotalAchievementPoints", function(guild) return (points(records(), guild == true)) end)
        def("HasCompletedAnyAchievement", function() return select(2, points(records(), false)) end)

        -- Both AchievementUI comparison panels consume completed, month, day, year.
        -- Keep the pending response tied to this request even when reselecting the same unit.
        local function comparison()
            local a = records()
            local request = a.comparison
            if request and request.guid == call("UnitGUID", request.unit) then
                return a.comparisons[request.unit], request
            end
        end
        def("SetAchievementComparisonUnit", function(unit)
            local a, guid = records(), call("UnitGUID", unit)
            if not guid or not (a.comparisons and a.comparisons[unit]) then return false end
            local request = { unit = unit, guid = guid }
            a.comparison = request
            later(function()
                local _, current = comparison()
                if current == request then fire("INSPECT_ACHIEVEMENT_READY", guid) end
            end)
            return true
        end)
        def("ClearAchievementComparisonUnit", function() records().comparison = nil end)
        def("GetAchievementComparisonInfo", function(id)
            local rows = comparison()
            if not rows or not achievement(id) then return nil end
            local row = rows[id] or {}
            return row.completed == true, row.month, row.day, row.year
        end)
        def("GetComparisonAchievementPoints", function() return (points(comparison() or {}, false)) end)
        def("C_AchievementInfo.SetPortraitTexture", function(texture)
            local _, request = comparison()
            if request then d.SetPortraitTexture(texture, request.unit) end
        end)
        def("GetCategoryList", function()
            local list = {}
            for i, c in ipairs(records().categories or {}) do list[i] = c.id end
            return list
        end, true)
        def("GetCategoryInfo", function(id)
            for _, c in ipairs(records().categories or {}) do
                if c.id == id then return c.name, c.parentID or -1, c.flags or 0 end
            end
        end)
        def("GetAchievementCategory", function(id) local r = records()[id]; return r and r.categoryID end)
        def("GetCategoryNumAchievements", function(category)
            local rows, done = ids(category), 0
            for _, id in ipairs(rows) do if records()[id].completed then done = done + 1 end end
            return #rows, done, #rows - done
        end)
        def("GetAchievementInfo", function(id, index)
            if index then id = ids(id)[index] end
            local r = records()[id]
            if r then return id, r.name, r.points or 0, r.completed == true, r.month, r.day, r.year, r.description or "",
                r.flags or 0, r.icon, r.rewardText or "", r.isGuild == true, r.wasEarnedByMe == true, r.earnedBy or "" end
        end)
        def("GetAchievementNumCriteria", function(id)
            local r = records()[id]
            if r then return #(r.criteria or {}) end
        end)
        def("GetAchievementLink", function(id) local r = records()[id]; if r then return r.link end end)
        def("SetAchievementSearchString", function(text)
            local results = text and text ~= "" and ids(nil, text:lower()) or {}
            records().results = results
            -- LegacyChallenges retries selection when the latest search announces its results.
            if client == "forever" then
                later(function()
                    if records().results == results then fire("ACHIEVEMENT_SEARCH_UPDATED") end
                end)
            end
        end)
        def("ClearAchievementSearchString", function() records().results = nil end)
        def("GetNumFilteredAchievements", function() return #(records().results or {}) end)
        def("GetFilteredAchievementID", function(i) return (records().results or {})[i] end)
        local function tracked(id)
            for i, value in ipairs(records().tracked or {}) do if value == id then return i end end
        end
        def("IsTrackedAchievement", function(id) return tracked(id) ~= nil end)
        def("GetNumTrackedAchievements", function() return #(records().tracked or {}) end)
        def("GetTrackedAchievements", function() return unpack(records().tracked or {}) end)
        def("AddTrackedAchievement", function(id)
            local a = records()
            if not a[id] or tracked(id) then return end
            a.tracked = a.tracked or {}
            table.insert(a.tracked, id)
            fire("TRACKED_ACHIEVEMENT_LIST_CHANGED", id, true)
        end)
        def("RemoveTrackedAchievement", function(id)
            local i = tracked(id)
            if i then table.remove(records().tracked, i); fire("TRACKED_ACHIEVEMENT_LIST_CHANGED", id, false) end
        end)
    end

    -- wiki: API GetAchievementCriteriaInfo(achievementID, criteriaIndex [, countHidden]): criteriaString, criteriaType, completed, quantity,
    -- reqQuantity, charName, flags, assetID, quantityString, criteriaID, eligible. From the achievements area { [id] = { criteria = { { ...fields } } } };
    -- nil for an achievement or a criterion the state does not hold.
    def("GetAchievementCriteriaInfo", function(id, index)
        local a = S() and S().achievements
        local c = type(a) == "table" and type(a[id]) == "table" and type(a[id].criteria) == "table" and a[id].criteria[tonumber(index) or 0] or nil
        if type(c) ~= "table" then return nil end
        return c.criteriaString or "", c.criteriaType or 0, c.completed and true or false, c.quantity or 0, c.reqQuantity or 0, c.charName or "",
            c.flags or 0, c.assetID or 0, c.quantityString or tostring(c.quantity or 0), c.criteriaID or index, c.eligible ~= false
    end)
    return d
end
