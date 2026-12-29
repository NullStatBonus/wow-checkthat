-- Offline level 9 (#408): the secure handler functions of Blizzard_RestrictedAddOnEnvironment/SecureHandlers.lua and the
-- inline handlers of SecureHandlerTemplates.xml, ported from the forever and classic_era sources (read, not copied whole).
-- What is modeled: SecureHandler_OnLoad (Execute, WrapScript, UnwrapScript, SetFrameRef on the frame), the OnClick, OnSimpleEvent,
-- OnMouseUpDown, OnMouseWheel, StateOnAttributeChanged and AttributeOnAttributeChanged handlers, SecureHandlerExecute,
-- SecureHandlerWrapScript, SecureHandlerUnwrapScript, SecureHandlerSetFrameRef, GetFrameHandle, GetFrameHandleFrame and
-- GetManagedEnvironment. A snippet runs in a plain table environment (the header's managed environment) with self and owner
-- as frame handles (GetAttribute, SetAttribute, GetName, GetID, GetParent, GetFrameRef, Show, Hide, IsShown, IsVisible,
-- GetWidth, GetHeight, IsProtected). Not modeled: the restricted environment's other functions, the drag handlers' cursor
-- pickup, taint, and the secure state driver's own snippets. Returns install(st, H).
return function(st, H)
    local newproxy = H.hostNewproxy or newproxy -- the fake client's proxies are not the addon's finalizers (tools/entry_runner.lua counts those)
    -- The Lua 5.1 scanner (tools/lua51_check.lua), loaded now while the runner still shows its globals; nil when the file is not there.
local lua51Scan
do
    local src = debug and debug.getinfo and debug.getinfo(1, "S").source or ""
    local dir = src:match("^@(.*)[/\\][^/\\]+$") or "tests"
    local chunk = loadfile(dir .. "/../tools/lua51_check.lua") or loadfile("tools/lua51_check.lua")
    local okLoad, mod = pcall(function() return chunk and chunk() end)
    if okLoad and type(mod) == "table" and mod.checkText then lua51Scan = mod end
end
local function isFrame(f) return type(f) == "table" and type(f.GetAttribute) == "function" and type(f.SetScript) == "function" end
    local handles, frameOf, envs = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
    local function inCombat() return _G.InCombatLockdown and _G.InCombatLockdown() end
    local function soft(err) local h = _G.geterrorhandler and _G.geterrorhandler(); if h then pcall(h, err) end end

    local Handle = {}
    Handle.__index = Handle
    local function handleOf(f)
        if not isFrame(f) then return nil end
        local h = handles[f]
        if not h then h = setmetatable({}, Handle); handles[f] = h; frameOf[h] = f end
        return h
    end
    local function unwrapValue(v) return v end
    function Handle:GetAttribute(name) return frameOf[self]:GetAttribute(name) end
    function Handle:SetAttribute(name, value) H.setAttr(frameOf[self], name, unwrapValue(value)) end
    function Handle:GetName() return frameOf[self]:GetName() end
    function Handle:GetID() return frameOf[self]:GetID() end
    function Handle:GetParent() local p = frameOf[self]:GetParent(); return p and handleOf(p) or nil end
    function Handle:GetFrameRef(label) return frameOf[self]:GetAttribute("frameref-" .. tostring(label)) end
    function Handle:Show() H.setShown(frameOf[self], true) end
    function Handle:Hide() H.setShown(frameOf[self], false) end
    function Handle:IsShown() return frameOf[self]:IsShown() end
    function Handle:IsVisible() return frameOf[self]:IsVisible() end
    function Handle:GetWidth() return frameOf[self]:GetWidth() end
    function Handle:GetHeight() return frameOf[self]:GetHeight() end
    function Handle:IsProtected() return frameOf[self]:IsProtected() end
    -- RestrictedFrames.lua HANDLE:CallMethod(methodName, ...): validates handle and string name, scrubs non-primitive arguments
    -- to nil (matching scrub(...)), calls frame[methodName] outside restricted execution (sending invalid-method or runtime
    -- errors to SoftError so execution continues), and returns nothing.
    function Handle:CallMethod(methodName, ...)
        local f = frameOf[self]
        if not f then error("Invalid control handle") end
        if type(methodName) ~= "string" then error("Method name must be a string") end
        local fn = f[methodName]
        if type(fn) ~= "function" then
            soft("Invalid method '" .. methodName .. "'")
            return
        end
        local n = select("#", ...)
        local args = { ... }
        for i = 1, n do
            local t = type(args[i])
            if t ~= "number" and t ~= "string" and t ~= "boolean" then args[i] = nil end
        end
        local ok, err = xpcall(fn, H.noteError, f, unpack(args, 1, n))
        if not ok then soft(err) end
    end
    -- The binding methods of a handle (RestrictedFrames.lua) change override bindings, which the fake client does not keep.
    for _, m in ipairs({ "ClearBindings", "ClearBinding", "SetBinding", "SetBindingClick", "SetBindingSpell", "SetBindingMacro", "SetBindingItem" }) do
        Handle[m] = function() end
    end
    -- Any other method a frame has runs on the frame (Enable, Disable, SetPoint, ...), with a handle argument as its frame.
    -- Only the methods RestrictedFrames.lua lists (forever and classic_era HANDLE:*): any other method of the frame is nil on a handle.
    local ALLOWED = {}
    for name in ([[AddToAutoHide ClearAllPoints Disable Enable EnableGamePadButton EnableGamePadStick EnableKeyboard EnableMouse
        GetEffectiveAttribute GetEffectiveScale GetFrameLevel GetFrameStrata GetMousePosition GetNumPoints GetObjectType GetPoint GetRect
        GetScale IsGamePadButtonEnabled IsGamePadStickEnabled IsKeyboardEnabled IsMouseClickEnabled IsMouseEnabled IsMouseMotionEnabled
        IsObjectType IsUnderMouse Lower Raise RegisterAutoHide SetAllPoints SetAlpha SetFrameLevel SetFrameStrata SetHeight SetID SetParent
        SetPoint SetScale SetWidth UnregisterAutoHide]]):gmatch("%S+") do ALLOWED[name] = true end
    local plainIndex = Handle.__index
    Handle.__index = function(h, k)
        local own = plainIndex[k]
        if own ~= nil then return own end
        local f = frameOf[h]
        if f and ALLOWED[k] and type(f[k]) == "function" then
            return function(self, ...)
                local args = { ... }
                for i = 1, select("#", ...) do if frameOf[args[i]] then args[i] = frameOf[args[i]] end end
                return f[k](f, unpack(args, 1, select("#", ...)))
            end
        end
    end

    _G.GetFrameHandle = function(frame, noError)
        local h = handleOf(frame)
        if not h and not noError then error("Invalid frame handle", 2) end
        return h
    end
    _G.GetFrameHandleFrame = function(handle) return frameOf[handle] end
    -- The functions of the restricted environment (RestrictedExecution.lua, LOCAL_Restricted_Global_Functions and the table
    -- namespace) and the string, math and select helpers the client adds to it.
    -- Level 9 (fix/l9-last): a table the restricted environment makes is a restricted table, a userdata to code outside it
    -- (RestrictedTables, C code: type() inside the environment says "table", outside says "userdata"). OPie's Ware reads such a
    -- table through C_Widget-style handles by checking type(v) == "userdata" (Ware.lua wrapValue), so a plain table here made
    -- its handle write into a plain table. The restricted functions below take the proxy and work on the table behind it.
    -- newtable(...) fills the array with its arguments, as OPie's Kindred needs (newtable(frame, attr, values, key)).
    local backing = setmetatable({}, { __mode = "k" })
    local proto = newproxy(true)
    local pmt = getmetatable(proto)
    pmt.__index = function(p, k) return backing[p][k] end
    pmt.__newindex = function(p, k, v) backing[p][k] = v end -- a nil key raises "table index is nil", as a table does
    pmt.__len = function(p) return #backing[p] end
    local function raw(t) return backing[t] or t end
    local function newtable(...)
        local p = newproxy(proto)
        backing[p] = { ... }
        return p
    end
    local wipe
    local function copytable(t)
        local c = {}
        for k, v in pairs(raw(t)) do c[k] = (type(v) == "table" or backing[v]) and copytable(v) or v end
        local p = newproxy(proto); backing[p] = c
        return p
    end
    wipe = function(t) local r = raw(t); for k in pairs(r) do r[k] = nil end; return t end
    local rtable = { newtable = newtable, copytable = copytable, wipe = wipe,
        pairs = function(t) return pairs(raw(t)) end, ipairs = function(t) return ipairs(raw(t)) end,
        next = function(t, k) return next(raw(t), k) end, unpack = function(t, ...) return unpack(raw(t), ...) end,
        insert = function(t, ...) return table.insert(raw(t), ...) end, remove = function(t, ...) return table.remove(raw(t), ...) end,
        sort = function(t, ...) return table.sort(raw(t), ...) end, concat = function(t, ...) return table.concat(raw(t), ...) end,
        maxn = function(t) return table.maxn(raw(t)) end,
        -- gsub whose replacement may be a restricted table (RestrictedTables.lua rtgsub)
        rtgsub = function(s, pattern, repl, n) return string.gsub(s, pattern, raw(repl), n) end,
        type = function(v) if backing[v] then return "table" end return type(v) end }
    _G.rtable = rtable -- RestrictedTables.lua: the restricted-table functions an addon's own code may call
    local BASE = { math = math, string = string, tonumber = tonumber, tostring = tostring, select = select, strsplit = function(...) return _G.strsplit(...) end,
        strjoin = function(...) return _G.strjoin(...) end, strtrim = function(...) return _G.strtrim(...) end, newtable = newtable, copytable = copytable,
        pairs = rtable.pairs, ipairs = rtable.ipairs, next = rtable.next, unpack = rtable.unpack, wipe = wipe, tinsert = rtable.insert, tremove = rtable.remove,
        type = rtable.type, rtgsub = rtable.rtgsub, print = function(...) return _G.print(...) end,
        table = { maxn = rtable.maxn, insert = rtable.insert, remove = rtable.remove, sort = rtable.sort, concat = rtable.concat, wipe = wipe, new = newtable } }
    -- RestrictedEnvironment.lua RESTRICTED_FUNCTIONS_SCOPE and DIRECT_MACRO_CONDITIONAL_NAMES: the string, math and macro-conditional globals
    -- a snippet calls by name (OPie's snippets call strmatch). Each is the client's own global when it has one, read at the call.
    local SCOPE = {}
    for name in ([[rawtype format gmatch gsub strbyte strchar strcmputf8i strconcat strfind strjoin strlen strlenutf8 strlower strmatch strrep
        strrev strsplit strsub strtrim strupper abs acos asin atan atan2 ceil cos deg exp floor frexp ldexp log log10 max min mod rad random
        sin tan SecureCmdOptionParse GetShapeshiftForm IsStealthed UnitExists UnitIsDead UnitIsGhost UnitPlayerOrPetInParty
        UnitPlayerOrPetInRaid GetBindingKey GetActionInfo HasAction GetActionBarPage GetBonusBarOffset GetBonusBarIndex HasBonusActionBar
        HasOverrideActionBar HasVehicleActionBar HasTempShapeshiftActionBar HasExtraActionBar GetExtraBarIndex GetOverrideBarIndex
        GetTempShapeshiftBarIndex GetVehicleBarIndex IsRightAltKeyDown IsLeftAltKeyDown IsAltKeyDown IsRightControlKeyDown IsLeftControlKeyDown IsControlKeyDown
        IsLeftShiftKeyDown IsRightShiftKeyDown IsShiftKeyDown IsModifierKeyDown IsModifiedClick GetMouseButtonClicked IsMounted IsSwimming
        IsSubmerged IsFlying IsFlyableArea IsAdvancedFlyableArea IsDrivableArea IsIndoors IsOutdoors CanExitVehicle]]):gmatch("%S+") do
        SCOPE[name] = true
    end
    -- Measured (gap W19, Era 1.15.9.71313 and Forever 1.60.1.71309): type() inside the environment answers "userdata" for a frame
    -- handle (self, owner, control) and for math, string and table, and the names above, print, GetBindingKey and GetActionInfo are functions.
    local plainType = rtable.type
    st.infrastructureProxy = newproxy
    function st.installInfrastructure(scope, installed)
        local stock = rawget(scope, "rtable")
        if type(stock) ~= "table" or type(scope.string.rtgsub) ~= "function" then return end
        for name in pairs(rtable) do
            if type(rawget(stock, name)) ~= "function" then return end
        end
        for _, name in ipairs({"InitFrameHandleNamespace", "GetFrameHandle", "GetFrameHandleFrame",
                "IsFrameHandle", "IsWritableRestrictedTable", "GetReadonlyRestrictedTable"}) do
            if type(rawget(scope, name)) ~= "function" then return end
        end
        -- Blizzard's surrogate copies the widget metatable. Supply the fixture's
        -- instance fields through that metatable so it sees explicit protection.
        local methods = {}
        for k, fn in pairs(Handle) do if k ~= "__index" then methods[k] = fn end end
        for k in pairs(ALLOWED) do
            if not methods[k] then methods[k] = function(h, ...) return Handle.__index(h, k)(h, ...) end end
        end
        scope.InitFrameHandleNamespace(methods)
        handleOf = function(f)
            if not isFrame(f) then return end
            if not handles[f] then
                local widget = setmetatable({ [0] = f[0] }, { __index = f })
                local h = scope.GetFrameHandle(widget)
                if h then handles[f], frameOf[h] = h, f end
            end
            return handles[f]
        end
        _G.GetFrameHandle = function(f, protected)
            local h = handleOf(f)
            if scope.IsFrameHandle(h, protected) then return h end
        end
        _G.GetFrameHandleFrame = function(h, protected, onlyProtected)
            local widget, flag = scope.GetFrameHandleFrame(h, protected, onlyProtected)
            if widget then return frameOf[h], flag end
        end
        for _, name in ipairs({"IsFrameHandle", "IsWritableRestrictedTable", "GetReadonlyRestrictedTable"}) do
            _G[name] = scope[name]
            installed(name)
        end
        -- The snippet and its caller must use the same proxy registry.
        _G.rtable, plainType = stock, stock.type
        for _, k in ipairs({"newtable", "copytable", "pairs", "ipairs", "next", "unpack", "wipe", "rtgsub"}) do
            BASE[k] = stock[k]
        end
        BASE.tinsert, BASE.tremove = stock.insert, stock.remove
        for k in pairs(BASE.table) do BASE.table[k] = stock[k == "new" and "newtable" or k] end
        string.rtgsub = stock.rtgsub
        installed("string.rtgsub")
    end
    BASE.type = function(v)
        if frameOf[v] or v == math or v == string or v == BASE.table then return "userdata" end
        return plainType(v)
    end
    local MATH_ALIAS = { mod = "fmod" }
    setmetatable(BASE, { __index = function(_, k)
        if not SCOPE[k] then return nil end
        if k == "rawtype" then return type end
        local fn = rawget(_G, k)
        if fn == nil then fn = math[MATH_ALIAS[k] or k] end
        return fn
    end })
    -- RestrictedEnvironment.lua (forever 1.60.1) ENV.RegisterAttributeDriver, UnregisterAttributeDriver, RegisterStateDriver,
    -- UnregisterStateDriver, RegisterUnitWatch, UnregisterUnitWatch: the snippet gives a frame handle, and the call goes to the global
    -- function of the same name with that handle's frame (the fake client's own state drivers). OPie's Kindred snippet calls them.
    for _, name in ipairs({ "RegisterAttributeDriver", "UnregisterAttributeDriver", "RegisterStateDriver", "UnregisterStateDriver",
            "RegisterUnitWatch", "UnregisterUnitWatch" }) do
        BASE[name] = function(handle, ...)
            local f = frameOf[handle]
            local fn = _G[name]
            if f and type(fn) == "function" then return fn(f, ...) end
        end
    end
    _G.GetManagedEnvironment = function(frame, create)
        local e = envs[frame]
        if not e and create then e = setmetatable({}, { __index = BASE }); e._G = e; envs[frame] = e end
        return e
    end
    -- C_Widget.IsFrameWidget(object): true for a frame
    -- A copy for this client: the table an earlier client or the test made stays as it was, so H.snapshot puts it back whole.
    local widget = {}
    if type(_G.C_Widget) == "table" then for k, v in pairs(_G.C_Widget) do widget[k] = v end end
    widget.IsFrameWidget = function(o) return isFrame(o) end
    _G.C_Widget = widget

    -- CallRestrictedClosure(self, signature, env, owner handle, body, self handle, ...): the snippet is the body of a function
    -- whose parameters the signature names; an error goes to the error handler and the call returns nothing.
    -- The maker is cached by signature and body; each environment gets its own closure, so a snippet that runs another snippet
    -- with the same body in another environment (re-entrant) keeps its own environment. The owner is restored after the call.
    local makers, closures = {}, setmetatable({}, { __mode = "k" })
    local scan = lua51Scan
    local function closure(self, signature, env, controlHandle, body, selfHandle, ...)
        local key = signature .. "\0" .. body
        local maker = makers[key]
        if maker == nil then
            -- The game runs Lua 5.1: a body LuaJIT accepts and 5.1 rejects (goto, 64-bit numbers) is no snippet
            local err
            for _, msg in ipairs(scan and scan.checkText(body, "snippet") or {}) do
                if not scan.isWarning(msg) then err = msg; break end
            end
            if not err then
                -- RestrictedExecution.lua line 79: the body is the body of a function whose parameters the signature names
                maker, err = loadstring("return function (" .. signature .. ") " .. body .. "\nend", "=*:snippet")
            end
            if not maker then soft(err); makers[key] = false; return end
            makers[key] = maker
        elseif maker == false then
            return
        end
        local perEnv = closures[env]
        if not perEnv then perEnv = {}; closures[env] = perEnv end
        local fn = perEnv[key]
        if not fn then fn = maker(); setfenv(fn, env); perEnv[key] = fn end
        local oldOwner, oldControl = env.owner, env.control
        env.owner, env.control = controlHandle, controlHandle
        local out = { pcall(fn, selfHandle, ...) }
        env.owner, env.control = oldOwner, oldControl
        if not out[1] then soft(out[2]); return end
        return unpack(out, 2)
    end
    -- Handle methods that run snippets or list children (RestrictedFrames.lua HANDLE:Run, RunFor, RunAttribute, ChildUpdate, GetChildren)
    function Handle:Run(body, ...)
        local f = frameOf[self]
        if type(body) ~= "string" then error("Invalid function body") end
        return closure(f, "self,...", _G.GetManagedEnvironment(f, true), self, body, self, ...)
    end
    function Handle:RunFor(other, body, ...)
        local f = frameOf[self]
        if other ~= nil and not frameOf[other] then error("Invalid handle for other frame") end
        if type(body) ~= "string" then error("Invalid function body") end
        return closure(f, "self,...", _G.GetManagedEnvironment(f, true), self, body, other, ...)
    end
    function Handle:RunAttribute(attr, ...)
        local f = frameOf[self]
        local body = f:GetAttribute(attr)
        if type(body) ~= "string" then error("Invalid snippet body") end
        return closure(f, "self,...", _G.GetManagedEnvironment(f, true), self, body, self, ...)
    end
    local function childHandles(f)
        local out = {}
        local kids = {}
        if type(f.GetChildren) == "function" then kids = { f:GetChildren() } end
        for _, c in ipairs(kids) do
            if handleOf(c) then out[#out + 1] = handleOf(c) end
        end
        return out
    end
    function Handle:GetChildren() return unpack(childHandles(frameOf[self])) end
    -- RestrictedFrames forwards handles to the stock hover driver when it is loaded.
    function Handle:RegisterAutoHide(duration)
        if st.hoverDriver then st.hoverDriver.RegisterAutoHide(frameOf[self], tonumber(duration)) end
    end
    function Handle:UnregisterAutoHide()
        if st.hoverDriver then st.hoverDriver.UnregisterAutoHide(frameOf[self]) end
    end
    function Handle:AddToAutoHide(handle)
        if not st.hoverDriver then return end
        if not frameOf[handle] then error("Invalid frame handle for AddToAutoHide", 2) end
        st.hoverDriver.AddToAutoHide(frameOf[self], frameOf[handle])
    end
    function Handle:GetChildList(tbl)
        for _, h in ipairs(childHandles(frameOf[self])) do tbl[#tbl + 1] = h end
        return tbl
    end
    function Handle:ChildUpdate(id, message)
        local f = frameOf[self]
        local attr = id ~= nil and "_childupdate-" .. tostring(id) or nil
        for _, h in ipairs(childHandles(f)) do
            local c = frameOf[h]
            if c:IsProtected() then
                local body = attr and c:GetAttribute(attr)
                if body == nil then body = c:GetAttribute("_childupdate") end
                if type(body) == "string" then closure(c, "self,scriptid,message", _G.GetManagedEnvironment(f, true), self, body, h, id ~= nil and tostring(id) or nil, message) end
            end
        end
    end
    local function selfExecute(self, signature, body, ...)
        if type(body) ~= "string" then return end
        local h = handleOf(self)
        if not h then error("Invalid 'self' frame handle") end
        return closure(self, signature, _G.GetManagedEnvironment(self, true), h, body, h, ...)
    end
    local function otherExecute(header, self, signature, body, ...)
        if type(body) ~= "string" then return end
        local control = handleOf(header)
        if not control then return (error("Invalid 'header' frame handle")) end
        local h = handleOf(self)
        if not h then return end
        return closure(self, signature, _G.GetManagedEnvironment(header, true), control, body, h, ...)
    end

    function _G.SecureHandler_OnSimpleEvent(self, attr)
        local body = self:GetAttribute(attr)
        if body then selfExecute(self, "self", body) end
    end
    function _G.SecureHandler_OnClick(self, attr, button, down)
        local body = self:GetAttribute(attr)
        if body then selfExecute(self, "self,button,down", body, button, down) end
    end
    function _G.SecureHandler_OnMouseUpDown(self, attr, button)
        local body = self:GetAttribute(attr)
        if body then selfExecute(self, "self,button", body, button) end
    end
    function _G.SecureHandler_OnMouseWheel(self, attr, delta)
        local body = self:GetAttribute(attr)
        if body then selfExecute(self, "self,delta", body, delta) end
    end
    function _G.SecureHandler_OnDragEvent(self, attr, button)
        local body = self:GetAttribute(attr)
        if body then selfExecute(self, "self,button,kind,value,...", body, button) end
    end
    function _G.SecureHandler_StateOnAttributeChanged(self, name, value)
        local id = name:match("^state%-(.+)")
        if id then
            local body = self:GetAttribute("_onstate-" .. id)
            if body then selfExecute(self, "self,stateid,newstate", body, id, value) end
        end
    end
    function _G.SecureHandler_AttributeOnAttributeChanged(self, name, value)
        if name:match("^_") then return end
        local body = self:GetAttribute("_onattributechanged")
        if body then selfExecute(self, "self,name,value", body, name, value) end
    end

    -- Wrapped scripts: preBody runs in the header's environment before the frame's own handler, postBody after it.
    local wrapped = setmetatable({}, { __mode = "k" }) -- wrapper function -> { orig, header, pre, post }
    local function eligible(f) return not inCombat() or f:IsProtected() end
    local function callOrig(w, self, ...)
        if type(w.orig) == "function" then local ok, err = xpcall(w.orig, H.noteError, self, ...); if not ok then soft(err) end end
    end
    local SIMPLE = { OnShow = { "self", "self,message" }, OnHide = { "self", "self,message" }, OnMouseWheel = { "self,offset", "self,message,offset" },
        OnDragStart = { "self,button,kind,value,...", "self,message,button" }, OnReceiveDrag = { "self,button,kind,value,...", "self,message,button" } }
    local function makeWrapper(script, w)
        local fn
        if script == "OnClick" or script == "OnDoubleClick" or script == "PreClick" or script == "PostClick" then
            fn = function(self, button, down, ...)
                local message, newbutton
                if eligible(self) then
                    newbutton, message = otherExecute(w.header, self, "self,button,down", w.pre, button, down)
                    if newbutton == false then return end
                    if newbutton then button = tostring(newbutton) end
                end
                callOrig(w, self, button, down, ...)
                if w.post and message ~= nil then otherExecute(w.header, self, "self,message,button,down", w.post, message, button, down) end
            end
        elseif script == "OnEnter" or script == "OnLeave" then
            fn = function(self, motion, ...)
                local allow, message
                local run = true
                if script == "OnEnter" then if motion then H.setAttr(self, "_wrapentered", true) else run = false end
                else if motion and self:GetAttribute("_wrapentered") then H.setAttr(self, "_wrapentered", nil) else run = false end end
                if run and eligible(self) then
                    allow, message = otherExecute(w.header, self, "self", w.pre)
                    if allow == false then return end
                end
                callOrig(w, self, motion, ...)
                if w.post and message ~= nil then otherExecute(w.header, self, "self,message", w.post, message) end
            end
        elseif script == "OnAttributeChanged" then
            fn = function(self, name, value, ...)
                local allow, message
                if not name:match("^_") and eligible(self) then
                    allow, message = otherExecute(w.header, self, "self,name,value", w.pre, name, value)
                    if allow == false then return end
                end
                callOrig(w, self, name, value, ...)
                if w.post and message ~= nil then otherExecute(w.header, self, "self,message,name,value", w.post, message, name, value) end
            end
        elseif SIMPLE[script] then
            fn = function(self, ...)
                local allow, message
                if eligible(self) then
                    allow, message = otherExecute(w.header, self, SIMPLE[script][1], w.pre, ...)
                    if allow == false then return end
                end
                callOrig(w, self, ...)
                if w.post and message ~= nil then otherExecute(w.header, self, SIMPLE[script][2], w.post, message, ...) end
            end
        end
        return fn
    end

    local function check(frame, what) if not isFrame(frame) then error(what, 3) end end
    local function api() if inCombat() then error("Cannot use SecureHandlers API during combat", 3) end end
    local function explicit(frame) local _, e = frame:IsProtected(); return e end
    function _G.SecureHandlerExecute(frame, body)
        check(frame, "Invalid header frame")
        if not explicit(frame) then error("Header frame must be explicitly protected", 2) end
        if type(body) ~= "string" then error("Invalid body", 2) end
        api()
        selfExecute(frame, "self", body)
    end
    function _G.SecureHandlerSetFrameRef(frame, label, ref)
        check(frame, "Invalid frame")
        if type(label) ~= "string" then error("Invalid body", 2) end
        check(ref, "Invalid reference frame")
        api()
        H.setAttr(frame, "frameref-" .. label, handleOf(ref))
    end
    function _G.SecureHandlerWrapScript(frame, script, header, preBody, postBody)
        check(frame, "Invalid frame")
        if type(script) ~= "string" then error("Invalid script id", 2) end
        if header then check(header, "Invalid header frame") end
        if not header or not explicit(header) then error("Header frame must be explicitly protected", 2) end
        if type(preBody) ~= "string" then error("Invalid pre-handler body", 2) end
        if postBody ~= nil and type(postBody) ~= "string" then error("Invalid post-handler body", 2) end
        api()
        if not frame:HasScript(script) then error("Frame does not support script '" .. script .. "'", 2) end
        local w = { orig = frame:GetScript(script), header = header, pre = preBody, post = postBody }
        local fn = makeWrapper(script, w)
        if not fn then error("Unsupported script type '" .. script .. "'", 2) end
        wrapped[fn] = w
        frame:SetScript(script, fn)
    end
    function _G.SecureHandlerUnwrapScript(frame, script)
        check(frame, "Invalid frame")
        if type(script) ~= "string" then error("Invalid script id", 2) end
        api()
        if not frame:HasScript(script) then error("Frame does not support script '" .. script .. "'", 2) end
        local w = wrapped[frame:GetScript(script)]
        if not w then return end
        frame:SetScript(script, w.orig)
        return w.header, w.pre, w.post
    end
    function _G.SecureHandler_OnLoad(self)
        self.Execute = function(s, body) return _G.SecureHandlerExecute(s, body) end
        self.WrapScript = function(s, frame, script, pre, post) return _G.SecureHandlerWrapScript(frame, script, s, pre, post) end
        self.UnwrapScript = function(s, frame, script) return _G.SecureHandlerUnwrapScript(frame, script) end
        self.SetFrameRef = function(s, id, frame) return _G.SecureHandlerSetFrameRef(s, id, frame) end
    end

    -- The handlers the XML templates have as inline bodies (SecureHandlerTemplates.xml), which the template data drops.
    local function s(attr, fn) return function(self, ...) return _G[fn](self, attr, ...) end end
    return {
        SecureHandlerClickTemplate = { OnClick = function(self, button, down) _G.SecureHandler_OnClick(self, "_onclick", button, down) end },
        SecureHandlerDoubleClickTemplate = { OnDoubleClick = function(self, button) _G.SecureHandler_OnClick(self, "_ondoubleclick", button) end },
        SecureHandlerDragTemplate = { OnDragStart = function(self, button) _G.SecureHandler_OnDragEvent(self, "_ondragstart", button) end,
            OnReceiveDrag = function(self) _G.SecureHandler_OnDragEvent(self, "_onreceivedrag") end },
        SecureHandlerShowHideTemplate = { OnShow = s("_onshow", "SecureHandler_OnSimpleEvent"), OnHide = s("_onhide", "SecureHandler_OnSimpleEvent") },
        SecureHandlerMouseUpDownTemplate = { OnMouseUp = function(self, button) _G.SecureHandler_OnMouseUpDown(self, "_onmouseup", button) end,
            OnMouseDown = function(self, button) _G.SecureHandler_OnMouseUpDown(self, "_onmousedown", button) end },
        SecureHandlerMouseWheelTemplate = { OnMouseWheel = function(self, delta) _G.SecureHandler_OnMouseWheel(self, "_onmousewheel", delta) end },
        SecureHandlerEnterLeaveTemplate = { OnEnter = s("_onenter", "SecureHandler_OnSimpleEvent"), OnLeave = s("_onleave", "SecureHandler_OnSimpleEvent") },
    }
end
