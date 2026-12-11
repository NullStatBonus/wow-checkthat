-- Real behavior for Blizzard's pure-Lua UI helpers, for the fake client's offline level 8 (#371).
-- return function(env) -> defs: a global path ("CreateFramePool", "LinkUtil.RegisterLinkHandler") mapped to its value.
-- The harness installs a def only where the client has that name and nothing real set it.
-- Other globals (CreateFrame, C_AddOns, GameTooltip, colors) are read at call time: the fake client is built after this file loads.
-- Source: Blizzard_SharedXMLBase, Blizzard_SharedXML, Blizzard_UIPanelTemplates (era and forever). Own compact code, same behavior.
-- A choice the source does not settle says "(unmeasured, chosen)". Each such line names its gap id from tools/ctprobe/gaps.json (for example gap M7).
local unpack = unpack or table.unpack
local floor, ceil, sqrt = math.floor, math.ceil, math.sqrt

-- CreateFromMixins / Mixin of Blizzard_SharedXMLBase/Mixin.lua, kept local so this file needs no global.
local function mix(o, ...)
    for i = 1, select("#", ...) do for k, v in pairs((select(i, ...))) do o[k] = v end end
    return o
end
local function fromMixins(...) return mix({}, ...) end
local function noop() end
-- A call that fails the way the game reports it: through the error handler, without stopping the caller (assertsafe).
local function soft(msg)
    local get = _G.geterrorhandler
    local h = get and get()
    if h then h(msg) end
end
-- Calls obj:method(...) when obj has it (the fake frames may lack a child region or a method).
local function call(obj, method, ...)
    local t = type(obj)
    if (t == "table" or t == "userdata") and type(obj[method]) == "function" then return obj[method](obj, ...) end
end
local function split(sep, text, max)
    local out, from = {}, 1
    while not max or #out < max - 1 do
        local a, b = text:find(sep, from, true)
        if not a then break end
        out[#out + 1] = text:sub(from, a - 1); from = b + 1
    end
    out[#out + 1] = text:sub(from)
    return unpack(out)
end

return function(env)
    local era = env.client == "era"
    local defs = {}

    ---------------------------------------------------------------- TableUtil
    -- Blizzard_SharedXMLBase/TableUtil.lua. Forever aliases most of these to table.keys, table.values and so on; same results here.
    local function tIndexOf(t, v) for i, x in ipairs(t) do if x == v then return i end end end
    local function tContains(t, v) for _, x in pairs(t) do if x == v then return true end end return false end
    local function GetKeysArray(t) local o = {} for k in pairs(t) do o[#o + 1] = k end return o end
    local function GetValuesArray(t) local o = {} for _, v in pairs(t) do o[#o + 1] = v end return o end
    local function SafePack(...) local t = { ... }; t.n = select("#", ...); return t end
    defs.tIndexOf, defs.tContains, defs.GetKeysArray, defs.GetValuesArray, defs.SafePack = tIndexOf, tContains, GetKeysArray, GetValuesArray, SafePack
    defs.SafeUnpack = function(t, startIndex) return unpack(t, startIndex or 1, t.n) end
    defs.GetPairsArray = function(t) local o = {} for k, v in pairs(t) do o[#o + 1] = { key = k, value = v } end return o end
    defs.tInvert = function(t) local o = {} for k, v in pairs(t) do o[v] = k end return o end
    defs.tFilter = function(t, pred, isIndexTable)
        local o = {}
        if isIndexTable then
            for _, v in ipairs(t) do if pred(v) then o[#o + 1] = v end end
        else
            for k, v in pairs(t) do if pred(v) then o[k] = v end end
        end
        return o
    end
    defs.tAppendAll = function(t, added) for _, v in ipairs(added) do table.insert(t, v) end end
    defs.CopyValuesAsKeys = function(t) local o = {} for _, v in ipairs(t) do o[v] = v end return o end
    defs.ContainsIf = function(t, pred) for _, v in pairs(t) do if pred(v) then return true end end return false end
    defs.FindInTableIf = function(t, pred) for k, v in pairs(t) do if pred(v) then return k, v end end end
    -- Moves the last element into the freed slot (tUnorderedRemove = table.removeunordered).
    defs.tUnorderedRemove = function(t, index)
        local n = #t
        if index < 1 or index > n then return nil end
        local v = t[index]
        t[index] = t[n]; t[n] = nil
        return v
    end
    -- Removes the first element equal to item; true when one went (tDeleteItem = table.removevalue; return value unmeasured, chosen (gap M7)).
    defs.tDeleteItem = function(t, item)
        local i = tIndexOf(t, item)
        if i then table.remove(t, i) return true end
        return false
    end
    -- Deep on values to depth, shallow on keys; a key only on the right side makes them differ.
    local function tCompare(a, b, depth)
        depth = depth or 1
        for k, v in pairs(a) do
            if type(v) == "table" then
                local o = b[k]
                if type(o) ~= "table" then return false end
                if depth > 1 and not tCompare(v, o, depth - 1) then return false end
            elseif v ~= b[k] then
                return false
            end
        end
        for k in pairs(b) do if a[k] == nil then return false end end
        return true
    end
    defs.tCompare = tCompare
    defs.TableIsEmpty = function(t) return next(t) == nil end
    defs.CountTable = function(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
    defs.GetOrCreateTableEntry = function(t, key, default)
        local cur = t[key]
        local isNew = cur == nil
        if isNew then
            if default ~= nil then cur = default else cur = {} end
            t[key] = cur
        end
        return cur, isNew
    end
    defs.CreateTableEnumerator = function(t, minIndex, maxIndex)
        minIndex = minIndex and (minIndex - 1) or 0
        maxIndex = maxIndex or math.huge
        return function(tbl, i)
            i = i + 1
            if i <= maxIndex and tbl[i] ~= nil then return i, tbl[i] end
        end, t, minIndex
    end

    ---------------------------------------------------------------- CallbackRegistryMixin
    -- Blizzard_SharedXMLBase/CallbackRegistry.lua. Per event: a list of { owner, func, bound args }; one entry per owner.
    -- The game keeps these in tables keyed by owner and iterates unordered; a list keeps the order stable (unmeasured, chosen, gap W12).
    local ownerCounter = 0
    local CBR = {}
    local function entries(self, event, make)
        local e = self.callbacks[event]
        if not e and make then e = {}; self.callbacks[event] = e end
        return e
    end
    function CBR:OnLoad()
        self.callbacks = {}
        self.executingEvents = {}
    end
    function CBR:SetUndefinedEventsAllowed(allowed) self.isUndefinedEventAllowed = allowed end
    function CBR:GenerateCallbackEvents(eventTable)
        if not self.Event then self.Event = {} end
        if type(eventTable) ~= "table" then error("CallbackRegistryMixin:GenerateCallbackEvents 'eventTable' requires table type.") end
        for _, name in ipairs(eventTable) do
            if self.Event[name] then error(string.format("CallbackRegistryMixin:GenerateCallbackEvents: event '%s' already exists.", name)) end
            self.Event[name] = name
        end
    end
    function CBR:UnregisterCallback(event, owner)
        if type(event) ~= "string" then error("CallbackRegistryMixin:UnregisterCallback 'event' requires string type.") end
        if owner == nil then error("CallbackRegistryMixin:UnregisterCallback 'owner' is required.") end
        local e = self.callbacks and self.callbacks[event]
        if e then
            for i = #e, 1, -1 do if e[i].owner == owner then table.remove(e, i) end end
        end
    end
    -- Returns the owner (a number from a counter when none is given). The callback runs as func(owner, ...bound, ...event args).
    function CBR:RegisterCallback(event, func, owner, ...)
        if type(event) ~= "string" then error("CallbackRegistryMixin::RegisterCallback 'event' requires string type.") end
        if type(func) ~= "function" then error("CallbackRegistryMixin::RegisterCallback 'func' requires function type.") end
        if owner == nil then
            ownerCounter = ownerCounter + 1; owner = ownerCounter
        elseif type(owner) == "number" then
            error("CallbackRegistryMixin:RegisterCallback 'owner' as number is reserved internally.")
        end
        self:UnregisterCallback(event, owner) -- an owner has one callback per event
        local e = entries(self, event, true)
        e[#e + 1] = { owner = owner, func = func, bound = SafePack(...) }
        return owner
    end
    function CBR:RegisterCallbackWithHandle(event, func, owner, ...)
        owner = self:RegisterCallback(event, func, owner, ...)
        local cbr = self
        return { Unregister = function() cbr:UnregisterCallback(event, owner) end }
    end
    -- Callbacks run through securecallfunction: an error goes to the error handler and the rest still run.
    function CBR:TriggerEvent(event, ...)
        if type(event) ~= "string" then error("CallbackRegistryMixin:TriggerEvent 'event' requires string type.") end
        if not self.isUndefinedEventAllowed and not (self.Event and self.Event[event]) then
            error(string.format("CallbackRegistryMixin:TriggerEvent event '%s' doesn't exist.", event))
        end
        local e = self.callbacks and self.callbacks[event]
        if not e then return end
        local snapshot = {}
        for i, entry in ipairs(e) do snapshot[i] = entry end
        local n = select("#", ...)
        local args = { ... }
        for _, entry in ipairs(snapshot) do
            local still = false
            for _, cur in ipairs(e) do if cur == entry then still = true break end end
            if still then -- one removed by an earlier callback does not run
                local all, c = { entry.owner }, 1
                for i = 1, entry.bound.n do c = c + 1; all[c] = entry.bound[i] end
                for i = 1, n do c = c + 1; all[c] = args[i] end
                local ok, err = pcall(entry.func, unpack(all, 1, c))
                if not ok then soft(err) end
            end
        end
    end
    function CBR:UnregisterEvents() self.callbacks = {} end
    function CBR:UnregisterEventsByEventTable(eventTable)
        if type(eventTable) ~= "table" then error("CallbackRegistryMixin:UnregisterEventsByEventTable 'eventTable' requires table type.") end
        for event in pairs(eventTable) do self.callbacks[event] = nil end
    end
    function CBR:HasRegistrantsForEvent(event)
        local e = self.callbacks and self.callbacks[event]
        return e ~= nil and #e > 0
    end
    function CBR.DoesFrameHaveEvent(frame, event) return frame.Event and frame.Event[event] end
    defs.CallbackRegistryMixin = CBR

    ---------------------------------------------------------------- EventRegistry / EventUtil
    -- Blizzard_SharedXMLBase/GlobalCallbackRegistry.lua: one hidden frame registers each frame event once (counted) and
    -- passes it to TriggerEvent. The frame is made on first use, as CreateFrame is not there at load.
    local ER = fromMixins(CBR)
    ER:OnLoad(); ER:SetUndefinedEventsAllowed(true)
    ER.frameEventCounts = {}
    function ER:RegisterFrameEvent(frameEvent)
        if type(self.frameEventFrame) ~= "table" or type(self.frameEventFrame.RegisterEvent) ~= "function" then
            local f = _G.CreateFrame("Frame")
            f:SetScript("OnEvent", function(_, event, ...) ER:TriggerEvent(event, ...) end)
            self.frameEventFrame = f
        end
        local n = self.frameEventCounts[frameEvent] or 0
        if n == 0 then self.frameEventFrame:RegisterEvent(frameEvent) end
        self.frameEventCounts[frameEvent] = n + 1
    end
    function ER:UnregisterFrameEvent(frameEvent)
        local n = self.frameEventCounts[frameEvent] or 0
        if n == 1 and self.frameEventFrame then self.frameEventFrame:UnregisterEvent(frameEvent) end
        self.frameEventCounts[frameEvent] = math.max(n - 1, 0)
    end
    function ER:RegisterFrameEventAndCallback(frameEvent, ...)
        self:RegisterFrameEvent(frameEvent)
        return self:RegisterCallback(frameEvent, ...)
    end
    function ER:RegisterFrameEventAndCallbackWithHandle(frameEvent, ...)
        self:RegisterFrameEvent(frameEvent)
        local h = self:RegisterCallbackWithHandle(frameEvent, ...)
        local reg = self
        return { Unregister = function() reg:UnregisterFrameEvent(frameEvent); h:Unregister() end }
    end
    function ER:UnregisterFrameEventAndCallback(frameEvent, ...)
        self:UnregisterFrameEvent(frameEvent)
        self:UnregisterCallback(frameEvent, ...)
    end
    defs.EventRegistry = ER

    -- Blizzard_SharedXML/EventUtil.lua.
    local EU = {}
    -- The callback gets the event's payload; extra arguments must equal the payload's first values (ADDON_LOADED's addon name).
    function EU.RegisterOnceFrameEventAndCallback(frameEvent, callback, ...)
        local handle
        local required = SafePack(...)
        handle = ER:RegisterFrameEventAndCallbackWithHandle(frameEvent, function(_, ...)
            for i = 1, required.n do if select(i, ...) ~= required[i] then return end end
            handle:Unregister()
            callback(...)
        end)
    end
    -- C_AddOns.IsAddOnLoaded answers (loadedOrLoading, loaded); both clients answer two values (measured: CTProbe v14, Era 1.15.9 and Forever 1.60.1); a client that answers one value is read as loaded.
    function EU.ContinueOnAddOnLoaded(addOnName, callback)
        local ca = _G.C_AddOns
        local f = (ca and ca.IsAddOnLoaded) or _G.IsAddOnLoaded
        local a, b
        if f then a, b = f(addOnName) end
        if b == nil then b = a end
        if b then callback() return end
        EU.RegisterOnceFrameEventAndCallback("ADDON_LOADED", callback, addOnName)
    end
    function EU.ContinueOnPlayerLogin(callback)
        if _G.IsLoggedIn and _G.IsLoggedIn() then callback() return end
        EU.RegisterOnceFrameEventAndCallback("PLAYER_LOGIN", callback)
    end
    -- Calls callback once every listed event has fired (the game also asserts each event name is valid; not here).
    function EU.ContinueAfterAllEvents(callback, ...)
        local seen, owner = {}, {}
        local events = { ... }
        local function done() for _, e in ipairs(events) do if not seen[e] then return false end end return true end
        for _, event in ipairs(events) do
            seen[event] = false
            ER:RegisterFrameEventAndCallback(event, function()
                seen[event] = true
                ER:UnregisterFrameEventAndCallback(event, owner)
                if done() then callback() end
            end, owner)
        end
    end
    defs.EventUtil = EU

    ---------------------------------------------------------------- Pools
    -- Blizzard_SharedXMLBase/Pools.lua. The secure variants add proxies and taint rules; offline they are the plain pool.
    local Pool = {}
    Pool.__index = Pool
    -- Acquire: a free object, or a new one that goes through the resetter once with new = true.
    function Pool:Acquire()
        if self.numActive == self.capacity then return nil, false end
        local obj = table.remove(self.inactive)
        local new = obj == nil
        if new then
            obj = self.createFunc(self)
            assert(type(obj) == "table")
            self.resetFunc(self, obj, new)
        end
        self.active[obj] = true
        self.numActive = self.numActive + 1
        return obj, new
    end
    function Pool:IsActive(obj) return self.active[obj] ~= nil end
    -- Releasing an object that is not active reports through the error handler and returns false.
    function Pool:Release(obj, canFailToFindObject)
        local active = self:IsActive(obj)
        if not canFailToFindObject and not active then
            soft(("Attempted to release inactive object '%s'"):format(tostring(obj)))
        end
        if active then
            self.resetFunc(self, obj)
            table.insert(self.inactive, obj)
            self.active[obj] = nil
            self.numActive = self.numActive - 1
        end
        return active
    end
    function Pool:ReleaseAll() for obj in pairs(self.active) do self:Release(obj) end end
    function Pool:EnumerateActive() return pairs(self.active) end
    function Pool:EnumerateInactive() return ipairs(self.inactive) end
    function Pool:GetNumActive() return self.numActive end
    function Pool:GetNextActive(current) return next(self.active, current) end
    function Pool:GetTemplate() return self.template end
    local function newPool(createFunc, resetFunc, capacity)
        local p = setmetatable({ createFunc = createFunc, resetFunc = resetFunc or noop, active = {}, inactive = {}, numActive = 0,
            capacity = capacity or math.huge }, Pool)
        if p.capacity ~= math.huge then -- Reserve: make the objects now
            for _ = 1, p.capacity do p:Acquire() end
            p:ReleaseAll()
        end
        return p
    end
    defs.Pool_HideAndClearAnchors = function(pool, region) region:Hide(); region:ClearAllPoints() end
    defs.Pool_HideAndSetToDefaults = function(pool, region) region:SetToDefaults(); region:Hide() end
    local hideAndClear = defs.Pool_HideAndClearAnchors
    local function regionPool(template, create, resetFunc, capacity)
        local p = newPool(create, resetFunc or hideAndClear, capacity)
        p.template = template
        return p
    end
    local function framePool(frameType, parent, template, resetFunc, forbidden, postCreate, capacity)
        local function create()
            local make = forbidden and _G.CreateForbiddenFrame or _G.CreateFrame
            local f = make(frameType, nil, parent, template)
            if postCreate then postCreate(f) end
            return f
        end
        return regionPool(template, create, resetFunc, capacity)
    end
    local function texturePool(parent, layer, subLayer, template, resetFunc, capacity)
        return regionPool(template, function() return parent:CreateTexture(nil, layer, template, subLayer) end, resetFunc, capacity)
    end
    local function fontStringPool(parent, layer, subLayer, template, resetFunc, capacity)
        return regionPool(template, function() return parent:CreateFontString(nil, layer, template, subLayer) end, resetFunc, capacity)
    end
    local function maskPool(parent, layer, subLayer, template, resetFunc, capacity)
        return regionPool(template, function() return parent:CreateMaskTexture(nil, layer, template, subLayer) end, resetFunc, capacity)
    end
    -- A frame pool collection keeps one frame pool per template (and specialization): Acquire(template) takes from it.
    local Coll = {}
    Coll.__index = Coll
    local function collKey(template, specialization) return tostring(template) .. "|" .. tostring(specialization) end
    function Coll:GetOrCreatePool(frameType, parent, template, resetFunc, forbidden, specialization, capacity)
        local key = collKey(template, specialization)
        local p = self.pools[key]
        if not p then
            local post
            if type(specialization) == "function" then post = specialization
            elseif type(specialization) == "table" then post = function(f) mix(f, specialization) end end -- (unmeasured, chosen, gap W12: mixin only)
            p = framePool(frameType, parent, template, resetFunc, forbidden, post, capacity)
            self.pools[key] = p; self.order[#self.order + 1] = p
        end
        return p
    end
    function Coll:GetPool(template, specialization) return self.pools[collKey(template, specialization)] end
    function Coll:Acquire(template, specialization)
        local p = assert(self:GetPool(template, specialization), "no pool for this template")
        return p:Acquire()
    end
    function Coll:Release(obj)
        for _, p in ipairs(self.order) do if p:IsActive(obj) then return p:Release(obj) end end
        soft(("Attempted to release object '%s' that doesn't belong to this pool"):format(tostring(obj)))
        return false
    end
    function Coll:ReleaseAll() for _, p in ipairs(self.order) do p:ReleaseAll() end end
    function Coll:GetNumActive() local n = 0 for _, p in ipairs(self.order) do n = n + p:GetNumActive() end return n end
    function Coll:EnumerateActive()
        local list = {}
        for _, p in ipairs(self.order) do for obj in p:EnumerateActive() do list[#list + 1] = obj end end
        local i = 0
        return function() i = i + 1; if list[i] then return list[i], true end end
    end
    local function newColl() return setmetatable({ pools = {}, order = {} }, Coll) end
    defs.CreateObjectPool = newPool
    defs.CreateSecureObjectPool = newPool
    defs.CreateUnsecuredObjectPool = newPool
    defs.CreateFramePool = framePool
    defs.CreateSecureFramePool = framePool
    defs.CreateTexturePool, defs.CreateSecureTexturePool = texturePool, texturePool
    defs.CreateFontStringPool, defs.CreateSecureFontStringPool = fontStringPool, fontStringPool
    defs.CreateMaskTexturePool, defs.CreateSecureMaskTexturePool = maskPool, maskPool
    defs.CreateUnsecuredTexturePool = texturePool
    defs.CreateUnsecuredFontStringPool = fontStringPool
    defs.CreateUnsecuredMaskTexturePool = maskPool
    -- Unsecured frame pool: (frameType, parent, template, resetFunc, capacity), no forbidden flag.
    defs.CreateUnsecuredFramePool = function(frameType, parent, template, resetFunc, capacity)
        return framePool(frameType, parent, template, resetFunc, false, nil, capacity)
    end
    defs.CreateUnsecuredRegionPoolInstance = regionPool
    defs.CreateFramePoolCollection, defs.CreateSecureFramePoolCollection, defs.CreateUnsecuredFramePoolCollection = newColl, newColl, newColl

    ---------------------------------------------------------------- Vector2D
    -- Blizzard_SharedXML/Vector2D.lua. Cross keeps the source's quirk: it stores the scalar in x and clears y.
    local V = {}
    local function V_cross(lx, ly, rx, ry) return lx * ry - ly * rx end
    function V:OnLoad(x, y) self:SetXY(x, y) end
    function V:IsEqualTo(o) return self.x == o.x and self.y == o.y end
    function V:GetXY() return self.x, self.y end
    function V:SetXY(x, y) self.x = x; self.y = y end
    function V:ScaleBy(s) self:SetXY(self.x * s, self.y * s) return self end
    function V:DivideBy(s) self:SetXY(self.x / s, self.y / s) return self end
    function V:Add(o) self:SetXY(self.x + o.x, self.y + o.y) return self end
    function V:Subtract(o) self:SetXY(self.x - o.x, self.y - o.y) return self end
    function V:Cross(o) self:SetXY(V_cross(self.x, self.y, o:GetXY())) return self end
    function V:Dot(o) return self.x * o.x + self.y * o.y end
    function V:IsZero() return self.x == 0 and self.y == 0 end
    function V:GetLengthSquared() return self.x * self.x + self.y * self.y end
    function V:GetLength() return sqrt(self:GetLengthSquared()) end
    function V:Normalize() local l = self:GetLength() self:SetXY(self.x / l, self.y / l) return self end
    function V:Clone() return defs.CreateVector2D(self:GetXY()) end
    defs.Vector2DMixin = V
    defs.CreateVector2D = function(x, y) local v = fromMixins(V); v:OnLoad(x, y); return v end
    defs.Vector2D_Add = function(lx, ly, rx, ry) return lx + rx, ly + ry end
    defs.Vector2D_Subtract = function(lx, ly, rx, ry) return lx - rx, ly - ry end
    defs.Vector2D_ScaleBy = function(s, x, y) return x * s, y * s end
    defs.Vector2D_DivideBy = function(d, x, y) return x / d, y / d end
    defs.Vector2D_Dot = function(lx, ly, rx, ry) return lx * rx + ly * ry end
    defs.Vector2D_Cross = V_cross
    defs.Vector2D_GetLength = function(x, y) return sqrt(x * x + y * y) end

    ---------------------------------------------------------------- LinkUtil
    -- Blizzard_SharedXML/LinkUtil.lua.
    local handlers = {}
    defs["LinkUtil.RegisterLinkHandler"] = function(linkType, handler)
        if type(linkType) ~= "string" then soft(("attempted to register an invalid link type '%s'"):format(tostring(linkType))) return end
        if handlers[linkType] ~= nil then soft(("attempted to register a duplicate link handler for '%s'"):format(linkType)) return end
        handlers[linkType] = handler
    end
    defs["LinkUtil.IsLinkHandlerRegistered"] = function(linkType) return handlers[linkType] ~= nil end
    defs.LinkProcessorResponse = { Unhandled = 1, Handled = 2 }
    defs["LinkUtil.SplitLinkData"] = function(data)
        local linkType, options = split(":", data, 2)
        return linkType, options or ""
    end
    defs["LinkUtil.ProcessLink"] = function(link, text, contextData)
        local linkType, options = defs["LinkUtil.SplitLinkData"](link)
        local fn = handlers[linkType]
        if not fn then return defs.LinkProcessorResponse.Unhandled end
        local response = fn(link, text, { type = linkType, options = options }, contextData)
        if response == nil then response = defs.LinkProcessorResponse.Handled end
        return response
    end
    defs["LinkUtil.FormatLink"] = function(linkType, text, ...)
        local link = table.concat({ ("|H%s"):format(linkType), ... }, ":")
        if text then return link .. ("|h%s|h"):format(text) end
        return link .. "|h"
    end
    defs["LinkUtil.SplitLink"] = function(link) return link:match("^|H(.+)|h(.*)|h$") end
    defs["LinkUtil.SplitLinkOptions"] = function(options) return split(":", options) end
    -- First link in the text: linkType, linkOptions, displayText.
    defs["LinkUtil.ExtractLink"] = function(text) return text:match("|H([^:]*):([^|]*)|h(.*)|h") end
    defs["LinkUtil.IsLinkType"] = function(link, matchType) return (defs["LinkUtil.ExtractLink"](link)) == matchType end

    ---------------------------------------------------------------- DataProvider and scroll view
    -- Blizzard_SharedXML/DataProvider.lua: a list that triggers OnInsert, OnRemove, OnSizeChanged, OnSort and OnMove.
    local DP = fromMixins(CBR)
    DP:GenerateCallbackEvents({ "OnSizeChanged", "OnInsert", "OnRemove", "OnSort", "OnMove" })
    local EV = DP.Event
    function DP:Init(tbl)
        CBR.OnLoad(self)
        self.collection = {}
        if tbl then self:InsertTable(tbl) end
    end
    function DP:IsVirtual() return false end
    function DP:Enumerate(a, b) return defs.CreateTableEnumerator(self.collection, a, b) end
    function DP:ReverseEnumerate()
        local c = self.collection
        return function(_, i) i = i - 1; if c[i] ~= nil then return i, c[i] end end, c, #c + 1
    end
    function DP:GetCollection() return self.collection end
    function DP:GetSize() return #self.collection end
    function DP:IsEmpty() return #self.collection == 0 end
    function DP:HasSortComparator() return self.sortComparator ~= nil end
    local function insertInternal(self, data, index)
        if index == nil then
            table.insert(self.collection, data); index = #self.collection
        else
            table.insert(self.collection, index, data)
        end
        self:TriggerEvent(EV.OnInsert, index, data, self:HasSortComparator())
    end
    function DP:Sort(comparator)
        local c = self.sortComparator or comparator
        if c then table.sort(self.collection, c); self:TriggerEvent(EV.OnSort) end
    end
    function DP:InsertAtIndex(data, index)
        insertInternal(self, data, index)
        self:TriggerEvent(EV.OnSizeChanged, self:HasSortComparator())
        self:Sort()
    end
    function DP:Insert(...)
        local n = select("#", ...)
        for i = 1, n do insertInternal(self, (select(i, ...))) end
        if n > 0 then self:TriggerEvent(EV.OnSizeChanged, self:HasSortComparator()) end
        self:Sort()
    end
    function DP:InsertTableRange(tbl, from, to)
        if to - from < 0 then return end
        for i = from, to do insertInternal(self, tbl[i]) end
        self:TriggerEvent(EV.OnSizeChanged, self:HasSortComparator())
        self:Sort()
    end
    function DP:InsertTable(tbl) self:InsertTableRange(tbl, 1, #tbl) end
    function DP:RemoveIndexRange(from, to)
        local before = #self.collection
        from = math.max(1, from); to = math.min(before, to)
        while to >= from do
            local data = self.collection[to]
            table.remove(self.collection, to)
            self:TriggerEvent(EV.OnRemove, data, to)
            to = to - 1
        end
        if #self.collection ~= before then self:TriggerEvent(EV.OnSizeChanged, false) end
    end
    function DP:RemoveIndex(i) self:RemoveIndexRange(i, i) end
    -- Removes each value (last argument first); returns the index of the last one removed.
    function DP:Remove(...)
        local removed, before = nil, #self.collection
        for i = select("#", ...), 1, -1 do
            local data = select(i, ...)
            local index = tIndexOf(self.collection, data)
            if index then
                table.remove(self.collection, index)
                self:TriggerEvent(EV.OnRemove, data, index)
                removed = index
            end
        end
        if #self.collection ~= before then self:TriggerEvent(EV.OnSizeChanged, false) end
        return removed
    end
    function DP:SetSortComparator(comparator, skipSort)
        self.sortComparator = comparator
        if not skipSort then self:Sort() end
    end
    function DP:ClearSortComparator() self.sortComparator = nil end
    function DP:Find(index) return self.collection[index] end
    function DP:FindLast() return self.collection[#self.collection] end
    function DP:FindIndex(data)
        for i, v in ipairs(self.collection) do if v == data then return i, v end end
    end
    function DP:FindByPredicate(pred)
        for i, v in ipairs(self.collection) do if pred(v) then return i, v end end
    end
    function DP:FindElementDataByPredicate(pred) local _, v = self:FindByPredicate(pred) return v end
    function DP:FindIndexByPredicate(pred) local i = self:FindByPredicate(pred) return i end
    function DP:ContainsByPredicate(pred) return self:FindByPredicate(pred) ~= nil end
    function DP:ForEach(fn) for _, v in ipairs(self.collection) do fn(v) end end
    function DP:ReverseForEach(fn) for _, v in self:ReverseEnumerate() do fn(v) end end
    function DP:Flush()
        local old = self.collection
        self.collection = {}
        for i, v in ipairs(old) do self:TriggerEvent(EV.OnRemove, v, i) end
        self:TriggerEvent(EV.OnSizeChanged, false)
    end
    defs.DataProviderMixin = DP
    defs.CreateDataProvider = function(tbl) local p = fromMixins(DP); p:Init(tbl); return p end

    -- Blizzard_SharedXML/Shared/Scroll/ScrollBoxLinearView.lua: the view keeps what an addon sets and lays out row frames (#377).
    local View = {}
    function View:SetPadding(top, bottom, left, right, spacing)
        self.padding = { top = top, bottom = bottom, left = left, right = right, spacing = spacing }
    end
    function View:GetPadding() return self.padding end
    function View:SetElementExtent(extent) self.elementExtent = extent end
    function View:GetElementExtent() return self.elementExtent end
    function View:SetElementExtentCalculator(fn) self.elementExtentCalculator = fn end
    function View:SetElementInitializer(template, initializer) self.template, self.initializer = template, initializer end
    function View:SetElementFactory(fn) self.elementFactory = fn end
    function View:SetElementResetter(fn) self.elementResetter = fn end
    function View:SetFrameFactoryResetter(fn) self.frameFactoryResetter = fn end
    function View:SetDataProvider(dp) self.dataProvider = dp end
    function View:GetDataProvider() return self.dataProvider end
    function View:GetFrames() return self.frames or {} end
    function View:ForEachFrame(fn)
        if type(fn) ~= "function" then return end
        local list, map = self.frames or {}, self.dataByFrame or {}
        for _, f in ipairs(list) do fn(f, map[f]) end
    end
    function View:ReverseForEachFrame(fn)
        if type(fn) ~= "function" then return end
        local list, map = self.frames or {}, self.dataByFrame or {}
        for i = #list, 1, -1 do fn(list[i], map[list[i]]) end
    end
    function View:FlushFrames()
        local reset = self.elementResetter or self.frameFactoryResetter
        local list, map = self.frames or {}, self.dataByFrame or {}
        for _, f in ipairs(list) do
            if type(reset) == "function" then pcall(reset, f, map[f]) end
            if type(f.Hide) == "function" then pcall(f.Hide, f) end
        end
        self.frames, self.frameByData, self.dataByFrame, self.indexByFrame = {}, {}, {}, {}
    end
    function View:LayoutFrames(scrollBox)
        self:FlushFrames()
        local dp = self.dataProvider
        if type(dp) ~= "table" then return end
        local size = type(dp.GetSize) == "function" and tonumber(dp:GetSize()) or 0
        if size <= 0 then return end
        local create = rawget(_G, "CreateFrame")
        if type(create) ~= "function" then return end
        local parent = (type(scrollBox) == "table" and scrollBox.ScrollTarget) or scrollBox
        local horiz = type(scrollBox) == "table" and type(scrollBox.IsHorizontal) == "function" and scrollBox:IsHorizontal()
        local limit = math.min(size, 200)
        for i = 1, limit do
            local elem = type(dp.Find) == "function" and dp:Find(i) or nil
            local frame
            if type(self.elementFactory) == "function" then
                local ok = pcall(self.elementFactory, function(template, init)
                    local cok, cf = pcall(create, "Frame", nil, parent, template)
                    if cok and cf then
                        frame = cf
                        if type(init) == "function" then pcall(init, cf, elem) end
                    end
                    return frame
                end, elem)
                if not ok then frame = nil end
            else
                local cok, cf = pcall(create, "Frame", nil, parent, self.template)
                if cok and cf then
                    frame = cf
                    if type(self.initializer) == "function" then pcall(self.initializer, cf, elem) end
                end
            end
            if frame then
                local ext = self.elementExtent
                if type(self.elementExtentCalculator) == "function" then
                    local eok, val = pcall(self.elementExtentCalculator, i, elem)
                    if eok and tonumber(val) then ext = tonumber(val) end
                end
                if tonumber(ext) then
                    if horiz and type(frame.SetWidth) == "function" then pcall(frame.SetWidth, frame, tonumber(ext))
                    elseif not horiz and type(frame.SetHeight) == "function" then pcall(frame.SetHeight, frame, tonumber(ext)) end
                end
                if type(frame.Show) == "function" then pcall(frame.Show, frame) end
                if rawget(frame, "GetElementData") == nil then rawset(frame, "GetElementData", function() return elem end) end
                if rawget(frame, "GetOrderIndex") == nil then rawset(frame, "GetOrderIndex", function() return i end) end
                self.frames[#self.frames + 1] = frame
                if elem ~= nil then self.frameByData[elem] = frame end
                self.dataByFrame[frame] = elem
                self.indexByFrame[frame] = i
            end
        end
    end
    defs.CreateScrollBoxListLinearView = function(top, bottom, left, right, spacing)
        local v = fromMixins(CBR, View)
        v:OnLoad(); v:SetUndefinedEventsAllowed(true)
        v.templateInfos = {}
        v.frames, v.frameByData, v.dataByFrame, v.indexByFrame = {}, {}, {}, {}
        v:SetPadding(top, bottom, left, right, spacing)
        return v
    end
    defs["ScrollUtil.InitScrollBoxListWithScrollBar"] = function(scrollBox, scrollBar, view)
        scrollBox.view, scrollBox.scrollBar = view, scrollBar
    end

    ---------------------------------------------------------------- Font objects
    -- The Font widget (wiki "UIOBJECT Font"): CreateFont(name) answers a table with the getters and setters; nothing is loaded or drawn.
    local Font = {}
    Font.__index = Font
    local function fontString(self) return self.fontPath, self.fontSize, self.fontFlags end
    function Font:SetFont(path, size, flags) self.fontPath, self.fontSize, self.fontFlags = path, size, flags or "" return true end
    function Font:GetFont() return fontString(self) end
    function Font:SetTextColor(r, g, b, a) self.textColor = { r, g, b, a or 1 } end
    function Font:GetTextColor() return unpack(self.textColor, 1, 4) end
    function Font:SetShadowColor(r, g, b, a) self.shadowColor = { r, g, b, a or 1 } end
    function Font:GetShadowColor() return unpack(self.shadowColor, 1, 4) end
    function Font:SetShadowOffset(x, y) self.shadowOffset = { x, y } end
    function Font:GetShadowOffset() return self.shadowOffset[1], self.shadowOffset[2] end
    function Font:SetJustifyH(v) self.justifyH = v end
    function Font:GetJustifyH() return self.justifyH end
    function Font:SetJustifyV(v) self.justifyV = v end
    function Font:GetJustifyV() return self.justifyV end
    function Font:SetSpacing(v) self.spacing = v end
    function Font:GetSpacing() return self.spacing end
    -- Font:SetIndentedWordWrap (wiki: UIOBJECT Font; FontableFrameMixin:SetIndentedWordWrap calls it on its font object)
    function Font:SetIndentedWordWrap(v) self.indentedWordWrap = v and true or false end
    function Font:GetIndentedWordWrap() return self.indentedWordWrap or false end
    function Font:GetName() return self.fontName end
    function Font:GetObjectType() return "Font" end
    function Font:IsObjectType(t) return t == "Font" or t == "FontInstance" or t == "Object" end
    -- Copies every property the other font answers for (an object or the name of a global font).
    function Font:CopyFontObject(other)
        if type(other) == "string" then other = _G[other] end
        if type(other) ~= "table" then return end
        local path, size, flags = call(other, "GetFont")
        if path then self:SetFont(path, size, flags) end
        local function take(getter, setter)
            local r = { call(other, getter) }
            if r[1] ~= nil then self[setter](self, unpack(r)) end
        end
        take("GetTextColor", "SetTextColor"); take("GetShadowColor", "SetShadowColor"); take("GetShadowOffset", "SetShadowOffset")
        take("GetJustifyH", "SetJustifyH"); take("GetJustifyV", "SetJustifyV"); take("GetSpacing", "SetSpacing")
    end
    function Font:SetAlpha(a) self.alpha = tonumber(a) or 1 end
    function Font:GetAlpha() return self.alpha or 1 end
    Font.SetFontObject = Font.CopyFontObject
    -- A new font is Friz Quadrata 12, white, no shadow, centered (unmeasured, chosen, gap W7; the game's defaults come from the font file).
    defs.CreateFont = function(name)
        local f = setmetatable({ fontName = name, fontPath = "Fonts\\FRIZQT__.TTF", fontSize = 12, fontFlags = "",
            textColor = { 1, 1, 1, 1 }, shadowColor = { 0, 0, 0, 0 }, shadowOffset = { 0, 0 }, justifyH = "CENTER", justifyV = "MIDDLE",
            spacing = 0 }, Font)
        if name then _G[name] = f end
        return f
    end

    ---------------------------------------------------------------- PanelTemplates
    -- era: Blizzard_SharedXML/Classic/SharedUIPanelTemplates.lua; forever: Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua.
    -- Child regions are found as tab.Key or the global TabNameKey; a missing region or method is skipped (the fake frames may lack them).
    local function part(tab, key)
        local r = tab[key]
        if r ~= nil then return r end
        local n = call(tab, "GetName")
        if type(n) == "string" then return _G[n .. key] end
    end
    local function width(o) local w = call(o, "GetWidth") return type(w) == "number" and w or 0 end
    local function getTab(frame, i)
        local tabs = frame.Tabs
        if tabs and tabs[i] then return tabs[i] end
        local n = call(frame, "GetName")
        if type(n) == "string" then return _G[n .. "Tab" .. i] end
    end
    local ACTIVE = era and "Disabled" or "Active" -- the highlighted look: LeftActive (forever), LeftDisabled (era)
    local function showParts(tab, sides, show)
        for _, s in ipairs(sides) do call(part(tab, s), show and "Show" or "Hide") end
    end
    local BASE = { "Left", "Middle", "Right" }
    local LOOK = { ACTIVE == "Active" and "LeftActive" or "LeftDisabled", ACTIVE == "Active" and "MiddleActive" or "MiddleDisabled",
        ACTIVE == "Active" and "RightActive" or "RightDisabled" }
    local function placeText(tab, x, y, top)
        if tab.isTopTab and not era then y = -y - top end
        local text = part(tab, "Text")
        call(text, "SetPoint", "CENTER", tab, "CENTER", x or 0, y)
    end
    local function hideTooltip(tab)
        local tip = _G.GameTooltip
        if call(tip, "IsOwned", tab) then call(tip, "Hide") end
    end
    defs.PanelTemplates_DeselectTab = function(tab)
        showParts(tab, BASE, true)
        call(tab, "Enable")
        placeText(tab, tab.deselectedTextX, tab.deselectedTextY or 2, 6)
        showParts(tab, LOOK, false)
    end
    defs.PanelTemplates_SelectTab = function(tab)
        showParts(tab, BASE, false)
        call(tab, "Disable")
        call(tab, "SetDisabledFontObject", _G.GameFontHighlightSmall)
        placeText(tab, tab.selectedTextX, tab.selectedTextY or -3, 7)
        showParts(tab, LOOK, true)
        hideTooltip(tab)
    end
    -- (the end of the source's disabled state is cut from this reading: the highlighted look is hidden, unmeasured, chosen (gap W20))
    defs.PanelTemplates_SetDisabledTabState = function(tab)
        showParts(tab, BASE, true)
        call(tab, "Disable")
        call(tab, "SetDisabledFontObject", _G.GameFontDisableSmall)
        placeText(tab, tab.deselectedTextX, tab.deselectedTextY or 2, 6)
        showParts(tab, LOOK, false)
    end
    defs.PanelTemplates_UpdateTabs = function(frame)
        if not frame.selectedTab then return end
        for i = 1, frame.numTabs or 0 do
            local tab = getTab(frame, i)
            if tab then
                if tab.isDisabled then defs.PanelTemplates_SetDisabledTabState(tab)
                elseif i == frame.selectedTab then defs.PanelTemplates_SelectTab(tab)
                else defs.PanelTemplates_DeselectTab(tab) end
            end
        end
    end
    defs.PanelTemplates_SetTab = function(frame, id)
        frame.selectedTab = id
        defs.PanelTemplates_UpdateTabs(frame)
    end
    defs.PanelTemplates_GetSelectedTab = function(frame) return frame.selectedTab end
    defs.PanelTemplates_Tab_OnClick = function(self, frame) defs.PanelTemplates_SetTab(frame, self:GetID()) end
    -- era keeps only the count; forever also chains the tabs 3 points apart.
    defs.PanelTemplates_SetNumTabs = function(frame, numTabs)
        frame.numTabs = numTabs
        if not era then
            for i = 2, numTabs do
                local last, this = getTab(frame, i - 1), getTab(frame, i)
                if last and this then call(this, "SetPoint", "TOPLEFT", last, "TOPRIGHT", 3, 0) end
            end
        end
    end
    defs.PanelTemplates_DisableTab = function(frame, index)
        local tab = getTab(frame, index)
        if tab then tab.isDisabled = 1 end
        defs.PanelTemplates_UpdateTabs(frame)
    end
    defs.PanelTemplates_EnableTab = function(frame, index)
        local tab = getTab(frame, index)
        if tab then
            tab.isDisabled = nil
            call(tab, "SetDisabledFontObject", _G.GameFontHighlightSmall)
        end
        defs.PanelTemplates_UpdateTabs(frame)
    end
    defs.PanelTemplates_SetTabEnabled = function(frame, index, enabled)
        if enabled then defs.PanelTemplates_EnableTab(frame, index) else defs.PanelTemplates_DisableTab(frame, index) end
    end
    defs.PanelTemplates_HideTab = function(frame, index) call(getTab(frame, index), "Hide") end
    defs.PanelTemplates_ShowTab = function(frame, index) call(getTab(frame, index), "Show") end
    -- The width the tab takes: forever from the text plus 20 and padding, bounded by min and max; era from the text plus padding (24 by default).
    defs.PanelTemplates_TabResize = function(tab, padding, absoluteSize, minWidth, maxWidth, absoluteTextSize)
        local text = part(tab, "Text")
        if era then
            local left = part(tab, "Left") or tab.leftTexture
            local sides = 2 * width(left)
            local textWidth
            if absoluteTextSize then textWidth = absoluteTextSize else call(text, "SetWidth", 0); textWidth = width(text) end
            local w, tabWidth
            if absoluteSize then
                if absoluteSize < sides then w, tabWidth = 1, sides else w, tabWidth = absoluteSize - sides, absoluteSize end
                call(text, "SetWidth", w)
            else
                w = textWidth + (padding or 24)
                if maxWidth and w > maxWidth then w = maxWidth + (padding or 24); call(text, "SetWidth", w) else call(text, "SetWidth", 0) end
                if minWidth and w < minWidth then w = minWidth end
                tabWidth = w + sides
            end
            call(part(tab, "Middle") or tab.middleTexture, "SetWidth", w)
            call(part(tab, "MiddleDisabled"), "SetWidth", w)
            call(tab, "SetWidth", tabWidth)
            call(tab.HighlightTexture or part(tab, "HighlightTexture"), "SetWidth", tabWidth)
            return
        end
        call(text, "SetWidth", absoluteTextSize or 0)
        local sw = call(text, "GetStringWidth")
        local textWidth = type(sw) == "number" and sw or 0
        local w = textWidth + 20 + (padding or 0)
        local sides = width(part(tab, "Left")) + width(part(tab, "Right"))
        minWidth = minWidth or sides
        if absoluteSize then
            if absoluteSize < sides then w = sides else w = absoluteSize end
            textWidth = w - 20 - (padding or 0)
        elseif maxWidth and w > maxWidth then
            w = maxWidth; textWidth = w - 20 - (padding or 0)
        elseif minWidth and w < minWidth then
            w = minWidth; textWidth = w - 20 - (padding or 0)
        end
        call(text, "SetWidth", textWidth)
        call(tab, "SetWidth", w)
    end

    ---------------------------------------------------------------- Tooltip helpers
    -- Blizzard_SharedXML/SharedTooltipTemplates.lua. Colors are the game's font colors, read when called (fallbacks: the game's values).
    local function color(name, r, g, b)
        return _G[name] or { GetRGB = function() return r, g, b end }
    end
    local function AddColoredLine(tooltip, text, c, wrap, leftOffset)
        local r, g, b = c:GetRGB()
        if wrap == nil then wrap = true end
        tooltip:AddLine(text, r, g, b, wrap, leftOffset)
    end
    defs.GameTooltip_AddColoredLine = AddColoredLine
    defs.GameTooltip_AddBlankLinesToTooltip = function(tooltip, n)
        if n ~= nil then for _ = 1, n do tooltip:AddLine(" ") end end
    end
    defs.GameTooltip_AddBlankLineToTooltip = function(tooltip) defs.GameTooltip_AddBlankLinesToTooltip(tooltip, 1) end
    defs.GameTooltip_SetTitle = function(tooltip, text, overrideColor, wrap)
        tooltip:ClearLines()
        AddColoredLine(tooltip, text, overrideColor or color("HIGHLIGHT_FONT_COLOR", 1, 1, 1), wrap)
    end
    defs.GameTooltip_AddNormalLine = function(t, text, wrap, off) AddColoredLine(t, text, color("NORMAL_FONT_COLOR", 1, 0.82, 0), wrap, off) end
    defs.GameTooltip_AddHighlightLine = function(t, text, wrap, off) AddColoredLine(t, text, color("HIGHLIGHT_FONT_COLOR", 1, 1, 1), wrap, off) end
    defs.GameTooltip_AddErrorLine = function(t, text, wrap, off) AddColoredLine(t, text, color("RED_FONT_COLOR", 1, 0.1, 0.1), wrap, off) end
    defs.GameTooltip_AddInstructionLine = function(t, text, wrap, off) AddColoredLine(t, text, color("GREEN_FONT_COLOR", 0.1, 1, 0.1), wrap, off) end
    defs.GameTooltip_AddDisabledLine = function(t, text, wrap, off) AddColoredLine(t, text, color("DISABLED_FONT_COLOR", 0.5, 0.5, 0.5), wrap, off) end
    defs.GameTooltip_AddBodyLine = defs.GameTooltip_AddNormalLine
    -- The OnLeave handler (the source is in FrameXML, not in the checkout): hides the shared tooltip.
    defs.GameTooltip_Hide = function() call(_G.GameTooltip, "Hide") end

    ---------------------------------------------------------------- UI panels
    -- ShowUIPanel / HideUIPanel (UIParent.lua). Measured (gap W24, Era 1.15.9.71313 and Forever 1.60.1.71309): a hidden panel in
    -- UIPanelWindows with area "left" is laid out at one anchor, TOPLEFT of UIParent at 16, -116, and gets the attribute
    -- "UIPanelLayout-defined" true; HideUIPanel hides it and keeps the anchor. Other areas only show (chosen, gap W24).
    defs.ShowUIPanel = function(frame)
        if not frame then return end
        local windows, name = _G.UIPanelWindows, call(frame, "GetName")
        local entry = type(windows) == "table" and name and windows[name]
        if type(entry) == "table" and entry.area == "left" and not call(frame, "IsShown") then
            call(frame, "SetAttribute", "UIPanelLayout-defined", true)
            call(frame, "ClearAllPoints")
            call(frame, "SetPoint", "TOPLEFT", _G.UIParent, "TOPLEFT", 16, -116)
        end
        frame:Show()
    end
    defs.HideUIPanel = function(frame) if frame then frame:Hide() end end

    ---------------------------------------------------------------- Numbers, time, names
    local function sep() return _G.LARGE_NUMBER_SEPERATOR or "," end
    -- BreakUpLargeNumbers, measured by CTProbe (Era 1.15.9.71313, Forever 1.60.1.71309, gap M8). Forever: every triple of the whole part gets the
    -- separator ("1,234,567,890"), the sign stays, a number over 999 loses its decimals; Era: no separator at all and no sign (1234567 reads
    -- "1234567", -5 reads "5", 1234.5 reads "1234.5"). Under 1000 both keep two decimals, cut not rounded, with trailing zeros dropped
    -- (that part is the wiki's; unmeasured, chosen, gap M8).
    defs.BreakUpLargeNumbers = function(n)
        n = tonumber(n) or 0
        if era then n = math.abs(n) end
        if math.abs(n) < 1000 then
            local cut = (n < 0 and ceil(n * 100) or floor(n * 100)) / 100
            local s = string.format("%.2f", cut):gsub("0+$", ""):gsub("%.$", "")
            return (s:gsub("%.", _G.DECIMAL_SEPERATOR or "."))
        end
        if era then return (string.format("%.14g", n)) end
        local s = string.format("%d", floor(math.abs(n)))
        local out = ""
        while #s > 3 do out = sep() .. s:sub(-3) .. out; s = s:sub(1, -4) end
        return (n < 0 and "-" or "") .. s .. out
    end
    -- Blizzard_SharedXML/FormattingUtil.lua: every group of three gets the separator.
    defs.FormatLargeNumber = function(amount)
        amount = tostring(amount)
        local len = amount:len()
        local out = ""
        for i = 4, len, 3 do out = sep() .. amount:sub(-(i - 1), -(i - 3)) .. out end
        return amount:sub(1, (len % 3 == 0) and 3 or (len % 3)) .. out
    end

    -- Blizzard_SharedXML/TimeUtil.lua SecondsToTime (era and forever read the same). The game's format strings are used when the
    -- client has them; else the enUS text. The |4singular:plural; escape is resolved here, as the game does when it draws text.
    local function unit(name, fallback, n)
        local s = (_G[name] or fallback):format(n)
        return (s:gsub("|4([^:;]*):([^;]*);", function(one, many) return n == 1 and one or many end))
    end
    defs.SecondsToTime = function(seconds, noSeconds, notAbbreviated, maxCount, roundUp)
        local DAY, HOUR, MIN = _G.SECONDS_PER_DAY or 86400, _G.SECONDS_PER_HOUR or 3600, _G.SECONDS_PER_MIN or 60
        local delim = _G.TIME_UNIT_DELIMITER or " "
        local time, count = "", 0
        seconds = roundUp and ceil(seconds) or floor(seconds)
        maxCount = maxCount or 2
        local threshold = maxCount > 1 and 1.0 or 1.5 -- one term only: 1.5 min/hr/day before the next unit
        local function step(size, abbr, abbrFallback, full, fullFallback)
            local n = (count == maxCount and roundUp) and ceil(seconds / size) or floor(seconds / size)
            if time ~= "" then time = time .. delim end
            time = time .. (notAbbreviated and unit(full, fullFallback, n) or unit(abbr, abbrFallback, n))
            seconds = seconds % size
        end
        if seconds >= DAY * threshold then
            count = count + 1; step(DAY, "DAYS_ABBR", "%d |4Day:Days;", "D_DAYS", "%d |4Day:Days;")
        end
        if count < maxCount and seconds >= HOUR * threshold then
            count = count + 1; step(HOUR, "HOURS_ABBR", "%d |4Hr:Hr;", "D_HOURS", "%d |4Hour:Hours;")
        end
        if count < maxCount and seconds >= MIN * threshold then
            count = count + 1; step(MIN, "MINUTES_ABBR", "%d |4Min:Min;", "D_MINUTES", "%d |4Minute:Minutes;")
        end
        if count < maxCount and seconds > 0 and not noSeconds then
            if time ~= "" then time = time .. delim end
            time = time .. (notAbbreviated and unit("D_SECONDS", "%d |4Second:Seconds;", seconds) or unit("SECONDS_ABBR", "%d |4Sec:Sec;", seconds))
        end
        return time
    end

    -- Wiki "API Ambiguate" table. A name with no realm is on the player's realm. The guild is not known offline, so the
    -- "other guild" column applies (unmeasured, chosen, gap C7). Measured by CTProbe (Era 1.15.9.71313, Forever 1.60.1.71309, gap M8): "all" and
    -- "mail" give the name as it was written, the player's own realm kept when it is there and none added when it is not ("short" drops
    -- every realm; "none" and an unknown context keep another realm). craftingorder is unmeasured and reads as mail (gap M8).
    defs.Ambiguate = function(fullName, context)
        local name, realm = fullName:match("^(.-)%-(.+)$")
        if not name then name = fullName end
        local mine
        if _G.GetNormalizedRealmName then mine = _G.GetNormalizedRealmName() end
        if mine == nil and _G.GetRealmName then mine = (_G.GetRealmName() or ""):gsub("[%s%-]", "") end
        local same = realm == nil or realm == mine
        if context == "short" then return name end
        if context == "all" or context == "mail" or context == "craftingorder" then return fullName end
        if same then return name end
        return name .. "-" .. realm
    end

    ---------------------------------------------------------------- Texture markup
    -- Blizzard_SharedXMLBase/TextureUtil.lua (era and forever read the same): the |T and |A escapes a font string draws.
    defs.CreateSimpleTextureMarkup = function(file, width, height, xOffset, yOffset)
        return ("|T%s:%d:%d:%d:%d|t"):format(file, height or width, width, xOffset or 0, yOffset or 0)
    end
    defs.CreateTextureMarkup = function(file, fileWidth, fileHeight, width, height, left, right, top, bottom, xOffset, yOffset)
        local fw, fh = tonumber(fileWidth) or 0, tonumber(fileHeight) or 0
        return ("|T%s:%d:%d:%d:%d:%d:%d:%d:%d:%d:%d|t"):format(tostring(file or ""), tonumber(height) or 0, tonumber(width) or 0,
            tonumber(xOffset) or 0, tonumber(yOffset) or 0, fw, fh,
            (tonumber(left) or 0) * fw, (tonumber(right) or 0) * fw, (tonumber(top) or 0) * fh, (tonumber(bottom) or 0) * fh)
    end
    -- Any vertex color adds all three (a missing red or green is 0; a missing blue stays nil and fails the format, as in the game).
    defs.CreateAtlasMarkup = function(atlasName, width, height, offsetX, offsetY, rVertexColor, gVertexColor, bVertexColor)
        if rVertexColor or gVertexColor or bVertexColor then
            return ("|A:%s:%d:%d:%d:%d:%d:%d:%d|a"):format(atlasName, height or 0, width or 0, offsetX or 0, offsetY or 0,
                rVertexColor or 0, gVertexColor or 0, bVertexColor)
        end
        return ("|A:%s:%d:%d:%d:%d|a"):format(atlasName, height or 0, width or 0, offsetX or 0, offsetY or 0)
    end

    ---------------------------------------------------------------- PixelUtil
    -- Blizzard_SharedXML/PixelUtil.lua (era and forever read the same). Sizes snap to whole screen pixels.
    local PU = {}
    -- 768 UI units tall over the physical height; a client with no GetPhysicalScreenSize is 1024x768 (unmeasured, chosen, gap W8).
    function PU.GetPixelToUIUnitFactor()
        local height = 768
        if _G.GetPhysicalScreenSize then
            local _, h = _G.GetPhysicalScreenSize()
            height = h
        end
        return 768.0 / height
    end
    function PU.GetNearestPixelSize(uiUnitSize, layoutScale, minPixels)
        if uiUnitSize == 0 and (not minPixels or minPixels == 0) then return 0 end
        local factor = PU.GetPixelToUIUnitFactor()
        local numPixels = floor((uiUnitSize * layoutScale) / factor + 0.5) -- Round
        if minPixels then
            if uiUnitSize < 0.0 then
                if numPixels > -minPixels then numPixels = -minPixels end
            elseif numPixels < minPixels then
                numPixels = minPixels
            end
        end
        return numPixels * factor / layoutScale
    end
    function PU.ConvertPixelsToUI(desiredPixels, layoutScale) return PU.GetNearestPixelSize(desiredPixels, layoutScale) end
    -- A region with no GetEffectiveScale is scale 1 (unmeasured, chosen, gap W8).
    local function scaleOf(region) return call(region, "GetEffectiveScale") or 1 end
    function PU.SetWidth(region, width, minPixels) region:SetWidth(PU.GetNearestPixelSize(width, scaleOf(region), minPixels)) end
    function PU.SetHeight(region, height, minPixels) region:SetHeight(PU.GetNearestPixelSize(height, scaleOf(region), minPixels)) end
    function PU.SetSize(region, width, height, minWidthPixels, minHeightPixels)
        PU.SetWidth(region, width, minWidthPixels)
        PU.SetHeight(region, height, minHeightPixels)
    end
    function PU.SetPoint(region, point, relativeTo, relativePoint, offsetX, offsetY, minOffsetXPixels, minOffsetYPixels)
        region:SetPoint(point, relativeTo, relativePoint, PU.GetNearestPixelSize(offsetX, scaleOf(region), minOffsetXPixels),
            PU.GetNearestPixelSize(offsetY, scaleOf(region), minOffsetYPixels))
    end
    -- Measured (gap W24, Era 1.15.9.71313 and Forever 1.60.1.71309): PixelUtil has no SetStatusBarValue, so none is made here.
    defs.PixelUtil = PU

    -- Levels 8 and lower keep the answers they gave before the CTProbe v19 measurements (#424): a plan that does not declare level 9
    -- keeps its old result. The measured answers above are level 9 only.
    if not env.level9 then
        defs.ShowUIPanel = function(frame) if frame then frame:Show() end end
        -- Wiki "API BreakUpLargeNumbers": groups the last two triples of the whole part ("1234,567,890"); under 1000 it keeps two decimals,
        -- cut not rounded (unmeasured, chosen, gap M8).
        defs.BreakUpLargeNumbers = function(n)
            n = tonumber(n) or 0
            if n < 1000 then
                local cut = floor(n * 100) / 100
                local s = string.format("%.2f", cut):gsub("0+$", ""):gsub("%.$", "")
                return (s:gsub("%.", _G.DECIMAL_SEPERATOR or "."))
            end
            local s = string.format("%d", floor(n))
            local out = s:sub(-3)
            local rest = s:sub(1, -4)
            if #rest > 0 then out = rest:sub(-3) .. sep() .. out; rest = rest:sub(1, -4) end
            if #rest > 0 then out = rest .. sep() .. out end
            return out
        end
        -- mail and craftingorder keep the realm; a realm-less name gets the player's (unmeasured, chosen, gap M8).
        defs.Ambiguate = function(fullName, context)
            local name, realm = fullName:match("^(.-)%-(.+)$")
            if not name then name = fullName end
            local mine
            if _G.GetNormalizedRealmName then mine = _G.GetNormalizedRealmName() end
            if mine == nil and _G.GetRealmName then mine = (_G.GetRealmName() or ""):gsub("[%s%-]", "") end
            local same = realm == nil or realm == mine
            if context == "short" then return name end
            if context == "mail" or context == "craftingorder" then
                realm = realm or mine
                return realm and (name .. "-" .. realm) or name
            end
            if same then return name end
            return name .. "-" .. realm
        end
        function PU.SetStatusBarValue(statusBar, value) statusBar:SetValue(value) end -- (unmeasured, chosen, gap W24)
    end

    ---------------------------------------------------------------- SecondsFormatter
    -- Blizzard_SharedXML/TimeUtil.lua (era and forever read the same). Strings come from _G when the client has them, else enUS.
    local SF = {
        Abbreviation = { None = 1, Truncate = 2, OneLetter = 3 },
        Interval = { Seconds = 1, Minutes = 2, Hours = 3, Days = 4 },
    }
    local SFC = { ZeroApproximationThreshold = 0, ConvertToLower = true, DontConvertToLower = false, RoundUpLastUnit = true,
        DontRoundUpLastUnit = false, RoundUpIntervals = true, DontRoundUpIntervals = false }
    -- per interval: seconds, then the _G names and enUS fallbacks of the none, truncated and one-letter strings
    local UNITS = {
        { 1, { "D_SECONDS", "%d |4Second:Seconds;" }, { "SECONDS_ABBR", "%d |4Sec:Sec;" }, { "SECOND_ONELETTER_ABBR", "%d s" } },
        { 60, { "D_MINUTES", "%d |4Minute:Minutes;" }, { "MINUTES_ABBR", "%d |4Min:Min;" }, { "MINUTE_ONELETTER_ABBR", "%d m" } },
        { 3600, { "D_HOURS", "%d |4Hour:Hours;" }, { "HOURS_ABBR", "%d |4Hr:Hr;" }, { "HOUR_ONELETTER_ABBR", "%d h" } },
        { 86400, { "D_DAYS", "%d |4Day:Days;" }, { "DAYS_ABBR", "%d |4Day:Days;" }, { "DAY_ONELETTER_ABBR", "%d d" } },
    }
    local function describe(interval)
        local u = UNITS[interval]
        if not u then return nil end
        local fmt = {}
        for i = 1, 3 do fmt[i] = _G[u[i + 1][1]] or u[i + 1][2] end
        return { seconds = u[1], formatString = fmt }
    end
    SF.IntervalDescription = {}
    for i = 1, #UNITS do SF.IntervalDescription[i] = describe(i) end
    -- The game draws |4one:many; by the number before it; text built here resolves it for the number it formats.
    local function expand(text, n)
        return (text:gsub("|4([^:;]*):([^;]*);", function(one, many) return n == 1 and one or many end))
    end
    local SFM = {}
    function SFM:Init(approximationSeconds, defaultAbbreviation, roundUpLastUnit, convertToLower, roundUpIntervals)
        self:SetApproximationSeconds(approximationSeconds or 0)
        self:SetMinInterval(SF.Interval.Seconds)
        self:SetDefaultAbbreviation(defaultAbbreviation or SF.Abbreviation.None)
        self:SetCanRoundUpLastUnit(roundUpLastUnit or SFC.DontRoundUpLastUnit)
        self:SetCanRoundUpIntervals(roundUpIntervals or SFC.DontRoundUpIntervals)
        self:SetDesiredUnitCount(2)
        self:SetStripIntervalWhitespace(false)
        self:SetConvertToLower(convertToLower or false)
    end
    function SFM:SetStripIntervalWhitespace(strip) self.stripIntervalWhitespace = strip end
    function SFM:GetStripIntervalWhitespace() return self.stripIntervalWhitespace end
    function SFM:SetConvertToLower(v) self.convertToLower = v end
    function SFM:GetMaxInterval() return #UNITS end
    function SFM:GetIntervalDescription(interval) return describe(interval) end
    function SFM:GetIntervalSeconds(interval) local d = describe(interval) return d and d.seconds or nil end
    function SFM:CanApproximate(seconds) return seconds > 0 and seconds < self:GetApproximationSeconds() end
    function SFM:SetDefaultAbbreviation(v) self.defaultAbbreviation = v end
    function SFM:GetDefaultAbbreviation() return self.defaultAbbreviation end
    function SFM:SetApproximationSeconds(v) self.approximationSeconds = v end
    function SFM:GetApproximationSeconds() return self.approximationSeconds end
    function SFM:SetCanRoundUpLastUnit(v) self.roundUpLastUnit = v end
    function SFM:CanRoundUpLastUnit() return self.roundUpLastUnit end
    function SFM:SetCanRoundUpIntervals(v) self.roundUpIntervals = v end
    function SFM:CanRoundUpIntervals() return self.roundUpIntervals end
    function SFM:SetDesiredUnitCount(v) self.unitCount = v end
    function SFM:GetDesiredUnitCount() return self.unitCount end
    function SFM:SetMinInterval(v) self.minInterval = v end
    function SFM:GetMinInterval() return self.minInterval end
    function SFM:GetFormatString(interval, abbreviation, convertToLower)
        local text = describe(interval).formatString[abbreviation]
        if convertToLower then text = text:lower() end
        if (_G.TIME_UTIL_WHITE_SPACE_STRIPPABLE ~= false) and self:GetStripIntervalWhitespace() then text = text:gsub(" ", "") end
        return text
    end
    function SFM:FormatZero(abbreviation, convertToLower)
        local text = self:GetFormatString(self:GetMinInterval(0), abbreviation, convertToLower)
        return expand(text, 0):format(0)
    end
    function SFM:FormatMillseconds(ms, abbreviation) return self:Format(ms / 1000, abbreviation) end
    -- Format: the largest units first, up to the desired count; the last unit rounds up when asked; under the approximation
    -- threshold it is "< 2 minutes". (The game's own text for "<" is LESS_THAN_OPERAND, enUS "< %s".)
    function SFM:Format(seconds, abbreviation)
        if seconds == nil then return "" end
        seconds = ceil(seconds)
        abbreviation = abbreviation or self:GetDefaultAbbreviation()
        if seconds <= 0 then return self:FormatZero(abbreviation, self.convertToLower) end
        local minInterval, maxInterval = self:GetMinInterval(seconds), self:GetMaxInterval()
        if self:CanApproximate(seconds) then
            local interval = math.max(minInterval, SF.Interval.Minutes)
            while interval < maxInterval do
                if seconds > self:GetIntervalSeconds(interval + 1) then interval = interval + 1 else break end
            end
            local n = ceil(seconds / self:GetIntervalSeconds(interval))
            local unit = expand(self:GetFormatString(interval, abbreviation, self.convertToLower), n):format(n)
            return (_G.LESS_THAN_OPERAND or "< %s"):format(unit)
        end
        local output, appended = "", 0
        local desired = self:GetDesiredUnitCount(seconds)
        local units = {}
        for _, v in pairs(SF.Interval) do units[v] = 0 end
        local current = maxInterval
        while appended < desired and current >= minInterval do
            local size = self:GetIntervalSeconds(current)
            if seconds >= size then
                appended = appended + 1
                local quotient = seconds / size
                if self:CanRoundUpLastUnit() and (minInterval == current or appended == desired) then
                    units[current] = ceil(quotient)
                else
                    units[current] = floor(quotient)
                end
                seconds = math.fmod(seconds, size)
            end
            current = current - 1
        end
        if self:CanRoundUpIntervals() then -- 60 minutes become 1 hour, inside the shown band
            for interval, value in ipairs(units) do
                if value == self:GetIntervalSeconds(interval) then -- the source compares the count with the unit's seconds
                    if interval + 1 <= maxInterval then
                        units[interval + 1] = units[interval + 1] + 1
                        units[interval] = 0
                    end
                end
            end
        end
        for interval = #units, 1, -1 do
            local value = units[interval]
            if value > 0 then
                if output ~= "" then output = output .. (_G.TIME_UNIT_DELIMITER or " ") end
                output = output .. expand(self:GetFormatString(interval, abbreviation, self.convertToLower), value):format(value)
            end
        end
        if output == "" then return self:FormatZero(abbreviation, self.convertToLower) end -- no acceptable form
        return output
    end
    defs.SecondsFormatter, defs.SecondsFormatterConstants, defs.SecondsFormatterMixin = SF, SFC, SFM

    -- The level 9 (#410) definitions above (the bar-index getters, the ScrollBox and ScrollBar mixins, the ScrollUtil helpers) answer
    -- only at level 9: below it the names stay what main had (tests/test_level8_golden.lua). Level 9 sets them again further down.
    if not env.level9 then
        for _, name in ipairs({ "GetBonusBarIndex", "GetExtraBarIndex", "GetMultiCastBarIndex", "GetOverrideBarIndex", "GetTempShapeshiftBarIndex",
            "GetVehicleBarIndex", "ScrollBarMixin", "ScrollBoxBaseMixin", "ScrollBoxListMixin", "ScrollBoxMixin",
            "ScrollUtil.AddAcquiredFrameCallback", "ScrollUtil.AddInitializedFrameCallback", "ScrollUtil.AddLinearDragBehavior",
            "ScrollUtil.AddManagedScrollBarVisibilityBehavior", "ScrollUtil.AddReleasedFrameCallback", "ScrollUtil.AddResizableChildrenBehavior",
            "ScrollUtil.AddSelectionBehavior", "ScrollUtil.AddTreeDragBehavior", "ScrollUtil.InitDefaultLinearDragBehavior",
            "ScrollUtil.InitDefaultTreeDragBehavior", "ScrollUtil.InitScrollBar", "ScrollUtil.InitScrollBoxWithScrollBar",
            "ScrollUtil.InitScrollFrameWithScrollBar", "ScrollUtil.InitScrollingMessageFrameWithScrollBar",
            "ScrollUtil.RegisterScrollBoxWithScrollBar" }) do defs[name] = nil end
    end

    ---------------------------------------------------------------- Offline level 9 (#385-#393)
    -- Everything below answers only at level 9: levels 1-8 keep the stubs the census made (AGENTS.md, Compatibility).
    local before9 = {}
    for k, v in pairs(defs) do before9[k] = v end
    if env.level9 then
        -- Moved here from before the gate (review): pool collection extras and ScrollBox/ScrollUtil answer only at level 9.
        -- Blizzard_SharedXMLBase/Pools.lua PoolCollectionBaseMixin: CreatePool takes the arguments of GetOrCreatePool; a template with
        -- no pool enumerates nothing (nop) and releases nothing.
        Coll.CreatePool = Coll.GetOrCreatePool
        function Coll:HasPool(poolKey) return self.pools[poolKey] ~= nil end
        function Coll:ReleaseAllByTemplate(template, specialization)
            local p = self:GetPool(template, specialization)
            if p then p:ReleaseAll() end
        end
        function Coll:EnumerateActiveByTemplate(template, specialization)
            local p = self:GetPool(template, specialization)
            if p then return p:EnumerateActive() end
            return function() end
        end
        -- Level 9 (#410): ScrollBoxBaseMixin, ScrollBoxListMixin and ScrollBoxMixin, the methods that answer a value
        -- (wow-ui-source Blizzard_SharedXML/Shared/Scroll/ScrollBox.lua, ScrollController.lua; era and forever alike). Nothing is laid out:
        -- the derived extent is 0, so a percentage is 0 as in the source and a box has no scrollable extent. ScrollUtil.* is not here.
        local function box(self) return self.view end
        local function padding(self, side, getter)
            local view = box(self)
            local p = view and view.GetPadding and view:GetPadding()
            if p then
                if type(p[getter]) == "function" then return p[getter](p) end
                return p[side] or 0
            end
            return 0
        end
        local SB = {}
        function SB:OnLoad()
            self.isScrollController, self.panExtentPercentage, self.allowScroll = true, 0.1, true
            self.wheelPanScalar = self.wheelPanScalar or 2.0
        end
        function SB:Init(view) self:SetView(view); self:ScrollToBegin() end
        function SB:SetView(view)
            if not view then error("ScrollBoxBaseMixin:SetView requires a valid view.") end
            self.view = view
        end
        function SB:GetView() return self.view end
        function SB:HasView() return self.view ~= nil end
        function SB:GetScrollTarget() return self.ScrollTarget end
        function SB:IsHorizontal() return self.isHorizontal == true or (self.view ~= nil and self.view.isHorizontal == true) end
        function SB:GetScrollPercentage() return self.scrollPercentage or 0 end
        function SB:SetScrollPercentage(p)
            p = math.max(0, math.min(1, p))
            self.scrollPercentage = p
        end
        function SB:ScrollToBegin() self:SetScrollPercentage(0) end
        function SB:ScrollToEnd() self:SetScrollPercentage(1) end
        function SB:IsScrollAllowed() return self.allowScroll ~= false end
        function SB:SetScrollAllowed(allow) self.allowScroll = allow end
        function SB:CanInterpolateScroll() return self.canInterpolateScroll == true end
        function SB:GetPanExtent() local v = box(self); return v and v.GetPanExtent and v:GetPanExtent(self) or 0 end
        function SB:SetPanExtent(e) local v = box(self); if v and v.SetPanExtent then v:SetPanExtent(e) end end
        function SB:GetExtent() return 0 end
        function SB:GetVisibleExtent()
            local e = self:IsHorizontal() and self:GetWidth() or self:GetHeight()
            return math.floor((e or 0) + 0.5)
        end
        function SB:GetDerivedExtent() return 0 end
        function SB:RecalculateDerivedExtent() return 0 end
        function SB:GetDerivedScrollRange() return math.max(0, self:GetDerivedExtent() - self:GetVisibleExtent()) end
        function SB:GetDerivedScrollOffset() return self:GetDerivedScrollRange() * self:GetScrollPercentage() end
        function SB:GetVisibleExtentPercentage()
            local extent = self:GetDerivedExtent()
            if extent > 0 then return self:GetVisibleExtent() / extent end
            return 0
        end
        function SB:CalculatePanExtentPercentage()
            local range = self:GetDerivedScrollRange()
            if range > 0 then return self:GetPanExtent() / range end
            return 0
        end
        -- ScrollController.lua: the pan percentage a box or bar keeps (default 0.1) and the wheel's share of it.
        function SB:GetPanExtentPercentage() return self.panExtentPercentage or 0.1 end
        function SB:SetPanExtentPercentage(p) self.panExtentPercentage = math.max(0, math.min(1, p)) end
        function SB:GetWheelPanPercentage() return math.max(0, math.min(1, self:GetPanExtentPercentage() * (self.wheelPanScalar or 2.0))) end
        function SB:IsAtBegin() return math.abs(self:GetScrollPercentage()) < 1e-6 end
        function SB:IsAtEnd() return math.abs(self:GetScrollPercentage() - 1) < 1e-6 end
        function SB:CalculateScrollPercentage()
            local range = self:GetDerivedScrollRange()
            if range > 0 then return self:GetDerivedScrollOffset() / range end
            return 0
        end
        function SB:HasScrollableExtent()
            local p = self:GetVisibleExtentPercentage()
            return p > 1e-6 and p < 1 - 1e-6 -- MathUtil.Epsilon
        end
        function SB:ScrollToOffset(offset)
            local range = self:GetDerivedScrollRange()
            if range > 0 then self:SetScrollPercentage(offset / range) end
        end
        function SB:SetAlignmentOverlapIgnored(i) self.alignmentOverlapIgnored = i end
        function SB:IsAlignmentOverlapIgnored() return self.alignmentOverlapIgnored end
        function SB:SetEdgeFadeLength(length)
            length = math.abs(length)
            self.edgeFade = self:IsHorizontal() and { x = length, y = 0 } or { x = 0, y = length }
        end
        function SB:HasEdgeFade() return self.edgeFade ~= nil end
        function SB:ClearEdgeFade() self.edgeFade = nil end
        function SB:CalculateEdgeFade()
            local first, second = 1, 1
            local offset = self:GetScrollPercentage()
            if offset < 0.15 then first = offset / 0.15 end
            if offset > 0.85 then second = 1 - (offset - 0.85) / 0.15 end
            return math.max(0, math.min(1, first)), math.max(0, math.min(1, second))
        end
        function SB:ShouldUseShadowsForEdgeFade() return self.alwaysUseShadowsForEdgeFade or not self:HasEdgeFade() end
        function SB:SetUseShadowsForEdgeFade(use) self.alwaysUseShadowsForEdgeFade = use end
        function SB:SetPadding(p) local v = box(self); if v and v.SetPadding then v:SetPadding(p) end end
        function SB:GetPadding() local v = box(self); return v and v.GetPadding and v:GetPadding() or nil end
        function SB:GetLeftPadding() return padding(self, "left", "GetLeft") end
        function SB:GetTopPadding() return padding(self, "top", "GetTop") end
        function SB:GetRightPadding() return padding(self, "right", "GetRight") end
        function SB:GetBottomPadding() return padding(self, "bottom", "GetBottom") end
        function SB:GetUpperPadding() return self:IsHorizontal() and self:GetLeftPadding() or self:GetTopPadding() end
        function SB:GetLowerPadding() return self:IsHorizontal() and self:GetRightPadding() or self:GetBottomPadding() end
        function SB:GetExtentPadding() return self:GetUpperPadding() + self:GetLowerPadding() end
        -- Row frames from the view (#377): populated when a ScrollBoxList binds a data provider.
        function SB:GetFrames() local v = box(self); return v and v.frames or {} end
        function SB:GetFrameCount() local v = box(self); return v and v.frames and #v.frames or 0 end
        function SB:FindFrame(elem) local v = box(self); return v and v.frameByData and elem ~= nil and v.frameByData[elem] or nil end
        function SB:FindFrameByPredicate(pred)
            local v = box(self)
            if not v or type(pred) ~= "function" then return nil end
            for _, f in ipairs(v.frames or {}) do
                if pred(f, v.dataByFrame and v.dataByFrame[f]) then return f end
            end
            return nil
        end
        defs.ScrollBoxBaseMixin = SB

        local SL = fromMixins(SB)
        local function provider(self)
            local v = box(self)
            return v and v.GetDataProvider and v:GetDataProvider() or nil
        end
        function SL:Init(view) self:Flush(); SB.Init(self, view) end
        function SL:Flush()
            local v = box(self)
            if v and v.FlushFrames then v:FlushFrames() end
        end
        function SL:ForEachFrame(fn)
            local v = box(self)
            if v and v.ForEachFrame then v:ForEachFrame(fn) end
        end
        function SL:ReverseForEachFrame(fn)
            local v = box(self)
            if v and v.ReverseForEachFrame then v:ReverseForEachFrame(fn) end
        end
        function SL:EnumerateFrames()
            local v = box(self)
            local list, i = v and v.frames or {}, 0
            return function() i = i + 1; return list[i] end
        end
        function SL:ReinitializeFrames()
            local v = box(self)
            if v and v.LayoutFrames then v:LayoutFrames(self) end
        end
        function SL:GetDataProvider() return provider(self) end
        function SL:HasDataProvider() return provider(self) ~= nil end
        function SL:RemoveDataProvider()
            local v = box(self)
            if v then v.dataProvider = nil; if v.FlushFrames then v:FlushFrames() end end
        end
        function SL:FlushDataProvider()
            local p = provider(self)
            if p then p:Flush() end
            local v = box(self)
            if v and v.FlushFrames then v:FlushFrames() end
        end
        function SL:SetDataProvider(dp, retainScrollPosition)
            local v = box(self)
            if not v then error("A view is required before assigning the data provider.") end
            local prev = v.dataProvider
            if prev and prev ~= dp and type(prev.UnregisterCallback) == "function" then
                prev:UnregisterCallback("OnSizeChanged", self)
                prev:UnregisterCallback("OnSort", self)
            end
            v:SetDataProvider(dp)
            if type(dp) == "table" and type(dp.RegisterCallback) == "function" then
                dp:RegisterCallback("OnSizeChanged", function() if v.LayoutFrames then v:LayoutFrames(self) end end, self)
                dp:RegisterCallback("OnSort", function() if v.LayoutFrames then v:LayoutFrames(self) end end, self)
            end
            if v.LayoutFrames then v:LayoutFrames(self) end
            if not retainScrollPosition then self:ScrollToBegin() end
        end
        function SL:GetDataProviderSize() local p = provider(self); return p and p:GetSize() or 0 end
        function SL:ForEachElementData(fn) local p = provider(self); if p then p:ForEach(fn) end end
        function SL:ReverseForEachElementData(fn) local p = provider(self); if p then p:ReverseForEach(fn) end end
        function SL:EnumerateDataProviderEntireRange() local p = provider(self); return p and p:Enumerate() or function() end end
        function SL:EnumerateDataProvider(a, b) local p = provider(self); return p and p:Enumerate(a, b) or function() end end
        function SL:FindElementData(i) local p = provider(self); return p and p:Find(i) end
        function SL:FindElementDataByPredicate(pred) local p = provider(self); return p and p:FindElementDataByPredicate(pred) end
        function SL:FindElementDataIndex(d) local p = provider(self); if p then return (p:FindIndex(d)) end end
        function SL:FindElementDataIndexByPredicate(pred) local p = provider(self); return p and p:FindIndexByPredicate(pred) end
        function SL:FindByPredicate(pred) local p = provider(self); if p then return p:FindByPredicate(pred) end end
        function SL:FindFrameElementDataIndex(frame)
            local v = box(self)
            return v and v.indexByFrame and frame ~= nil and v.indexByFrame[frame] or nil
        end
        function SL:ContainsElementDataByPredicate(pred) local p = provider(self); return p ~= nil and p:ContainsByPredicate(pred) end
        function SL:GetDataIndexBegin() local n = self:GetFrameCount(); return n > 0 and 1 or 0 end
        function SL:GetDataIndexEnd() return self:GetFrameCount() end
        function SL:IsVirtualized() return true end
        defs.ScrollBoxListMixin = SL

        defs.ScrollBoxMixin = fromMixins(SB)

        -- ScrollBarMixin (Blizzard_SharedXML/Shared/Scroll/ScrollBar.lua): the getters and setters that keep a value. Nothing is drawn
        -- or interpolated; a bar starts at 0 with a visible extent of 0 (no scrollable extent), as the source's getters answer.
        local SBar = {}
        for _, name in ipairs({ "GetScrollPercentage", "SetScrollPercentage", "GetPanExtentPercentage", "SetPanExtentPercentage",
            "GetWheelPanPercentage", "IsAtBegin", "IsAtEnd", "IsScrollAllowed", "SetScrollAllowed", "IsHorizontal" }) do SBar[name] = SB[name] end
        function SBar:OnLoad() SB.OnLoad(self) end
        function SBar:Init(visible, pan)
            self:SetScrollPercentage(0); self:SetPanExtentPercentage(pan or 0.1); self:SetVisibleExtentPercentage(visible or 0)
        end
        function SBar:SetVisibleExtentPercentage(p) self.visibleExtentPercentage = math.max(0, math.min(1, p)) end
        function SBar:GetVisibleExtentPercentage() return self.visibleExtentPercentage or 0 end
        function SBar:ScrollToBegin() self:SetScrollPercentage(0) end
        function SBar:ScrollToEnd() self:SetScrollPercentage(1) end
        function SBar:HasScrollableExtent()
            local p = self:GetVisibleExtentPercentage()
            return p > 1e-6 and p < 1 - 1e-6
        end
        function SBar:CanInterpolateScroll() return false end
        -- ScrollBar.lua: GetTrack answers self.Track and GetThumb its Thumb (the XML's parentKey children).
        function SBar:GetTrack() return self.Track end
        function SBar:GetThumb() local t = self:GetTrack(); return t and t.Thumb end
        defs.ScrollBarMixin = SBar

        -- Blizzard_DeprecatedActionBar/Deprecated_ActionBar.lua (forever and era): the global bar-index getters call C_ActionBar (#410).
        for _, name in ipairs({ "GetBonusBarIndex", "GetExtraBarIndex", "GetMultiCastBarIndex", "GetOverrideBarIndex", "GetTempShapeshiftBarIndex",
            "GetVehicleBarIndex" }) do
            defs[name] = function(...)
                local c = rawget(_G, "C_ActionBar")
                local fn = type(c) == "table" and c[name]
                if type(fn) == "function" then return fn(...) end
            end
        end
        -- Blizzard_SharedXML/Shared/Scroll/ScrollUtil.lua: the helpers an addon calls on a ScrollBox. Nothing is laid out or dragged.
        -- A behavior object (drag, selection) keeps what its Set* methods are given and answers it from Get*/Is*; any other method of
        -- it does nothing and answers nothing (unmeasured, chosen, gap W6: the source's behaviors are large and need a drawn ScrollBox).
        local function behavior()
            local b, kept = {}, {}
            return setmetatable(b, { __index = function(_, k)
                if type(k) ~= "string" then return nil end
                local what = k:match("^Set(%w+)$")
                if what then return function(self, ...) kept[what] = (...); return self end end
                if k:match("^Get") or k:match("^Is") then
                    local key = k:match("^Get(%w+)$") or k:match("^Is(%w+)$")
                    return function() return kept[key] end
                end
                return function() end
            end })
        end
        local function onScrollBox(scrollBox, scrollBar, view)
            scrollBox.view, scrollBox.scrollBar = view, scrollBar
        end
        defs["ScrollUtil.InitScrollBoxWithScrollBar"] = onScrollBox
        defs["ScrollUtil.RegisterScrollBoxWithScrollBar"] = function(scrollBox, scrollBar) onScrollBox(scrollBox, scrollBar, scrollBox.view) end
        defs["ScrollUtil.InitScrollBar"] = function() end
        defs["ScrollUtil.InitScrollFrameWithScrollBar"] = function(scrollFrame, scrollBar) scrollFrame.scrollBar = scrollBar end
        defs["ScrollUtil.InitScrollingMessageFrameWithScrollBar"] = function(messageFrame, scrollBar) messageFrame.scrollBar = scrollBar end
        defs["ScrollUtil.AddManagedScrollBarVisibilityBehavior"] = function() return behavior() end
        defs["ScrollUtil.AddResizableChildrenBehavior"] = function() end
        defs["ScrollUtil.AddSelectionBehavior"] = function() return behavior() end
        defs["ScrollUtil.AddLinearDragBehavior"] = function() return behavior() end
        defs["ScrollUtil.AddTreeDragBehavior"] = function() return behavior() end
        -- InitDefaultLinearDragBehavior and InitDefaultTreeDragBehavior add the behavior and set its area margin and callbacks (source
        -- lines 1583-1594); the tree one sets the margin 5 itself.
        defs["ScrollUtil.InitDefaultLinearDragBehavior"] = function() return behavior() end
        defs["ScrollUtil.InitDefaultTreeDragBehavior"] = function() local b = behavior(); b:SetAreaIntersectMargin(5); return b end
        -- A frame callback is registered with the ScrollBox's own RegisterCallback when it has one (a ScrollBox made from the census has
        -- none, and no frame is ever made, so the callback never runs).
        local function frameCallback(event)
            return function(scrollBox, callback, owner)
                local reg = type(scrollBox) == "table" and scrollBox.RegisterCallback
                if type(reg) == "function" then pcall(reg, scrollBox, event, callback, owner) end
            end
        end
        defs["ScrollUtil.AddInitializedFrameCallback"] = frameCallback("OnInitializedFrame")
        defs["ScrollUtil.AddAcquiredFrameCallback"] = frameCallback("OnAcquiredFrame")
        defs["ScrollUtil.AddReleasedFrameCallback"] = frameCallback("OnReleasedFrame")
        local function createInit(mixin, ...)
            local o = fromMixins(mixin)
            if o.Init then o:Init(...) end
            return o
        end
        local function copyTable(t)
            if type(t) ~= "table" then return t end
            local o = {}
            for k, v in pairs(t) do o[k] = copyTable(v) end
            return o
        end

        ------------------------------------------------------------ WorldMapFrame data providers (#386)
        -- Blizzard_MapCanvas/MapCanvas_DataProviderBase.lua (MapCanvasDataProviderMixin, MapCanvasPinMixin) and
        -- Blizzard_MapCanvas/Blizzard_MapCanvas.lua (MapCanvasMixin: OnLoad, SetMapID, AddDataProvider, AcquirePin ...), era and forever.
        -- Nothing is drawn: a pin is a frame from a frame pool; positions, scale, nudging and the scroll container are not modeled.
        local DPM = {}
        function DPM:OnAdded(owningMap) self.owningMap = owningMap end
        function DPM:OnRemoved(owningMap)
            assert(owningMap == self.owningMap)
            self.owningMap = nil
            if self.registeredEvents then
                for event in pairs(self.registeredEvents) do owningMap:UnregisterEvent(event) end
                self.registeredEvents = nil
            end
        end
        function DPM:GetMap() return self.owningMap end
        function DPM:OnMapChanged() self:RefreshAllData() end
        function DPM:RegisterEvent(event)
            self.registeredEvents = self.registeredEvents or {}
            if not self.registeredEvents[event] then
                self.registeredEvents[event] = true
                self:GetMap():AddDataProviderEvent(event)
            end
        end
        function DPM:UnregisterEvent(event)
            if self.registeredEvents and self.registeredEvents[event] then
                self.registeredEvents[event] = nil
                self:GetMap():RemoveDataProviderEvent(event)
            end
        end
        function DPM:SignalEvent(event, ...)
            if self.registeredEvents and self.registeredEvents[event] then self:OnEvent(event, ...) end
        end
        defs.MapCanvasDataProviderMixin = DPM
        local PIN = {}
        function PIN:GetMap() return self.owningMap end
        function PIN:SetPosition(x, y, insetIndex)
            self.normalizedX, self.normalizedY, self.insetIndex = x, y, insetIndex
            self:GetMap():SetPinPosition(self, x, y, insetIndex)
        end
        function PIN:GetPosition() return self.normalizedX, self.normalizedY, self.insetIndex end
        defs.MapCanvasPinMixin = PIN

        -- The members of the census frame (WorldMapFrame): the harness sets them after the modules load (H.level8).
        local function newMap()
            local M = {}
            -- OnLoad keeps these tables (the harness sets pinPools too): a fresh map has none of the above filled.
            function M:AddDataProvider(dataProvider)
                self.dataProviders[dataProvider] = true
                dataProvider:OnAdded(self)
            end
            function M:RemoveDataProvider(dataProvider)
                dataProvider:RemoveAllData()
                self.dataProviders[dataProvider] = nil
                dataProvider:OnRemoved(self)
            end
            function M:AddDataProviderEvent(event)
                self.dataProviderEventsCount[event] = (self.dataProviderEventsCount[event] or 0) + 1
                call(self, "RegisterEvent", event)
            end
            function M:RemoveDataProviderEvent(event)
                local n = self.dataProviderEventsCount[event]
                if n then
                    self.dataProviderEventsCount[event] = n - 1
                    if n - 1 == 0 then self.dataProviderEventsCount[event] = nil; call(self, "UnregisterEvent", event) end
                end
            end
            function M:SetMapID(mapID)
                if self.mapID ~= mapID then
                    self.mapID = mapID
                    for dataProvider in pairs(self.dataProviders) do dataProvider:OnMapChanged() end
                end
            end
            function M:GetMapID()
                if self.mapID then return self.mapID end
                local mu = _G.MapUtil
                if type(mu) == "table" and type(mu.GetDisplayableMapForPlayer) == "function" then return mu.GetDisplayableMapForPlayer() end
            end
            function M:SetPinTemplateType(template, kind) self.pinTemplateTypes[template] = kind end
            function M:GetPinTemplateType(template)
                local kind = self.pinTemplateTypes[template]
                if not kind then
                    local info = _G.C_XMLUtil and _G.C_XMLUtil.GetTemplateInfo and _G.C_XMLUtil.GetTemplateInfo(template)
                    kind = type(info) == "table" and info.type or "FRAME"
                    self.pinTemplateTypes[template] = kind
                end
                return kind
            end
            local function onPinReleased(pool, pin)
                defs.Pool_HideAndClearAnchors(pool, pin)
                call(pin, "OnReleased")
                pin.pinTemplate, pin.owningMap = nil, nil
            end
            function M:AcquirePin(template, ...)
                if not self.pinPools[template] then
                    self.pinPools[template] = defs.CreateFramePool(self:GetPinTemplateType(template), self, template, onPinReleased)
                end
                local pin, new = self.pinPools[template]:Acquire()
                pin.pinTemplate, pin.owningMap = template, self
                if new then call(pin, "OnLoad") end
                call(pin, "Show")
                call(pin, "OnAcquired", ...)
                return pin
            end
            function M:RemovePin(pin) self.pinPools[pin.pinTemplate]:Release(pin) end
            function M:RemoveAllPinsByTemplate(template)
                if self.pinPools[template] then self.pinPools[template]:ReleaseAll() end
            end
            function M:EnumeratePinsByTemplate(template)
                if self.pinPools[template] then return self.pinPools[template]:EnumerateActive() end
                return noop
            end
            function M:GetNumActivePinsByTemplate(template)
                return self.pinPools[template] and self.pinPools[template]:GetNumActive() or 0
            end
            -- Blizzard_MapCanvas MapCanvasMixin:GetCanvasScale answers the scroll container's canvas scale, a number; measured (gap W22,
            -- CTProbe v19: 0.57884237628259 on Era 1.15.9.71313, 0.6956087215218 on Forever 1.60.1.71309). Leatrix_Maps divides by it.
            local defaultCanvasScale = era and 0.57884237628259 or 0.6956087215218
            function M:GetCanvasScale() return self._canvasScale or defaultCanvasScale end
            function M:SetPinPosition() end -- (unmeasured, chosen, gap W22: the canvas does not place pins offline)
            function M:EnumerateAllPins()
                local list = {}
                for _, pool in pairs(self.pinPools) do for pin in pool:EnumerateActive() do list[#list + 1] = pin end end
                local i = 0
                return function() i = i + 1; return list[i] end
            end
            M.dataProviders, M.dataProviderEventsCount, M.pinTemplateTypes = {}, {}, {}
            -- Blizzard_WorldMap/Blizzard_WorldMap.lua:106 (OnLoad, forever 1.60.1): the quest log's width. Level 9 only (frames9).
            if not era then M.questLogWidth = 333 end -- measured (gap W22): Era 1.15.9.71313 has no questLogWidth, Forever 1.60.1.71309 reads 333
            -- Blizzard_WorldMap.lua:450 (OnLoad): the overlay frames an addon adds to; a map has none at first.
            -- Measured (gap W22): Era has no overlayFrames (nil); Forever has a table (11 entries, added by Blizzard's own map code: none here).
            if not era then M.overlayFrames = {} end
            return M
        end
        env.frames9 = { WorldMapFrame = newMap() }

        ------------------------------------------------------------ C_CurveUtil objects (#392)
        -- wiki: ScriptObject CurveObject, ColorCurveObject, CurveObjectBase (AddPoint, ClearPoints, Copy, Evaluate, GetPoint, GetPointCount,
        -- GetPoints, RemovePoint, SetPoints, SetToDefaults, GetType, SetType, HasSecretValues; EvaluateUnpacked on a color curve).
        -- The wiki gives no formulas: Evaluate interpolates linearly between the points sorted by x, holds the end values outside
        -- them, holds the earlier point's value for the Step type, and answers 0 (a color: transparent black) with no point
        -- (unmeasured, chosen, gap M7).
        local function curveType(name, fallback)
            local e = _G.Enum and _G.Enum.LuaCurveType
            return e and e[name] or fallback
        end
        local function makeCurve(isColor)
            local C = {}
            C.__index = C
            local c = setmetatable({ points = {}, curveType = curveType("Linear", 0) }, C)
            function C:AddPoint(x, y) self.points[#self.points + 1] = { x = x, y = y } end
            function C:ClearPoints() self.points = {} end
            function C:GetPointCount() return #self.points end
            function C:GetPoint(i) local p = self.points[i]; if p then return { x = p.x, y = p.y } end end
            function C:GetPoints()
                local out = {}
                for i, p in ipairs(self.points) do out[i] = { x = p.x, y = p.y } end
                return out
            end
            function C:RemovePoint(i) table.remove(self.points, i) end
            function C:SetPoints(points)
                self.points = {}
                for i, p in ipairs(points or {}) do self.points[i] = { x = p.x, y = p.y } end
            end
            function C:SetToDefaults() self.points = {}; self.curveType = curveType("Linear", 0) end
            function C:GetType() return self.curveType end
            function C:SetType(t) self.curveType = t end
            function C:HasSecretValues() return false end
            function C:Copy()
                local o = makeCurve(isColor)
                o:SetPoints(self.points); o:SetType(self.curveType)
                return o
            end
            local function parts(y)
                if not isColor then return { y } end
                local r, g, b, a = call(y, "GetRGBA")
                return { r or 0, g or 0, b or 0, a or 1 }
            end
            local function evaluate(self, x)
                local pts = {}
                for i, p in ipairs(self.points) do pts[i] = p end
                table.sort(pts, function(a, b) return a.x < b.x end)
                if #pts == 0 then return isColor and { 0, 0, 0, 0 } or { 0 } end
                if x <= pts[1].x then return parts(pts[1].y) end
                for i = 2, #pts do
                    local lo, hi = pts[i - 1], pts[i]
                    if x <= hi.x then
                        local a, b = parts(lo.y), parts(hi.y)
                        if self.curveType == curveType("Step", -1) or hi.x == lo.x then return a end
                        local t = (x - lo.x) / (hi.x - lo.x)
                        local out = {}
                        for k = 1, #a do out[k] = a[k] + (b[k] - a[k]) * t end
                        return out
                    end
                end
                return parts(pts[#pts].y)
            end
            if isColor then
                function C:EvaluateUnpacked(x) return unpack(evaluate(self, x), 1, 4) end
                function C:Evaluate(x) return _G.CreateColor(unpack(evaluate(self, x), 1, 4)) end
            else
                function C:Evaluate(x) return evaluate(self, x)[1] end
            end
            return c
        end
        defs["C_CurveUtil.CreateCurve"] = function() return makeCurve(false) end
        defs["C_CurveUtil.CreateColorCurve"] = function() return makeCurve(true) end

        ------------------------------------------------------------ ScrollBox views (#392)
        -- Blizzard_SharedXML/Shared/Scroll/ScrollBoxView.lua (SetPanExtent, SetMaxPanExtent), ScrollBoxLinearView.lua (GetPanExtent;
        -- ScrollBoxLinearViewMixin and CreateScrollBoxLinearView for a ScrollBox with no data provider) and ScrollBoxTreeView.lua
        -- (ScrollBoxListTreeListViewMixin:Init(indent, top, bottom, left, right, spacing), SetElementIndent, GetElementIndent, indent 10).
        function View:SetPanExtent(panExtent) self.panExtent = panExtent end
        function View:SetMaxPanExtent(maxPanExtent) self.maxPanExtent = maxPanExtent end
        function View:GetPanExtent() return self.panExtent or 0 end
        local Tree = fromMixins(View)
        function Tree:SetElementIndent(indent) self.indent = indent end
        function Tree:GetElementIndent() return self.indent end
        function Tree:SetElementIndentCalculator(fn) self.elementIndentCalculator = fn end
        defs.CreateScrollBoxListTreeListView = function(indent, top, bottom, left, right, spacing)
            local v = fromMixins(Tree)
            v:SetPadding(top, bottom, left, right, spacing)
            v:SetElementIndent(indent or 10)
            return v
        end
        -- ScrollBoxGridView.lua (ScrollBoxListGridViewMixin:Init(stride, top, bottom, left, right, horizontalSpacing, verticalSpacing),
        -- SetStride, GetStride, SetStrideExtent (a number above 0 or nil, else an error), GetStrideExtent, SetGridLayoutDirection) and
        -- ScrollBoxBiaxalView (GetHorizontalSpacing, GetVerticalSpacing). The width-based stride needs a drawn scroll target, so
        -- GetStride answers the stride set (unmeasured, chosen, gap W6). Nothing is laid out.
        local Grid = fromMixins(View)
        function Grid:SetStride(stride) self.stride = stride end
        function Grid:GetStride() return self.stride end
        function Grid:SetStrideExtent(extent)
            if extent ~= nil then
                if type(extent) ~= "number" then error("SetStrideExtent expected a numeric extent or nil.") end
                if extent <= 0 then error("SetStrideExtent expected extent > 0.") end
            end
            self.strideExtent = extent
        end
        function Grid:GetStrideExtent() return self.strideExtent end
        function Grid:GetHorizontalSpacing() return self.horizontalSpacing or 0 end
        function Grid:GetVerticalSpacing() return self.verticalSpacing or 0 end
        function Grid:SetGridLayoutDirection(direction) self.direction = direction end
        function Grid:GetGridLayoutDirection() return self.direction end
        defs.ScrollBoxListGridViewMixin = Grid
        defs.CreateScrollBoxListGridView = function(stride, top, bottom, left, right, horizontalSpacing, verticalSpacing)
            local v = fromMixins(Grid)
            v:SetPadding(top, bottom, left, right, horizontalSpacing)
            v.horizontalSpacing, v.verticalSpacing = horizontalSpacing, verticalSpacing
            v:SetStride(stride or 1)
            return v
        end
        defs.CreateScrollBoxLinearView = function(top, bottom, left, right, spacing)
            local v = fromMixins(View)
            v:SetPadding(top, bottom, left, right, spacing)
            return v
        end
        -- The census template lost the EditBox that ScrollingEditBoxTemplate makes inside its ScrollBox
        -- (Blizzard_SharedXML/Shared/Scroll/ScrollTemplates.xml:21-44: an EventEditBox, parentKey EditBox, multiLine, scrollable).
        local base = env.st and env.st.frames and env.st.frames.templates8
        local seb = base and base.ScrollingEditBoxTemplate
        if seb then
            local def = copyTable(seb)
            local box = def.children and def.children[1]
            if box and box.parentKey == "ScrollBox" and not box.children then
                box.children = { { type = "EditBox", parentKey = "EditBox", keyValues = { { "scrollable", "true", "boolean" } } } }
                env.templates9 = env.templates9 or {}
                env.templates9.ScrollingEditBoxTemplate = def
            end
        end

        ------------------------------------------------------------ ItemButton (fix/l9-idle2)
        -- Blizzard_ItemButton/Shared/ItemButtonTemplate.xml (forever 1.60.1): the intrinsic <Button name="ItemButton"> makes the
        -- regions an item button's code reads: icon (Texture parentKey "icon"), Count, Stock, searchOverlay, ItemContextOverlay,
        -- IconBorder, IconOverlay and IconOverlay2. The census frame type has none of them, so BaganatorRetailBagSlotButtonMixin's
        -- self.icon:SetAlpha(1) read nil. H.stubFrame applies this template to every frame made with the type "ItemButton".
        env.templates9 = env.templates9 or {}
        -- Measured (gap W11, Era 1.15.9.71313 and Forever 1.60.1.71309): the Mask is on Forever only, and the regions end with
        -- NormalTexture, PushedTexture and HighlightTexture; a plain Button has no regions and no children, a plain EditBox has its
        -- font string and then its caret texture (the order the fake already kept).
        env.templates9.ItemButton = { name = "ItemButton", type = "Button", children = {
            { type = "MaskTexture", parentKey = "Mask" },
            { type = "Texture", name = "$parentIconTexture", parentKey = "icon" },
            { type = "FontString", name = "$parentCount", parentKey = "Count", hidden = true, inherits = "NumberFontNormal" },
            { type = "FontString", name = "$parentStock", parentKey = "Stock", hidden = true, inherits = "NumberFontNormalYellow" },
            { type = "Texture", name = "$parentSearchOverlay", parentKey = "searchOverlay", hidden = true },
            { type = "Texture", parentKey = "ItemContextOverlay", hidden = true },
            { type = "Texture", parentKey = "IconBorder", hidden = true },
            { type = "Texture", parentKey = "IconOverlay", hidden = true },
            { type = "Texture", parentKey = "IconOverlay2", hidden = true },
            { type = "Texture", parentKey = "NormalTexture" },
            { type = "Texture", parentKey = "PushedTexture" },
            { type = "Texture", parentKey = "HighlightTexture" },
        } }
        if era then table.remove(env.templates9.ItemButton.children, 1) end

        ------------------------------------------------------------ ChatFrame hash tables
        -- Blizzard_ChatFrameBase/Shared/SlashCommandsRegistry.lua makes hash_SlashCmdList, hash_EmoteTokenList and hash_ChatTypeInfoList
        -- empty; ChatFrameUtil.lua ImportAllListsToHash fills hash_ChatTypeInfoList with the upper-cased text of each SLASH_<key><n>
        -- of every ChatTypeInfo type and slash command (tag -> key), and ImportEmoteTokensToHash maps the upper-cased EMOTE<i>_CMD<j> to
        -- EMOTE<i>_TOKEN up to MAXEMOTEINDEX (forever 1.60.1, classic_era 1.15.9). The census has the strings but not these tables; the
        -- harness calls this after the strings are in (H.level8). OPie reads hash_ChatTypeInfoList at load. The slash commands an
        -- addon registers later are not added: the game imports them when the chat edit box parses a line.
        env.after9 = function()
            local g = _G
            if rawget(g, "hash_SlashCmdList") == nil then rawset(g, "hash_SlashCmdList", {}) end
            if rawget(g, "hash_ChatTypeInfoList") == nil then
                local hash = {}
                for name, value in pairs(g) do
                    if type(name) == "string" and type(value) == "string" then
                        local key = name:match("^SLASH_(.+)%d+$")
                        if key then hash[value:upper()] = key end
                    end
                end
                rawset(g, "hash_ChatTypeInfoList", hash)
            end
            if rawget(g, "hash_EmoteTokenList") == nil then
                local hash = {}
                for i = 1, tonumber(rawget(g, "MAXEMOTEINDEX")) or 0 do
                    local token = rawget(g, "EMOTE" .. i .. "_TOKEN")
                    local j = 1
                    local cmd = rawget(g, "EMOTE" .. i .. "_CMD" .. j)
                    while token and cmd do
                        hash[cmd:upper()] = token
                        j = j + 1
                        cmd = rawget(g, "EMOTE" .. i .. "_CMD" .. j)
                    end
                end
                rawset(g, "hash_EmoteTokenList", hash)
            end
        end

        ------------------------------------------------------------ NineSlicePanelMixin (fix/l9-idle2)
        -- Blizzard_SharedXML/NineSlice.lua (forever 1.60.1; classic_era 1.15.9 alike): NineSlicePanelMixin:OnLoad applies the layout
        -- named by self.layoutType (or the parent's) with NineSliceUtil.ApplyLayout, which makes one texture per piece, in the order
        -- TopLeftCorner, TopRightCorner, BottomLeftCorner, BottomRightCorner, TopEdge, BottomEdge, LeftEdge, RightEdge, Center, and keeps
        -- each as container[pieceName]. The layouts table is Lua the fake does not run, so the layouts CTProbe measured (gap W10, Era
        -- 1.15.9.71313 and Forever 1.60.1.71309: 8 pieces, no Center, for the names below, 9 for the others, never a child frame) are
        -- listed by name and any other name is nine pieces (chosen, gap W10). A panel with no layout type makes none. Baganator's classic skin
        -- tests frame.NineSlice:GetRegions() == nil to tell a classic frame from a retail one.
        local PIECES = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner", "TopEdge", "BottomEdge",
            "LeftEdge", "RightEdge", "Center" }
        local NO_CENTER = era and { ButtonFrameTemplateNoPortrait = true, Dialog = true, InsetFrameTemplate = true, SelectionFrameTemplate = true }
            or { AdventuresMissionComplete = true, BFAMissionAlliance = true, BFAMissionHorde = true, BankTabSettingsMenuLayout = true,
                ButtonFrameTemplateNoPortraitMinimizable = true, CovenantMissionFrame = true, Dialog = true, DragonflightMissionFrame = true,
                GenericMetal = true, InsetFrameTemplate = true, Runeforge = true, SelectionFrameTemplate = true, SimplePanelTemplate = true,
                WoodenNeutralFrameTemplate = true }
        defs["NineSlicePanelMixin.OnLoad"] = function(self)
            local layoutType = self.layoutType
            if layoutType == nil and type(self.GetParent) == "function" then
                local parent = self:GetParent()
                layoutType = type(parent) == "table" and rawget(parent, "layoutType") or nil
            end
            if layoutType == nil then return end
            for _, name in ipairs(PIECES) do
                if rawget(self, name) == nil and not (name == "Center" and NO_CENTER[layoutType]) then
                    rawset(self, name, self:CreateTexture(nil, "BORDER"))
                end
            end
        end
        defs["NineSliceUtil.ApplyLayout"] = function(container, layout)
            if type(container) ~= "table" or type(container.CreateTexture) ~= "function" then return end
            for _, name in ipairs(PIECES) do
                if (type(layout) ~= "table" or layout[name] ~= nil) and rawget(container, name) == nil then
                    rawset(container, name, container:CreateTexture(nil, name == "Center" and "BACKGROUND" or "BORDER"))
                end
            end
        end
        defs["NineSliceUtil.GetNineSlicePiece"] = function(container, pieceName)
            if type(container) ~= "table" then return nil end
            local p = rawget(container, pieceName)
            if p ~= nil then return p end
            local ns = rawget(container, "NineSlice")
            if type(ns) == "table" then return rawget(ns, pieceName) end
            return nil
        end
        defs["ProxyUtil.CreateProxyDirectory"] = function()
            local dir = setmetatable({}, { __mode = "k" })
            return dir
        end
        defs["ProxyUtil.CreateProxy"] = function(directory, target, proxyMixin)
            local proxy = setmetatable({}, proxyMixin)
            if type(directory) == "table" then directory[proxy] = target end
            return proxy
        end
        defs["ProxyConvertableMixin.Init"] = function(self, proxy, dir)
            self.proxy = proxy
            if type(dir) == "table" and proxy ~= nil then dir[proxy] = self end
            self._proxyTags = self._proxyTags or {}
            return self._proxyTags
        end
        defs["ProxyConvertablePrivateMixin.Init"] = defs["ProxyConvertableMixin.Init"]
        defs["ProxyConvertableMixin.ToProxy"] = function(self)
            return self.proxy
        end
        defs["ProxyUtil.CreateProxyMixin"] = function(directory, targetMixin, funcs)
            local proxyMixin = {}
            for _, fnName in ipairs(funcs or {}) do
                local fn = type(targetMixin) == "table" and targetMixin[fnName]
                proxyMixin[fnName] = function(self, ...)
                    local target = directory and directory[self]
                    if target and type(fn) == "function" then return fn(target, ...) end
                end
            end
            return proxyMixin
        end
        defs["CreateFrameFactory"] = function()
            return {
                Create = function(_, parent, frameTemplate, resetter)
                    local f = _G.CreateFrame("Frame", nil, parent, frameTemplate)
                    return f, true
                end,
                Release = function() end,
                ReleaseAll = function() end,
            }
        end
        defs["SecureTypes.CreateSecureNumber"] = function(initial)
            local val = tonumber(initial) or 0
            return {
                GetValue = function() return val end,
                SetValue = function(_, v) val = tonumber(v) or 0 end,
                Add = function(_, v) val = val + (tonumber(v) or 0) end,
                Equals = function(_, v) return val == v end,
            }
        end
        defs["SecureTypes.CreateSecureArray"] = function()
            return {}
        end
        defs["ColorManager.GetFormattedStringForItemQuality"] = function(text, quality)
            return tostring(text or "")
        end

        ------------------------------------------------------------ ScrollFrameTemplate
        -- Blizzard_SharedXML/SecureUIPanelTemplates.lua ScrollFrame_OnLoad and Shared/Scroll/ScrollUtil.lua
        -- InitScrollFrameWithScrollBar (forever 1.60.1): the template's OnLoad makes the ScrollBar and the frame gets GetPanExtent and
        -- SetPanExtent (30 at first). Leatrix_Maps calls scrollFrame:SetPanExtent(rowHeight). Nothing is laid out.
        defs["ScrollUtil.InitScrollFrameWithScrollBar"] = function(scrollFrame, scrollBar)
            scrollFrame.scrollBar = scrollBar
            scrollFrame.GetPanExtent = function(self) return self.panExtent end
            scrollFrame.SetPanExtent = function(self, panExtent) self.panExtent = panExtent end
            scrollFrame:SetPanExtent(30)
        end
        defs.ScrollFrame_OnLoad = function(self)
            if self.noScrollBar then return end
            local bar = _G.CreateFrame("EventFrame", nil, self, self.scrollBarTemplate or _G.SCROLL_FRAME_SCROLL_BAR_TEMPLATE)
            self.ScrollBar = bar
            _G.ScrollUtil.InitScrollFrameWithScrollBar(self, bar)
        end

        ------------------------------------------------------------ BackdropTemplateMixin
        -- Blizzard_SharedXML/Backdrop.lua. The nine-slice pieces are not made (nothing is drawn): the info and the two colors are kept,
        -- with the same answers as the source gives for a frame whose backdrop was applied (colors 1, 1, 1, 1; edge size 39 by default).
        local BD = {}
        local function hasInfo(info) return type(info) == "table" and (info.edgeFile or info.bgFile) end
        function BD:OnBackdropLoaded()
            if self.backdropInfo then
                if not hasInfo(self.backdropInfo) then self.backdropInfo = nil; return end
                self:ApplyBackdrop()
                local r, g, b = 1, 1, 1
                if self.backdropColor then r, g, b = self.backdropColor:GetRGB() end
                self:SetBackdropColor(r, g, b, self.backdropColorAlpha or 1)
                r, g, b = 1, 1, 1
                if self.backdropBorderColor then r, g, b = self.backdropBorderColor:GetRGB() end
                self:SetBackdropBorderColor(r, g, b, self.backdropBorderColorAlpha or 1)
            end
        end
        function BD:GetEdgeSize()
            local size = self.backdropInfo.edgeSize
            return size and size > 0 and size or 39
        end
        function BD:HasBackdropInfo(info) return self.backdropInfo == info end
        function BD:ClearBackdrop() self.backdropInfo, self.ctBackdropColor, self.ctBackdropBorderColor = nil, nil, nil end
        function BD:ApplyBackdrop()
            self.ctBackdropColor, self.ctBackdropBorderColor = { 1, 1, 1, 1 }, { 1, 1, 1, 1 }
            if type(self.CreateTexture) == "function" and type(self.backdropInfo) == "table" then
                if self.backdropInfo.bgFile and not rawget(self, "Center") then
                    self.Center = self:CreateTexture(nil, "BACKGROUND")
                end
                if self.backdropInfo.edgeFile then
                    for _, piece in ipairs(PIECES) do
                        if piece ~= "Center" and not rawget(self, piece) then
                            self[piece] = self:CreateTexture(nil, "BORDER")
                        end
                    end
                end
            end
        end
        function BD:SetBackdrop(info)
            if info then
                if self:HasBackdropInfo(info) then return end
                if not hasInfo(info) then self:ClearBackdrop(); return end
                self.backdropInfo = info
                self:ApplyBackdrop()
            else
                self:ClearBackdrop()
            end
        end
        function BD:GetBackdrop()
            local info = self.backdropInfo
            if not info then return nil end
            info = copyTable(info)
            info.bgFile = info.bgFile or ""
            info.edgeFile = info.edgeFile or ""
            if info.tile == nil then info.tile = false end
            if info.tileSize == nil then info.tileSize = 0 end
            if info.tileEdge == nil then info.tileEdge = true end
            info.edgeSize = info.edgeSize or self:GetEdgeSize()
            info.insets = info.insets or {}
            for _, side in ipairs({ "left", "right", "top", "bottom" }) do info.insets[side] = info.insets[side] or 0 end
            return info
        end
        function BD:SetBackdropColor(r, g, b, a) if self.backdropInfo then self.ctBackdropColor = { r, g, b, a or 1 } end end
        function BD:GetBackdropColor()
            local c = self.backdropInfo and self.ctBackdropColor
            if c then return unpack(c, 1, 4) end
        end
        function BD:SetBackdropBorderColor(r, g, b, a) if self.backdropInfo then self.ctBackdropBorderColor = { r, g, b, a or 1 } end end
        function BD:GetBackdropBorderColor()
            local c = self.backdropInfo and self.ctBackdropBorderColor
            if c then return unpack(c, 1, 4) end
        end
        defs.BackdropTemplateMixin = BD

        ------------------------------------------------------------ Menu and MenuUtil
        -- Blizzard_Menu/MenuUtil.lua (CreateRootMenuDescription, CreateContextMenu, the Create* inserters, GetElementText, SetElementText,
        -- TraverseMenu, GetSelections) and Blizzard_Menu/Menu.lua (Menu.CreateRootMenuDescription, PopulateDescription, ModifyMenu).
        -- A description records its elements and nothing opens or draws; a method this file does not model answers nothing.
        local Desc = {}
        Desc.__index = function(t, k)
            if Desc[k] ~= nil then return Desc[k] end
            if type(k) == "string" and k:match("^%u") then return noop end
        end
        local function newDesc(kind, text, fields)
            local d = setmetatable({ kind = kind, text = text, elements = {}, initializers = {} }, Desc)
            for k, v in pairs(fields or {}) do d[k] = v end
            return d
        end
        function Desc:Insert(child) self.elements[#self.elements + 1] = child; return child end
        function Desc:EnumerateElementDescriptions() return ipairs(self.elements) end
        function Desc:AddInitializer(fn) self.initializers[#self.initializers + 1] = fn end
        function Desc:IsSelected() return type(self.isSelected) == "function" and self.isSelected(self.data) and true or false end
        local inserters = {
            CreateTitle = function(text) return newDesc("title", text) end,
            CreateButton = function(text, callback, data) return newDesc("button", text, { callback = callback, data = data }) end,
            CreateCheckbox = function(text, isSelected, setSelected, data) return newDesc("checkbox", text, { isSelected = isSelected, setSelected = setSelected, data = data }) end,
            CreateRadio = function(text, isSelected, setSelected, data) return newDesc("radio", text, { isSelected = isSelected, setSelected = setSelected, data = data }) end,
            CreateHighlightRadio = function(text, isSelected, setSelected, data) return newDesc("radio", text, { isSelected = isSelected, setSelected = setSelected, data = data }) end,
            CreateColorSwatch = function(text, callback, colorInfo) return newDesc("colorSwatch", text, { callback = callback, colorInfo = colorInfo }) end,
            CreateDivider = function() return newDesc("divider") end,
            CreateSpacer = function() return newDesc("spacer") end,
            CreateFrame = function() return newDesc("frame") end,
            CreateTemplate = function(template) return newDesc("template", nil, { template = template }) end,
        }
        for key, make in pairs(inserters) do
            Desc[key] = function(self, ...) return self:Insert(make(...)) end
        end
        local modifiers = {} -- Menu.ModifyMenu callbacks by tag
        local function populate(generator, owner, description, ...)
            local ok, err = pcall(generator, owner, description, ...)
            if not ok then soft(err) end
            local tag = description.tag
            if tag and modifiers[tag] then
                for _, callback in ipairs(modifiers[tag]) do
                    local cok, cerr = pcall(callback, owner, description)
                    if not cok then soft(cerr) end
                end
            end
        end
        defs["Menu.CreateRootMenuDescription"] = function(menuMixin) return newDesc("root", nil, { menuMixin = menuMixin }) end
        defs["Menu.CreateMenuElementDescription"] = function() return newDesc("element") end
        defs["Menu.PopulateDescription"] = populate
        defs["Menu.ModifyMenu"] = function(tag, callback)
            modifiers[tag] = modifiers[tag] or {}
            table.insert(modifiers[tag], callback)
        end
        defs["MenuUtil.CreateRootMenuDescription"] = function(menuMixin) return newDesc("root", nil, { menuMixin = menuMixin }) end
        for key, make in pairs(inserters) do defs["MenuUtil." .. key] = make end
        defs["MenuUtil.SetElementText"] = function(description, text) description.text = text end
        defs["MenuUtil.GetElementText"] = function(description) return description.text end
        -- Returns a handle holding the description, where the game returns the open menu frame (unmeasured, chosen, gap W15).
        defs["MenuUtil.CreateContextMenu"] = function(ownerRegion, generator, ...)
            local description = newDesc("root")
            populate(generator, ownerRegion, description, ...)
            return { description = description, owner = ownerRegion }
        end
        local function traverse(description, op, condition)
            if condition == nil or condition(description) then
                if op(description) then return true end
            end
            for _, child in description:EnumerateElementDescriptions() do
                if traverse(child, op, condition) then return true end
            end
            return false
        end
        defs["MenuUtil.TraverseMenu"] = function(description, op, condition)
            for _, child in description:EnumerateElementDescriptions() do
                if traverse(child, op, condition) then return true end
            end
            return false
        end
        defs["MenuUtil.GetSelections"] = function(description, condition)
            local out = {}
            local function visit(d)
                if (condition == nil or condition(d)) and d:IsSelected() then out[#out + 1] = d end
                for _, child in d:EnumerateElementDescriptions() do visit(child) end
            end
            for _, child in description:EnumerateElementDescriptions() do visit(child) end
            return out
        end

        ------------------------------------------------------------ AnchorUtil
        -- Blizzard_SharedXMLBase/AnchorUtil.lua (AnchorMixin, CreateAnchor, GridLayoutMixin, AnchorUtil.*), era and forever.
        local AM = {}
        function AM:Init(point, relativeTo, relativePoint, x, y) self:Set(point, relativeTo, relativePoint, x, y) end
        function AM:Set(point, relativeTo, relativePoint, x, y)
            self.point, self.relativeTo, self.relativePoint, self.x, self.y = point, relativeTo, relativePoint, x, y
        end
        function AM:SetRelativeTo(relativeTo) self.relativeTo = relativeTo end
        function AM:SetOffsets(x, y) self.x, self.y = x, y end
        function AM:SetFromPoint(region, pointIndex) self:Set(region:GetPoint(pointIndex)) end
        function AM:Get() return self.point or "TOPLEFT", self.relativeTo, self.relativePoint or "TOPLEFT", self.x or 0, self.y or 0 end
        function AM:GetRelativeTo() return self.relativeTo end
        function AM:SetPoint(region, clearAllPoints)
            if clearAllPoints then region:ClearAllPoints() end
            region:SetPoint(self:Get())
        end
        function AM:SetPointWithExtraOffset(region, clearAllPoints, extraOffsetX, extraOffsetY)
            if clearAllPoints then region:ClearAllPoints() end
            local point, relativeTo, relativePoint, x, y = self:Get()
            region:SetPoint(point, relativeTo, relativePoint, x + extraOffsetX, y + extraOffsetY)
        end
        local function createAnchor(point, relativeTo, relativePoint, x, y)
            return createInit(AM, point, relativeTo, relativePoint or point, x or 0, y or 0)
        end
        local GLM = {}
        GLM.Direction = {
            TopLeftToBottomRight = { x = 1, y = -1, point = "TOPLEFT", relativePoint = "TOPRIGHT" },
            TopRightToBottomLeft = { x = -1, y = -1, point = "TOPRIGHT", relativePoint = "TOPLEFT" },
            BottomLeftToTopRight = { x = 1, y = -1, point = "BOTTOMLEFT", relativePoint = "BOTTOMRIGHT" },
            BottomRightToTopLeft = { x = -1, y = 1, point = "BOTTOMRIGHT", relativePoint = "BOTTOMLEFT" },
            TopLeftToBottomRightVertical = { x = 1, y = -1, isVertical = true, point = "TOPLEFT", relativePoint = "TOPRIGHT" },
            TopRightToBottomLeftVertical = { x = -1, y = -1, isVertical = true, point = "TOPRIGHT", relativePoint = "TOPLEFT" },
            BottomLeftToTopRightVertical = { x = 1, y = 1, isVertical = true, point = "BOTTOMLEFT", relativePoint = "BOTTOMRIGHT" },
            BottomRightToTopLeftVertical = { x = -1, y = 1, isVertical = true, point = "BOTTOMRIGHT", relativePoint = "BOTTOMLEFT" },
            LeftToRight = { x = 1, y = 0, point = "LEFT", relativePoint = "RIGHT" },
            RightToLeft = { x = -1, y = 0, point = "RIGHT", relativePoint = "LEFT" },
            TopToBottom = { x = 0, y = 1, isVertical = true, point = "TOP", relativePoint = "BOTTOM" },
            BottomToTop = { x = 0, y = -1, isVertical = true, point = "BOTTOM", relativePoint = "TOP" },
        }
        function GLM:Init(direction, stride, paddingX, paddingY, horizontalSpacing, verticalSpacing)
            self.direction = direction or GLM.Direction.TopLeftToBottomRight
            self.stride, self.paddingX, self.paddingY = stride or 1, paddingX or 0, paddingY or 0
            self.horizontalSpacing, self.verticalSpacing = horizontalSpacing, verticalSpacing
        end
        function GLM:SetCustomOffsetFunction(fn) self.customOffsetFunction = fn end
        function GLM:GetCustomOffset(row, col)
            if self.customOffsetFunction then return self.customOffsetFunction(row, col) end
            return 0, 0
        end
        defs.AnchorMixin, defs.GridLayoutMixin, defs.CreateAnchor = AM, GLM, createAnchor
        defs["AnchorUtil.CreateAnchor"] = createAnchor
        defs["AnchorUtil.CreateGridLayout"] = function(...) return createInit(GLM, ...) end
        defs["AnchorUtil.CreateAnchorFromPoint"] = function(region, pointIndex)
            local anchor = createAnchor()
            anchor:SetFromPoint(region, pointIndex)
            return anchor
        end
        defs["AnchorUtil.GridLayout"] = function(frames, initialAnchor, layout)
            if #frames <= 0 then return end
            local width = layout.horizontalSpacing or frames[1]:GetWidth()
            local height = layout.verticalSpacing or frames[1]:GetHeight()
            local direction = layout.direction
            for i, frame in ipairs(frames) do
                local row = floor((i - 1) / layout.stride) + 1
                local col = (i - 1) % layout.stride + 1
                if direction.isVertical then row, col = col, row end
                local customX, customY = layout:GetCustomOffset(row, col)
                local x = (col - 1) * (width + layout.paddingX) * direction.x + customX
                local y = (row - 1) * (height + layout.paddingY) * direction.y + customY
                initialAnchor:SetPointWithExtraOffset(frame, true, x, y)
            end
        end
        defs["AnchorUtil.ChainLayout"] = function(frames, initialAnchor, layout, resetAnchorOffsetsAfterInitialAnchor)
            local anchor = createAnchor(initialAnchor:Get())
            for _, frame in ipairs(frames) do
                anchor:SetPoint(frame)
                local _, _, _, x, y = anchor:Get()
                if resetAnchorOffsetsAfterInitialAnchor then x, y = 0, 0 end
                if layout then x = layout.horizontalSpacing or x; y = layout.verticalSpacing or y end
                local direction = (layout and layout.direction) or GLM.Direction.LeftToRight
                anchor:Set(direction.point, frame, direction.relativePoint, x, y)
            end
        end

        ------------------------------------------------------------ Spell
        -- Blizzard_ObjectAPI/Classic/Spell.lua (era) and Mainline/Spell.lua (forever): Spell:CreateFromSpellID and SpellMixin. Spell data is
        -- always cached offline, so ContinueOnSpellLoad calls back at once, as it does for cached data. The name comes from the
        -- harvested spells (C_Spell.GetSpellName, or GetSpellInfo where the client has no C_Spell.GetSpellName).
        local SM = {}
        function SM:SetSpellID(spellID) self:Clear(); self.spellID = spellID end
        function SM:GetSpellID() return self.spellID end
        function SM:Clear() self.spellID = nil end
        function SM:IsSpellEmpty()
            local id = self:GetSpellID()
            local exists = _G.C_Spell and _G.C_Spell.DoesSpellExist
            return not id or not (type(exists) == "function" and exists(id))
        end
        function SM:IsSpellDataCached() return true end
        function SM:GetSpellName()
            local id = self:GetSpellID()
            local c = _G.C_Spell
            if type(c) == "table" and type(c.GetSpellName) == "function" then return (c.GetSpellName(id)) end
            if type(_G.GetSpellInfo) == "function" then return (_G.GetSpellInfo(id)) end
        end
        -- fix/final-regress: the rest of SpellMixin (Blizzard_ObjectAPI Mainline/Spell.lua, Classic/Spell.lua): each reads the spell's data
        -- through C_Spell, or the global function on a client without it; nil where the client has neither.
        local function spellData(self, cname, gname)
            local id = self:GetSpellID()
            local c = _G.C_Spell
            if type(c) == "table" and type(c[cname]) == "function" then return (c[cname](id)) end
            if type(_G[gname]) == "function" then return (_G[gname](id)) end
        end
        function SM:GetSpellTexture() return spellData(self, "GetSpellTexture", "GetSpellTexture") end
        function SM:GetSpellSubtext() return spellData(self, "GetSpellSubtext", "GetSpellSubtext") end
        function SM:GetSpellDescription() return spellData(self, "GetSpellDescription", "GetSpellDescription") end
        function SM:IsDataEvictable() return true end
        function SM:IsRecordDataCached() return self:IsSpellDataCached() end
        function SM:ContinueWithCancelOnRecordLoad(callback) return self:ContinueWithCancelOnSpellLoad(callback) end
        function SM:ContinueOnSpellLoad(callback)
            if type(callback) ~= "function" or self:IsSpellEmpty() then error("Usage: NonEmptySpell:ContinueOnLoad(callbackFunction)", 2) end
            callback()
        end
        function SM:ContinueWithCancelOnSpellLoad(callback)
            if type(callback) ~= "function" or self:IsSpellEmpty() then error("Usage: NonEmptySpell:ContinueWithCancelOnSpellLoad(callbackFunction)", 2) end
            callback()
            return noop
        end
        defs.SpellMixin = SM
        defs["Spell.CreateFromSpellID"] = function(_, spellID)
            local spell = fromMixins(SM)
            spell:SetSpellID(spellID)
            return spell
        end

        ------------------------------------------------------------ Blizzard Lua helpers (feat/l9-helpers)
        -- Small ports of the helpers addons call most. Nothing is drawn: a frame method this block calls is skipped when the frame lacks it.
        -- getglobal, setglobal: Blizzard_Deprecated/Shared/Deprecated_12_1_0.lua (_G[var] and _G[var] = val; the wiki lists both as Lua 5.0 era aliases).
        defs.getglobal = function(var) return _G[var] end
        defs.setglobal = function(var, value) _G[var] = value end

        -- FauxScrollFrame_*: Blizzard_SharedXML/SecureScrollTemplates.lua (era and forever, deprecated). The child frames are looked up as the
        -- source does, by the frame's name (FooScrollBar, FooScrollChildFrame, FooScrollBarScrollUpButton); a missing child is skipped.
        local function fauxChildren(frame)
            local name = call(frame, "GetName")
            local bar = (name and _G[name .. "ScrollBar"]) or (type(frame) == "table" and rawget(frame, "ScrollBar")) or nil
            local barName = call(bar, "GetName")
            return bar, name and _G[name .. "ScrollChildFrame"] or nil,
                barName and _G[barName .. "ScrollUpButton"] or nil, barName and _G[barName .. "ScrollDownButton"] or nil
        end
        defs.FauxScrollFrame_GetChildFrames = fauxChildren
        defs.FauxScrollFrame_Update = function(frame, numItems, numToDisplay, buttonHeight, button, smallWidth, bigWidth, highlightFrame,
                smallHighlightWidth, bigHighlightWidth, alwaysShowScrollBar)
            if type(frame) == "table" and frame.offset == nil then frame.offset = 0 end
            local bar, child, up, down = fauxChildren(frame)
            local showScrollBar
            if numItems > numToDisplay or alwaysShowScrollBar then
                call(frame, "Show"); showScrollBar = 1
            else
                call(bar, "SetValue", 0); call(frame, "Hide")
            end
            if call(frame, "IsShown") == true then
                local frameHeight, childHeight = 0, 0
                if numItems > 0 then
                    frameHeight = math.max((numItems - numToDisplay) * buttonHeight, 0)
                    childHeight = numItems * buttonHeight
                    call(child, "Show")
                else
                    call(child, "Hide")
                end
                call(bar, "SetMinMaxValues", 0, math.max((numItems - numToDisplay) * buttonHeight, 0))
                call(bar, "SetValueStep", buttonHeight)
                call(bar, "SetStepsPerPage", numToDisplay - 1)
                call(child, "SetHeight", childHeight)
                local value = call(bar, "GetValue")
                if type(value) ~= "number" then value = 0 end
                call(up, value == 0 and "Disable" or "Enable")
                call(down, (value - frameHeight) == 0 and "Disable" or "Enable")
                if highlightFrame then call(highlightFrame, "SetWidth", smallHighlightWidth) end
                if button then for i = 1, numToDisplay do call(_G[button .. i], "SetWidth", smallWidth) end end
            else
                if highlightFrame then call(highlightFrame, "SetWidth", bigHighlightWidth) end
                if button then for i = 1, numToDisplay do call(_G[button .. i], "SetWidth", bigWidth) end end
            end
            return showScrollBar
        end
        defs.FauxScrollFrame_OnVerticalScroll = function(self, value, itemHeight, updateFunction)
            call((fauxChildren(self)), "SetValue", value)
            self.offset = math.floor((value / itemHeight) + 0.5)
            if updateFunction then updateFunction(self) end
        end
        defs.FauxScrollFrame_GetOffset = function(frame) return frame.offset or 0 end
        defs.FauxScrollFrame_SetOffset = function(frame, offset) frame.offset = offset end

        -- MouseIsOver (era): region:IsMouseOver(top, bottom, left, right). The mouse is never over a region offline, so an unmodeled
        -- IsMouseOver answers false (unmeasured, chosen, gap W17).
        defs.MouseIsOver = function(region, topOffset, bottomOffset, leftOffset, rightOffset)
            return call(region, "IsMouseOver", topOffset, bottomOffset, leftOffset, rightOffset) == true
        end
        -- CloseSpecialWindows: Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua (hides each shown frame named in UISpecialFrames).
        defs.CloseSpecialWindows = function()
            local found
            for _, value in pairs(_G.UISpecialFrames or {}) do
                local frame = _G[value]
                if frame and call(frame, "IsShown") == true then call(frame, "Hide"); found = 1 end
            end
            return found
        end
        -- ChatEdit_InsertLink = ChatFrameUtil.InsertLink (Blizzard_DeprecatedChatInfo/Deprecated_ChatFrame.lua): no text or no active
        -- chat edit box answers false; an idle character has none.
        defs.ChatEdit_InsertLink = function(text)
            if not text then return false end
            local getActive = _G.ChatEdit_GetActiveWindow
            local active = type(getActive) == "function" and getActive() or nil
            if type(active) == "table" and type(active.Insert) == "function" then active:Insert(text); return true end
            return false
        end

        -- UIDropDownMenu_*: Blizzard_SharedXML/Mainline/UIDropDownMenu.lua (Initialize, CreateInfo, AddButton, SetText, GetText, SetWidth,
        -- SetSelectedValue, GetSelectedValue, EnableDropDown, DisableDropDown) in a no-draw form. The buttons AddButton adds are recorded in
        -- the list frame.dropDownButtons[level] of the menu being initialized (unmeasured, chosen, gap W15: the game fills DropDownList<level>).
        local DD_PADDING = 25 -- UIDROPDOWNMENU_DEFAULT_WIDTH_PADDING
        local function ddChild(frame, key)
            local name = call(frame, "GetName")
            return (name and _G[name .. key]) or (type(frame) == "table" and rawget(frame, key)) or nil
        end
        local function ddRefresh(frame, useValue, dropdownLevel)
            local lvl = dropdownLevel or 1
            for _, info in ipairs((frame.dropDownButtons or {})[lvl] or {}) do
                if (frame.selectedValue ~= nil and info.value == frame.selectedValue)
                    or (frame.selectedName ~= nil and info.text == frame.selectedName)
                    or (frame.selectedID and info.ctIndex == frame.selectedID) then
                    defs.UIDropDownMenu_SetText(frame, useValue and info.value or info.text)
                    return
                end
            end
        end
        defs.UIDropDownMenu_Refresh = ddRefresh
        defs.UIDropDownMenu_CreateInfo = function() return {} end
        defs.UIDropDownMenu_Initialize = function(frame, initFunction, displayMode, level, menuList)
            frame.menuList = menuList
            frame.displayMode = displayMode
            frame.dropDownButtons = {}
            _G.UIDROPDOWNMENU_INIT_MENU = frame
            if initFunction then
                frame.initialize = initFunction
                initFunction(frame, level, frame.menuList)
            end
        end
        defs.UIDropDownMenu_AddButton = function(info, level)
            level = level or 1
            local menu = _G.UIDROPDOWNMENU_INIT_MENU
            if type(menu) ~= "table" then return end
            menu.dropDownButtons = menu.dropDownButtons or {}
            local list = menu.dropDownButtons[level] or {}
            menu.dropDownButtons[level] = list
            local copy = {}
            for k, v in pairs(info or {}) do copy[k] = v end
            copy.ctIndex = #list + 1
            list[#list + 1] = copy
            -- Measured (gap W15, Era 1.15.9.71313 and Forever 1.60.1.71309): the game fills DropDownList<level>: numButtons and the text
            -- of DropDownList<level>Button<n>, enabled unless the info disables it.
            local listFrame, button = _G["DropDownList" .. level], _G["DropDownList" .. level .. "Button" .. #list] -- a census frame is made on demand
            if type(listFrame) == "table" then listFrame.numButtons = #list end
            if type(button) == "table" then
                button.value = copy.value
                button.arg1 = copy.arg1
                button.arg2 = copy.arg2
                button.checked = type(copy.checked) == "function" and copy.checked(button) or copy.checked
                call(button, "SetText", info and info.text)
                call(button, info and info.disabled and "Disable" or "Enable")
                call(button, "SetScript", "OnClick", function(self)
                    if type(copy.func) == "function" then
                        copy.func(self, copy.arg1, copy.arg2, self.checked)
                    end
                    if not copy.keepShownOnClick and defs.CloseDropDownMenus then
                        defs.CloseDropDownMenus()
                    end
                end)
            end
        end
        defs.UIDropDownMenu_SetText = function(frame, text)
            local child = ddChild(frame, "Text")
            if child then call(child, "SetText", text) else frame.dropDownText = text end
        end
        defs.UIDropDownMenu_GetText = function(frame)
            local child = ddChild(frame, "Text")
            if child then return call(child, "GetText") end
            return frame.dropDownText
        end
        defs.UIDropDownMenu_SetWidth = function(frame, width, padding)
            call(ddChild(frame, "Middle"), "SetWidth", width)
            call(frame, "SetWidth", width + (padding or DD_PADDING * 2))
            call(ddChild(frame, "Text"), "SetWidth", padding and width or width - DD_PADDING)
            frame.noResize = 1
        end
        defs.UIDropDownMenu_SetSelectedValue = function(frame, value, useValue)
            frame.selectedName, frame.selectedID, frame.selectedValue = nil, nil, value
            ddRefresh(frame, useValue)
        end
        defs.UIDropDownMenu_SetSelectedName = function(frame, name, useValue)
            frame.selectedName, frame.selectedID, frame.selectedValue = name, nil, nil
            ddRefresh(frame, useValue)
        end
        defs.UIDropDownMenu_SetSelectedID = function(frame, id, useValue)
            frame.selectedID, frame.selectedName, frame.selectedValue = id, nil, nil
            ddRefresh(frame, useValue)
        end
        defs.UIDropDownMenu_GetSelectedValue = function(frame) return frame.selectedValue end
        defs.UIDropDownMenu_GetSelectedName = function(frame) return frame.selectedName end
        defs.UIDropDownMenu_GetSelectedID = function(frame) return frame.selectedID end
        local function ddEnabled(frame, enabled)
            frame.dropDownEnabled = enabled
            call(ddChild(frame, "Button"), enabled and "Enable" or "Disable")
        end
        defs.UIDropDownMenu_EnableDropDown = function(frame) ddEnabled(frame, true) end
        defs.UIDropDownMenu_DisableDropDown = function(frame) ddEnabled(frame, false) end

        -- AuraUtil: Blizzard_FrameXMLUtil/AuraUtil.lua, read from wow-ui-source classic_era (1.15.9.71313, commit 7ad9be4573; with
        -- Classic/AuraUtil.lua) and forever (1.60.1.71309, commit e52e9b10ac; with Mainline/AuraUtil.lua). Both read C_UnitAuras (era has no
        -- UnitAura path). UnpackAuraData, FindAura, FindAuraByName, ForEachAura, ProcessAura, the compare functions and RefreshAuras;
        -- the harness installs only the names a client has (era has no GetUnitAuras, ExpirationAuraCompare, NameAuraCompare ...).
        -- An idle character has no auras, so a loop never calls back.
        local dataProvider -- AuraUtil.SetDataProvider; nil is C_UnitAuras
        local function provider(name)
            local c = dataProvider or _G.C_UnitAuras
            local fn = type(c) == "table" and c[name]
            return type(fn) == "function" and fn or nil
        end
        local function unpackAura(a)
            if not a then return nil end
            return a.name, a.icon, a.applications, a.dispelName, a.duration, a.expirationTime, a.sourceUnit, a.isStealable,
                a.nameplateShowPersonal, a.spellId, a.canApplyAura, a.isBossAura, a.isFromPlayerOrPlayerPet, a.nameplateShowAll,
                a.timeMod, unpack(a.points or {})
        end
        local function auraAt(unit, index, filter)
            local get = provider("GetAuraDataByIndex")
            local a = get and get(unit, index, filter)
            return type(a) == "table" and a or nil
        end
        defs["AuraUtil.SetDataProvider"] = function(p) dataProvider = p end
        defs["AuraUtil.ClearDataProvider"] = function() dataProvider = nil end
        defs["AuraUtil.GetAuraDataByAuraInstanceID"] = function(...)
            local get = provider("GetAuraDataByAuraInstanceID")
            if get then return get(...) end
        end
        defs["AuraUtil.GetUnitAuras"] = function(...) -- forever only
            local get = provider("GetUnitAuras")
            if get then return get(...) end
        end
        defs["AuraUtil.UnpackAuraData"] = unpackAura
        defs["AuraUtil.FindAura"] = function(predicate, unit, filter, arg1, arg2, arg3)
            local index = 1
            while true do
                local packed = { unpackAura(auraAt(unit, index, filter)) }
                if packed[1] == nil then return nil end
                if predicate(arg1, arg2, arg3, unpack(packed)) then return unpack(packed) end
                index = index + 1
            end
        end
        defs["AuraUtil.FindAuraByName"] = function(auraName, unit, filter)
            local get = provider("GetAuraDataBySpellName")
            local a = get and get(unit, auraName, filter)
            return unpackAura(type(a) == "table" and a or nil)
        end
        defs["AuraUtil.ForEachAura"] = function(unit, filter, batchSize, func, usePackedAura)
            if batchSize and batchSize <= 0 then return end
            local slots, bySlot = provider("GetAuraSlots"), provider("GetAuraDataBySlot")
            if slots and bySlot then
                local token
                repeat
                    local out = { slots(unit, filter, batchSize, token) }
                    token = out[1]
                    for i = 2, #out do
                        local a = bySlot(unit, out[i])
                        if type(a) == "table" then
                            local done
                            if usePackedAura then done = func(a) else done = func(unpackAura(a)) end
                            if done then return end
                        end
                    end
                until token == nil
                return
            end
            local index = 1 -- a client with no slot API: walk the aura indexes (unmeasured, chosen, gap U10)
            while true do
                local a = auraAt(unit, index, filter)
                if not a then return end
                local done
                if usePackedAura then done = func(a) else done = func(unpackAura(a)) end
                if done then return end
                index = index + 1
            end
        end
        defs["AuraUtil.CreateFilterString"] = function(...) return table.concat({ ... }, "|") end

        -- The compare functions: a sorted aura list puts the player's own auras first. UnitIsUnit is read when called.
        local function fromPlayer(a) return (a.sourceUnit ~= nil) and _G.UnitIsUnit("player", a.sourceUnit) or false end
        local function sortExpiry(a) if a.expirationTime == nil or a.expirationTime == 0 then return math.huge end return a.expirationTime end
        local function playerFirst(a, b) -- the first three rules of DefaultAuraCompare: nil when they tie
            local af, bf = fromPlayer(a), fromPlayer(b)
            if af ~= bf then return true, af end
            if a.isPriorityAura ~= b.isPriorityAura then return true, a.isPriorityAura end
            if a.canApplyAura ~= b.canApplyAura then return true, a.canApplyAura end
        end
        local function defaultCompare(a, b)
            local decided, answer = playerFirst(a, b)
            if decided then return answer end
            return a.auraInstanceID < b.auraInstanceID
        end
        defs["AuraUtil.DefaultAuraCompare"] = defaultCompare
        defs["AuraUtil.BigDefensiveAuraCompare"] = function(a, b)
            local af, bf = fromPlayer(a), fromPlayer(b)
            if af ~= bf then return not af end -- prefers an aura the player did not cast
            if a.expirationTime ~= b.expirationTime then return a.expirationTime > b.expirationTime end
            return a.auraInstanceID < b.auraInstanceID
        end
        defs["AuraUtil.UnitFrameDebuffComparator"] = function(a, b)
            if a.debuffType ~= b.debuffType then return a.debuffType < b.debuffType end
            return defaultCompare(a, b)
        end
        -- Forever only from here to NameOnlyAuraCompare.
        defs["AuraUtil.ImportantOnlyAuraCompare"] = function(a, b)
            local isImportant = _G.C_Spell and _G.C_Spell.IsSpellImportant
            local ai = a.spellId ~= nil and isImportant(a.spellId)
            local bi = b.spellId ~= nil and isImportant(b.spellId)
            if ai ~= bi then return ai end
            return a.auraInstanceID < b.auraInstanceID
        end
        defs["AuraUtil.ExpirationAuraCompare"] = function(a, b)
            local decided, answer = playerFirst(a, b)
            if decided then return answer end
            local ae, be = sortExpiry(a), sortExpiry(b) -- permanent auras sort after timed auras
            if ae ~= be then return ae < be end
            return a.auraInstanceID < b.auraInstanceID
        end
        defs["AuraUtil.ExpirationOnlyAuraCompare"] = function(a, b)
            local ae, be = sortExpiry(a), sortExpiry(b)
            if ae ~= be then return ae < be end
            return a.auraInstanceID < b.auraInstanceID
        end
        defs["AuraUtil.NameOnlyAuraCompare"] = function(a, b)
            local an, bn = a.name or "", b.name or ""
            if an ~= bn then return an < bn end
            return a.auraInstanceID < b.auraInstanceID
        end
        defs["AuraUtil.NameAuraCompare"] = function(a, b)
            local decided, answer = playerFirst(a, b)
            if decided then return answer end
            return defs["AuraUtil.NameOnlyAuraCompare"](a, b)
        end
        defs["AuraUtil.AuraInstanceIDOnlyAuraCompare"] = function(a, b) return a.auraInstanceID < b.auraInstanceID end

        -- ProcessAura and what it asks. The game caches C_Spell answers until combat starts or ends; here each call asks again, a
        -- known difference from the source, so a test that changes an answer sees it at once. IsPriorityDebuff reads the class when called (the game reads it once at load): era adds Forbearance
        -- (25771) for a paladin and Weakened Soul (6788) for a priest, forever only Forbearance (Classic/AuraUtil.lua, Mainline/AuraUtil.lua).
        local function spellCall(name, ...)
            local c = _G.C_Spell
            local fn = type(c) == "table" and c[name]
            if type(fn) == "function" then return fn(...) end
        end
        local MINE = { player = true, pet = true, vehicle = true }
        local function visibility(spellId)
            local inCombat = _G.UnitAffectingCombat and _G.UnitAffectingCombat("player")
            local kinds = _G.Enum and _G.Enum.SpellAuraVisibilityType
            return spellCall("GetVisibilityInfo", spellId, kinds and (inCombat and kinds.RaidInCombat or kinds.RaidOutOfCombat))
        end
        defs["AuraUtil.CheckIsPriorityAura"] = function(spellId) return spellCall("IsPriorityAura", spellId) end
        defs["AuraUtil.IsPriorityDebuff"] = function(spellId)
            local class = select(2, _G.UnitClass("player"))
            if class == "PALADIN" and spellId == 25771 then return true end
            if era and class == "PRIEST" and spellId == 6788 then return true end
            return defs["AuraUtil.CheckIsPriorityAura"](spellId)
        end
        defs["AuraUtil.ShouldDisplayDebuff"] = function(unitCaster, spellId)
            local hasCustom, alwaysShowMine, showForMySpec = visibility(spellId)
            if hasCustom then return showForMySpec or (alwaysShowMine and (MINE[unitCaster] or false)) end
            return true
        end
        defs["AuraUtil.ShouldDisplayBuff"] = function(unitCaster, spellId, canApplyAura)
            local hasCustom, alwaysShowMine, showForMySpec = visibility(spellId)
            if hasCustom then return showForMySpec or (alwaysShowMine and (MINE[unitCaster] or false)) end
            if MINE[unitCaster] and canApplyAura then return not spellCall("IsSelfBuff", spellId) end
            return false
        end
        -- IsBigDefensive reads C_UnitAuras itself, not the data provider (AuraUtil.lua; EditMode data carries isBigDefensive instead). The game
        -- caches the answer until combat changes; here each call asks again (a known difference from the source, as above). A client without the function errors, as in the game.
        defs["AuraUtil.IsBigDefensive"] = function(aura)
            if aura.isBigDefensive ~= nil then return aura.isBigDefensive end
            local call = _G.securecallfunction or function(fn, ...) return fn(...) end
            return call(_G.C_UnitAuras.AuraIsBigDefensive, aura.spellId)
        end
        -- The debuff border colors, from the DEBUFF_TYPE_*_COLOR globals when called (the game builds the table once at load).
        -- DEBUFF_DISPLAY_INFO (AuraUtil.lua, both clients): color, abbreviation, basicAtlas and dispelAtlas; forever adds dispelIconAtlas, and "None" has
        -- neither dispelAtlas nor dispelIconAtlas. GetDebuffDisplayInfoTable builds a new table each call (the game answers one table built at load).
        -- CVarCallbackRegistry:GetCVarValueBool (Blizzard_SharedXMLBase/CvarUtil.lua) is "the CVar is set and is not "0"". The census stub of the registry answers a
        -- table, which reads as true for every CVar, so the aura helpers read the CVar themselves (without the cache).
        local function cvarOn(name)
            local value = _G.GetCVar(name)
            return value ~= nil and value ~= "0"
        end
        local function debuffTable()
            local g = _G
            local info = {}
            for _, row in ipairs({ { "Magic", g.DEBUFF_TYPE_MAGIC_COLOR, g.DEBUFF_SYMBOL_MAGIC }, { "Curse", g.DEBUFF_TYPE_CURSE_COLOR, g.DEBUFF_SYMBOL_CURSE },
                { "Disease", g.DEBUFF_TYPE_DISEASE_COLOR, g.DEBUFF_SYMBOL_DISEASE }, { "Poison", g.DEBUFF_TYPE_POISON_COLOR, g.DEBUFF_SYMBOL_POISON },
                { "Bleed", g.DEBUFF_TYPE_BLEED_COLOR, g.DEBUFF_SYMBOL_BLEED } }) do
                local key = row[1]:lower()
                info[row[1]] = { color = row[2], abbreviation = row[3], basicAtlas = "ui-debuff-border-" .. key .. "-noicon", dispelAtlas = "ui-debuff-border-" .. key .. "-icon",
                    dispelIconAtlas = not era and ("RaidFrame-Icon-Debuff" .. row[1]) or nil }
            end
            info.None = { color = g.DEBUFF_TYPE_NONE_COLOR, abbreviation = "", basicAtlas = "ui-debuff-border-default-noicon" }
            return info
        end
        local function debuffInfo(dispelType)
            local info = debuffTable()
            return info[dispelType] or info.None
        end
        defs["AuraUtil.GetAuraBorderColor"] = function(dispelType) return debuffInfo(dispelType).color end -- forever only
        defs["AuraUtil.SetAuraBorderColor"] = function(borderRegion, dispelType) borderRegion:SetVertexColor(debuffInfo(dispelType).color:GetRGBA()) end
        defs["AuraUtil.SetAuraSymbol"] = function(fontstring, dispelType)
            if cvarOn("colorblindMode") then
                fontstring:SetText(debuffInfo(dispelType).abbreviation)
                fontstring:Show()
            else
                fontstring:Hide()
            end
        end
        defs["AuraUtil.GetDebuffDisplayInfoTable"] = debuffTable
        -- Era: the border is only the dispel color (Classic/AuraUtil.lua, showDispelType is not supported); forever sets an atlas (Mainline/AuraUtil.lua).
        defs["AuraUtil.SetAuraBorderAtlas"] = function(borderRegion, dispelType, showDispelType)
            if era then return _G.AuraUtil.SetAuraBorderColor(borderRegion, dispelType) end
            local info = debuffInfo(dispelType)
            borderRegion:SetAtlas(showDispelType and info.dispelAtlas or info.basicAtlas, _G.TextureKitConstants and _G.TextureKitConstants.IgnoreAtlasSize)
        end
        defs["AuraUtil.SetAuraBorderAtlasFromAura"] = function(borderRegion, auraData, showDispelType)
            if auraData.isHarmful then
                borderRegion:Show()
                _G.AuraUtil.SetAuraBorderAtlas(borderRegion, auraData.dispelName, showDispelType)
            else
                borderRegion:Hide()
            end
        end
        -- CheckSetAtlas (Blizzard_SharedXMLBase/TextureUtil.lua): the census stub answers nothing.
        defs.CheckSetAtlas = function(texture, atlasName, ...)
            if _G.C_Texture.GetAtlasInfo(atlasName) then
                texture:SetAtlas(atlasName, ...)
                return true
            end
            return false
        end
        defs["AuraUtil.GetAuraDispelTypeIcon"] = function(dispelType) return debuffInfo(dispelType).dispelIconAtlas end -- forever only
        defs["AuraUtil.SetAuraDispelTypeIcon"] = function(texture, dispelType) -- forever only
            if not _G.CheckSetAtlas(texture, _G.AuraUtil.GetAuraDispelTypeIcon(dispelType), _G.TextureKitConstants and _G.TextureKitConstants.IgnoreAtlasSize) then
                texture:SetTexture(nil)
            end
        end
        -- Forever only: a filter string is valid when each component, apart from a leading "!", is a value of AuraUtil.AuraFilters. The string is split at each
        -- "|" and space, and empty components are skipped.
        defs["AuraUtil.IsValidFilterString"] = function(filterString)
            local negation, filters = _G.AuraUtil.AuraFilterNegationPrefix, _G.AuraUtil.AuraFilters
            for component in (filterString .. "|"):gmatch("([^| ]*)[| ]") do
                local negated = component:sub(1, #negation) == negation
                if negated then component = component:sub(#negation + 1) end
                if negated and component == "" then return false, "A negation prefix ('!') must be followed by a filter component." end
                if component ~= "" then
                    local known = false
                    for _, v in pairs(filters) do if v == component then known = true end end
                    if not known then return false, ("Unknown aura filter component: '%s'"):format(component) end
                end
            end
            return true
        end
        defs["AuraUtil.IsRoleAura"] = function(aura) return aura.isTankRoleAura or aura.isHealerRoleAura or aura.isDPSRoleAura end
        defs["AuraUtil.ProcessAura"] = function(aura, displayOnlyDispellable, ignoreBuffs, ignoreDebuffs, ignoreDispelDebuffs)
            local U = _G.AuraUtil
            local changed, kind = U.AuraUpdateChangedType, U.UnitFrameDebuffType
            if aura == nil or aura.isNameplateOnly then return changed.None end
            local boss = aura.isBossAura or U.IsRoleAura(aura)
            if boss and not aura.isRaid and not ignoreDebuffs then
                aura.debuffType = aura.isHarmful and kind.BossDebuff or kind.BossBuff
                return changed.Debuff
            elseif aura.isHarmful and not aura.isRaid and not ignoreDebuffs then
                if U.IsPriorityDebuff(aura.spellId) then
                    aura.debuffType = kind.PriorityDebuff
                    return changed.Debuff
                elseif not displayOnlyDispellable and U.ShouldDisplayDebuff(aura.sourceUnit, aura.spellId) then
                    aura.debuffType = kind.NonBossDebuff
                    return changed.Debuff
                end
            elseif aura.isHelpful and not ignoreBuffs and U.ShouldDisplayBuff(aura.sourceUnit, aura.spellId, aura.canApplyAura) then
                aura.isBuff = true
                aura.isPriorityAura = U.IsPriorityDebuff(aura.spellId)
                return changed.Buff
            elseif aura.isHarmful and aura.isRaid then
                if displayOnlyDispellable and not ignoreDebuffs and not boss and U.ShouldDisplayDebuff(aura.sourceUnit, aura.spellId)
                    and not U.IsPriorityDebuff(aura.spellId) then
                    aura.debuffType = kind.NonBossRaidDebuff
                    return changed.Debuff
                elseif not ignoreDispelDebuffs and U.DispellableDebuffTypes[aura.dispelName] ~= nil then
                    aura.debuffType = boss and kind.BossDebuff or kind.NonBossRaidDebuff
                    return changed.Dispel
                end
            end
            return changed.None
        end

        -- RefreshAuras: the party and pet frames' buff and debuff buttons (Name .. suffix .. n, with Icon, Border and Cooldown children).
        -- A button the frame lacks ends a buff loop; a missing debuff button errors, as it does in the game. SHOW_CASTABLE_DEBUFFS and
        -- the two CVars are read when called.
        local function showCooldown(button, expirationTime, duration)
            local cd = _G[button .. "Cooldown"]
            if cd then _G.CooldownFrame_Set(cd, expirationTime - duration, duration, true) end
        end
        local function refreshBuffs(frame, unit, numBuffs, suffix, checkCVar)
            local frameName = frame:GetName()
            frame.hasDispellable = nil
            numBuffs = numBuffs or _G.MAX_PARTY_BUFFS
            suffix = suffix or "Buff"
            local filter = (checkCVar and cvarOn("showCastableBuffs") and _G.UnitCanAssist("player", unit)) and "HELPFUL|RAID" or "HELPFUL"
            local shown = 0
            defs["AuraUtil.ForEachAura"](unit, filter, numBuffs, function(_, icon, _, _, duration, expirationTime)
                if icon then
                    shown = shown + 1
                    local name = frameName .. suffix .. shown
                    _G[name .. "Icon"]:SetTexture(icon)
                    showCooldown(name, expirationTime, duration)
                    _G[name]:Show()
                end
                return shown >= numBuffs
            end)
            for i = shown + 1, numBuffs do
                local button = _G[frameName .. suffix .. i]
                if not button then break end
                button:Hide()
            end
        end
        local function refreshDebuffs(frame, unit, numDebuffs, suffix, checkCVar)
            local frameName = frame:GetName()
            suffix = suffix or "Debuff"
            local base = frameName .. suffix
            frame.hasDispellable = nil
            numDebuffs = numDebuffs or _G.MAX_PARTY_DEBUFFS
            local total = 0
            local unitStatus, statusColor -- the party frame's status overlay, tinted by the global debuffColor (nil unless an addon sets it)
            local isEnemy = _G.UnitCanAttack("player", unit)
            local filter = (checkCVar and cvarOn("showDispelDebuffs") and _G.UnitCanAssist("player", unit)) and "HARMFUL|RAID" or "HARMFUL"
            if unit:sub(1, 5) == "party" then unitStatus = _G[frameName .. "Status"] end
            defs["AuraUtil.ForEachAura"](unit, filter, numDebuffs, function(_, icon, _, debuffType, duration, expirationTime, caster)
                if icon and (_G.SHOW_CASTABLE_DEBUFFS == "0" or not isEnemy or caster == "player") then
                    total = total + 1
                    local name = base .. total
                    _G[name .. "Icon"]:SetTexture(icon)
                    _G.AuraUtil.SetAuraBorderColor(_G[name .. "Border"], debuffType)
                    statusColor = _G.debuffColor
                    frame.hasDispellable = 1
                    showCooldown(name, expirationTime, duration)
                    _G[name]:Show()
                end
                return total >= numDebuffs
            end)
            for i = total + 1, numDebuffs do _G[base .. i]:Hide() end
            frame.debuffTotal = total
            if frame.numDebuffs and total >= frame.numDebuffs then frame.debuffCountdown = 30 end
            if unitStatus and statusColor then unitStatus:SetVertexColor(statusColor.r, statusColor.g, statusColor.b) end
        end
        defs["AuraUtil.RefreshAuras"] = function(frame, unit, numAuras, suffix, checkCVar, showBuffs)
            if showBuffs then refreshBuffs(frame, unit, numAuras, suffix, checkCVar) else refreshDebuffs(frame, unit, numAuras, suffix, checkCVar) end
        end

        -- ItemLocation and ItemLocationMixin: Blizzard_ObjectAPI/Classic/ItemLocation.lua (era) and Mainline/ItemLocation.lua (forever), same
        -- code. IsValid asks C_Item.DoesItemExist, so an idle character's slots are not valid.
        local ILM = {}
        function ILM:Clear() self.bagID, self.slotIndex, self.equipmentSlotIndex = nil, nil, nil end
        function ILM:SetBagAndSlot(bagID, slotIndex) self:Clear(); self.bagID = bagID; self.slotIndex = slotIndex end
        function ILM:GetBagAndSlot() return self.bagID, self.slotIndex end
        function ILM:SetEquipmentSlot(equipmentSlotIndex) self:Clear(); self.equipmentSlotIndex = equipmentSlotIndex end
        function ILM:GetEquipmentSlot() return self.equipmentSlotIndex end
        function ILM:IsEquipmentSlot() return self.equipmentSlotIndex ~= nil end
        function ILM:IsBagAndSlot() return self.bagID ~= nil and self.slotIndex ~= nil end
        function ILM:HasAnyLocation() return self:IsEquipmentSlot() or self:IsBagAndSlot() end
        function ILM:IsValid()
            local c = _G.C_Item
            local exists = type(c) == "table" and c.DoesItemExist
            if type(exists) == "function" then return exists(self) end
        end
        function ILM:IsEqualToBagAndSlot(otherBagID, otherSlotIndex)
            local bagID, slotIndex = self:GetBagAndSlot()
            if bagID and slotIndex then return bagID == otherBagID and slotIndex == otherSlotIndex end
            return false
        end
        function ILM:IsEqualToEquipmentSlot(other)
            local slot = self:GetEquipmentSlot()
            if slot then return slot == other end
            return false
        end
        function ILM:IsEqualTo(other)
            if other then
                local bagID, slotIndex = self:GetBagAndSlot()
                if bagID and slotIndex then
                    local otherBag, otherSlot = other:GetBagAndSlot()
                    return bagID == otherBag and slotIndex == otherSlot
                end
                local slot = self:GetEquipmentSlot()
                if slot then return slot == other:GetEquipmentSlot() end
                return not other:HasAnyLocation()
            end
            return false
        end
        defs.ItemLocationMixin = ILM
        defs["ItemLocation.CreateEmpty"] = function() return fromMixins(ILM) end
        defs["ItemLocation.CreateFromBagAndSlot"] = function(_, bagID, slotIndex)
            local l = fromMixins(ILM); l:SetBagAndSlot(bagID, slotIndex); return l
        end
        defs["ItemLocation.CreateFromEquipmentSlot"] = function(_, slot)
            local l = fromMixins(ILM); l:SetEquipmentSlot(slot); return l
        end
        defs["ItemLocation.ApplyLocationToTooltip"] = function(_, location, tooltip)
            if location:IsEquipmentSlot() then call(tooltip, "SetInventoryItem", "player", location:GetEquipmentSlot())
            elseif location:IsBagAndSlot() then call(tooltip, "SetBagItem", location:GetBagAndSlot()) end
        end

        -- MinimalSliderWithSteppersMixin: Blizzard_SharedXML/Shared/Slider/MinimalSlider.lua. Init(value, min, max, steps, formatters),
        -- SetValue, GetValue, SetEnabled and the OnValueChanged callback, without the Slider, Back and Forward frames: the value
        -- lives on the mixin and is also set on self.Slider when the frame has one. Callbacks go through CallbackRegistryMixin when
        -- the frame has loaded it, and otherwise through RegisterCallback and TriggerEvent kept here.
        local MSM = {}
        function MSM:RegisterCallback(event, fn, owner)
            self.ctCallbacks = self.ctCallbacks or {}
            local list = self.ctCallbacks[event] or {}
            self.ctCallbacks[event] = list
            list[#list + 1] = { fn = fn, owner = owner }
            return owner
        end
        function MSM:TriggerEvent(event, ...)
            for _, c in ipairs((self.ctCallbacks or {})[event] or {}) do
                if c.owner ~= nil then c.fn(c.owner, ...) else c.fn(...) end
            end
        end
        function MSM:OnLoad()
            local cf = rawget(_G, "CreateFrame")
            if type(cf) == "function" then
                if not self.Slider then self.Slider = cf("Slider", nil, self) end
                if not self.Back then self.Back = cf("Button", nil, self) end
                if not self.Forward then self.Forward = cf("Button", nil, self) end
            end
            if self.Back then
                call(self.Back, "SetScript", "OnClick", function()
                    if not self:IsEnabled() or self.value == nil or self.valueStep == nil then return end
                    local nextVal = self.value - self.valueStep
                    if self.minValue ~= nil and nextVal < self.minValue then nextVal = self.minValue end
                    self:SetValue(nextVal)
                end)
            end
            if self.Forward then
                call(self.Forward, "SetScript", "OnClick", function()
                    if not self:IsEnabled() or self.value == nil or self.valueStep == nil then return end
                    local nextVal = self.value + self.valueStep
                    if self.maxValue ~= nil and nextVal > self.maxValue then nextVal = self.maxValue end
                    self:SetValue(nextVal)
                end)
            end
            self:UpdateStepperStates()
        end
        function MSM:UpdateStepperStates()
            local en = self:IsEnabled()
            call(self.Slider, en and "Enable" or "Disable")
            local canBack = en and (self.minValue == nil or self.value == nil or self.value > self.minValue)
            local canFwd = en and (self.maxValue == nil or self.value == nil or self.value < self.maxValue)
            call(self.Back, canBack and "Enable" or "Disable")
            call(self.Forward, canFwd and "Enable" or "Disable")
        end
        function MSM:Init(value, minValue, maxValue, steps, formatters)
            self.minValue, self.maxValue, self.valueStep, self.value = minValue, maxValue, (maxValue - minValue) / steps, value
            self.formatters = formatters
            call(self.Slider, "SetMinMaxValues", minValue, maxValue)
            call(self.Slider, "SetValueStep", self.valueStep)
            call(self.Slider, "SetValue", value)
            self:UpdateStepperStates()
        end
        function MSM:SetValue(value)
            if self.minValue ~= nil and value < self.minValue then value = self.minValue end
            if self.maxValue ~= nil and value > self.maxValue then value = self.maxValue end
            if value == self.value then return end
            self.value = value
            call(self.Slider, "SetValue", value)
            self:UpdateStepperStates()
            self:TriggerEvent("OnValueChanged", value)
        end
        function MSM:GetValue() return self.value end
        function MSM:GetMinMaxValues() return self.minValue, self.maxValue end
        function MSM:SetEnabled(enabled) self.ctEnabled = enabled; self:UpdateStepperStates() end
        function MSM:IsEnabled() return self.ctEnabled ~= false end
        defs.MinimalSliderWithSteppersMixin = MSM
        defs.CreateMinimalSliderFormatter = function(labelType, value)
            if value == nil then return function(v) return v end end
            if type(value) == "function" then return value end
            return function() return value end
        end

        -- MenuVariants: Blizzard_Menu/MenuVariants.lua. The shared constants and the sound kits; the menu mixin getters ask game specific
        -- code (the file errors "Requires implementation in game specific version"), so they answer an empty mixin offline.
        defs["MenuVariants.DisabledHighlightOpacity"] = 0.4
        defs["MenuVariants.GearButtonTexture"] = [[Interface\WorldMap\GEAR_64GREY]]
        defs["MenuVariants.CancelButtonTexture"] = [[Interface\Buttons\UI-GroupLoot-Pass-Up]]
        defs["MenuVariants.GetDefaultMenuMixin"] = function() return {} end
        defs["MenuVariants.GetDefaultContextMenuMixin"] = function() return {} end

        -- DropdownButton:SetupMenu(generator): Blizzard_Menu/DropdownButton.lua. The generator runs through Menu.PopulateDescription with a
        -- root description from MenuUtil.CreateRootMenuDescription at once when the dropdown is shown, and at GenerateMenu otherwise.
        local DB = {}
        function DB:GenerateMenu()
            if not self.menuGenerator then return end
            local root = defs["MenuUtil.CreateRootMenuDescription"](self.menuMixin)
            populate(self.menuGenerator, self, root)
            self.menuDescription = root
        end
        function DB:SetupMenu(generator)
            assert(type(generator) == "function", "DropdownButtonMixin:SetupMenu(generator): argument is not a function.")
            self.menuGenerator = generator
            if call(self, "IsShown") == true then self:GenerateMenu() end
        end
        function DB:GetMenuDescription() return self.menuDescription end
        function DB:HasElements() return self.menuDescription and #self.menuDescription.elements > 0 or false end
        function DB:ClearMenuState() self.menuDescription, self.menuGenerator, self._menuOpen = nil, nil, false end
        function DB:IsMenuOpen() return self._menuOpen == true end
        function DB:OpenMenu()
            if not self.menuDescription then self:GenerateMenu() end
            self._menuOpen = true
            return self.menuDescription
        end
        function DB:CloseMenu() self._menuOpen = false end
        function DB:UpdateSelections()
            local elems = self.menuDescription and self.menuDescription.elements or {}
            for _, el in ipairs(elems) do
                if type(el.isSelected) == "function" and el.isSelected(el.data) then
                    if el.text ~= nil then call(self, "SetText", el.text) end
                    return el
                end
            end
        end
        function DB:Pick(indexOrText)
            if not self.menuDescription then self:GenerateMenu() end
            local elems = self.menuDescription and self.menuDescription.elements or {}
            local target
            if type(indexOrText) == "number" then
                target = elems[indexOrText]
            else
                for _, el in ipairs(elems) do if el.text == indexOrText then target = el; break end end
            end
            if not target then return false end
            if type(target.setSelected) == "function" then
                target.setSelected(target.data)
            elseif type(target.responder) == "function" then
                target.responder(target.data)
            elseif type(target.callback) == "function" then
                target.callback(target.data)
            end
            if target.text ~= nil then call(self, "SetText", target.text) end
            self:UpdateSelections()
            self._menuOpen = false
            return true
        end
        function DB:Rotate(delta)
            if not self.menuDescription then self:GenerateMenu() end
            local elems = self.menuDescription and self.menuDescription.elements or {}
            if #elems == 0 then return false end
            local cur = 0
            for i, el in ipairs(elems) do
                if type(el.isSelected) == "function" and el.isSelected(el.data) then cur = i; break end
            end
            local nextIdx = ((cur - 1 + (delta or 1)) % #elems) + 1
            return self:Pick(nextIdx)
        end
        env.widgets9 = { dropdownbutton = DB }

        -- === Small objects (feat/l9-docobj): the duration, formatter, config and calculator objects documented in
        -- Blizzard_APIDocumentationGenerated (LuaDurationObjectAPI, NumericRuleFormatterAPI, DurationTextBindingObjectAPI, AbbreviateConfigAPI,
        -- UnitHealPredictionCalculatorAPI). Unmeasured and chosen (gap U5): the real ones are userdata the client keeps; these are tables with the
        -- documented methods and an idle answer (a zero duration, no heals). A method the documentation lacks stays missing.
        local function getTime() local g = rawget(_G, "GetTime"); return type(g) == "function" and g() or 0 end
        local DUR, durState = {}, setmetatable({}, { __mode = "k" })
        DUR.__index = DUR
        local function newDuration()
            local o = setmetatable({}, DUR)
            durState[o] = { start = 0, total = 0, mod = 1 }
            return o
        end
        local function durElapsed(o)
            local s = durState[o]
            if s.total <= 0 then return 0 end
            return math.max(0, math.min(s.total, (getTime() - s.start) * s.mod))
        end
        function DUR:SetTimeFromStart(start, duration, mod) durState[self] = { start = start or 0, total = duration or 0, mod = mod or 1 } end
        function DUR:SetTimeFromEnd(finish, duration, mod) durState[self] = { start = (finish or 0) - (duration or 0), total = duration or 0, mod = mod or 1 } end
        function DUR:SetTimeSpan(start, finish) durState[self] = { start = start or 0, total = (finish or 0) - (start or 0), mod = 1 } end
        function DUR:Reset() durState[self] = { start = 0, total = 0, mod = 1 } end
        DUR.SetToDefaults = DUR.Reset
        function DUR:Assign(other) local s = durState[other]; if s then durState[self] = { start = s.start, total = s.total, mod = s.mod } end end
        function DUR:Copy() local o = newDuration(); o:Assign(self); return o end
        function DUR:GetStartTime() return durState[self].start end
        function DUR:GetEndTime() local s = durState[self]; return s.start + s.total end
        function DUR:GetTotalDuration() return durState[self].total end
        function DUR:GetModRate() return durState[self].mod end
        function DUR:GetElapsedDuration() return durElapsed(self) end
        function DUR:GetRemainingDuration() return durState[self].total - durElapsed(self) end
        function DUR:GetElapsedPercent() local t = durState[self].total; return t > 0 and durElapsed(self) / t or 0 end
        function DUR:GetRemainingPercent() local t = durState[self].total; return t > 0 and 1 - durElapsed(self) / t or 0 end
        function DUR:IsZero() return durState[self].total == 0 end
        function DUR:HasStarted() local s = durState[self]; return s.total > 0 and getTime() >= s.start end
        function DUR:HasExpired() local s = durState[self]; return s.total > 0 and getTime() >= s.start + s.total end
        function DUR:IsActive() return self:HasStarted() and not self:HasExpired() end
        function DUR:HasSecretValues() return false end
        function DUR:GetClockTime() return getTime() end
        function DUR:GetClock() return nil end
        function DUR:SetClock() end
        for _, m in ipairs({ "EvaluateElapsedDuration", "EvaluateElapsedPercent", "EvaluateRemainingDuration", "EvaluateRemainingPercent",
            "EvaluateTotalDuration" }) do DUR[m] = function() return 0 end end
        for _, m in ipairs({ "FormatElapsedDuration", "FormatRemainingDuration", "FormatTotalDuration" }) do DUR[m] = function() return "" end end
        defs["C_DurationUtil.CreateDuration"] = newDuration
        -- A spell on no cooldown has a zero duration (wiki: API C_Spell.GetSpellCooldownDuration).
        defs["C_Spell.GetSpellCooldownDuration"] = function() return newDuration() end

        -- A bag of Set*/Get* pairs: SetX stores, GetX answers the stored value or getDefault; Is/Has/Can answer false until Enable.
        local function bag(getDefault, extra)
            local v, o = {}, {}
            return setmetatable(o, { __index = function(self, key)
                if extra and extra[key] then return extra[key] end
                local kind, rest = key:match("^(%u[a-z]+)(%u.*)$")
                if kind == "Set" then return function(_, value) v[rest] = value end end
                if kind == "Get" then return function() if v[rest] == nil then return getDefault end; return v[rest] end end
                if kind == "Is" or kind == "Can" then return function() return v[rest] or false end end
                if kind == "Has" then return function() return false end end
                if key == "Enable" or key == "Disable" then return function() v.Enabled = key == "Enable" end end
                if key == "Reset" or key == "SetToDefaults" or key == "ClearTextColorCurve" then return function() v = {} end end
                if key == "UpdateFontString" then return function() end end
                if key == "Copy" then return function() return bag(getDefault, extra) end end
            end })
        end
        defs["C_DurationUtil.CreateDurationTextBinding"] = function() return bag(nil) end
        defs["CreateAbbreviateConfig"] = function(data) local o = bag(nil); o:SetAbbreviateNumberData(data); return o end
        defs["CreateUnitHealPredictionCalculator"] = function() return bag(0) end
        -- NumericRuleFormatter: the breakpoints are kept; FormatNumber writes the plain number (the real one applies the rules).
        defs["C_StringUtil.CreateNumericRuleFormatter"] = function()
            local points = {}
            local o = {}
            function o:AddBreakpoint(bp) points[#points + 1] = bp end
            function o:ClearBreakpoints() points = {} end
            function o:GetBreakpoints() return points end
            function o:SetBreakpoints(list) points = list or {} end
            function o:Copy() local c = defs["C_StringUtil.CreateNumericRuleFormatter"](); c:SetBreakpoints({ unpack(points) }); return c end
            function o:FormatNumber(n) return tostring(n) end
            return o
        end

        ------------------------------------------------------------ ButtonGroup (fix/l9-406)
        -- Blizzard_SharedXML/SelectableButton.lua and ButtonGroup.lua (forever 1.60.1 and classic_era 1.15.9, identical): CreateRadioButtonGroup,
        -- CreateButtonGroup and CreateDeselectableRadioButtonGroup, with the mixins they use. The census stubs answered nothing, so DBM-GUI's
        -- `frame.tabsGroup = CreateRadioButtonGroup()` was nil. A button joins a group by AddButton and needs the SelectableButtonMixin methods
        -- (the real templates mix them in; a plain fake button gets them from the group, as a harmless addition).
        local SB = {}
        function SB:OnLoad() self.selected = false end
        function SB:Reset() self.CanChangeSelectionOverride = nil; self.selected = false end
        function SB:OnClick() return self:SetSelected(not self:IsSelected()) end
        function SB:CanChangeSelection(newSelected)
            if self:IsSelected() == newSelected then return false end
            if self.SelectionChangeInterrupt then return self.SelectionChangeInterrupt(self, newSelected) end
            return true
        end
        function SB:SetSelectionChangeInterrupt(callback) self.SelectionChangeInterrupt = callback end
        function SB:IsSelected() return not not self.selected end
        function SB:SetSelected(newSelected)
            if self:CanChangeSelection(newSelected) then self:SetSelectedState(newSelected); self:OnSelected(newSelected) end
        end
        function SB:OnSelected() end
        function SB:SetSelectedState(newSelected) self.selected = newSelected end
        defs.SelectableButtonMixin = SB
        local function selectable(button) -- a button made without the template: the group's calls still work
            for k, v in pairs(SB) do if button[k] == nil then button[k] = v end end
        end

        local BG = fromMixins(CBR)
        BG:GenerateCallbackEvents({ "Selected", "Unselected" })
        function BG:Init() CBR.OnLoad(self); self.buttons = {} end
        function BG:SetShown(shown) for _, b in ipairs(self.buttons) do b:SetShown(shown) end end
        function BG:AddButton(button) self:AddInternal(button) end
        function BG:AddButtons(buttons) for _, b in ipairs(buttons) do self:AddInternal(b) end end
        function BG:AddInternal(button, func, group)
            selectable(button)
            self.buttons[#self.buttons + 1] = button
            local previous = button:GetScript("OnClick")
            assert(not button.previousOnClickScript)
            button.previousOnClickScript = previous
            button:SetScript("OnClick", function(_, mouseButton)
                local was = button:IsSelected()
                if previous then previous(button, mouseButton) end
                local changed = was ~= button:IsSelected()
                if not previous or changed then func(group, button, button:IsSelected()) end
            end)
        end
        function BG:RemoveButton(button) self:RemoveInternal(button) end
        function BG:RemoveButtons(buttons)
            if buttons == self.buttons then self:RemoveAllButtons() else for _, b in ipairs(buttons) do self:RemoveInternal(b) end end
        end
        function BG:RemoveInternal(button)
            defs.tDeleteItem(self.buttons, button)
            button:SetScript("OnClick", button.previousOnClickScript)
            button.previousOnClickScript = nil
        end
        function BG:SetButtons(buttons) self:RemoveAllButtons(); self:AddButtons(buttons) end
        function BG:RemoveAllButtons() for i = #self.buttons, 1, -1 do self:RemoveInternal(self.buttons[i]) end end
        function BG:GetButtons() return self.buttons end
        function BG:Reset() self:RemoveAllButtons(); self:UnregisterEvents(); self.callbacks = {} end
        function BG:FindButtonByPredicate(pred) for _, b in ipairs(self.buttons) do if pred(b) then return b end end end
        function BG:GetButtonsByPredicate(pred)
            local out = {}
            for _, b in ipairs(self.buttons) do if pred(b) then out[#out + 1] = b end end
            return out
        end
        function BG:Unselect(button) self:UnselectAtIndex(self:GetButtonIndex(button)) end
        function BG:Select(button) self:SelectAtIndex(self:GetButtonIndex(button)) end
        function BG:SelectAtIndex(index) self:SetSelectedAtIndex(index, true) end
        function BG:UnselectAtIndex(index) self:SetSelectedAtIndex(index, false) end
        function BG:SetSelectedAtIndex(index, selected)
            local button = self:GetAtIndex(index)
            if button then
                local was = button:IsSelected()
                button:SetSelected(selected)
                if was ~= button:IsSelected() then self:OnSelectionChange(button, selected) end
            end
        end
        function BG:GetSelectedButtons() return self:GetButtonsByPredicate(function(b) return b:IsSelected() end) end
        function BG:GetButtonIndex(button) return tIndexOf(self.buttons, button) end
        function BG:GetAtIndex(index) return self.buttons[index] end
        defs.ButtonGroupBaseMixin = BG

        local BGM = fromMixins(BG)
        function BGM:OnSelectionChange(button, newSelected)
            self:TriggerEvent(newSelected and BG.Event.Selected or BG.Event.Unselected, button, self:GetButtonIndex(button))
        end
        function BGM:AddInternal(button) BG.AddInternal(self, button, self.OnSelectionChange, self) end
        defs.ButtonGroupMixin = BGM
        defs.CreateButtonGroup = function() return createInit(BGM) end

        local RBG = fromMixins(BG)
        function RBG:CanChangeSelection(button, newSelected) return not (not newSelected and #self:GetSelectedButtons() == 1) end
        function RBG:OnSelectionChange(button, newSelected)
            for _, selected in ipairs(self:GetSelectedButtons()) do
                if selected ~= button then
                    selected:SetSelected(false)
                    self:TriggerEvent(BG.Event.Unselected, selected, self:GetButtonIndex(selected))
                end
            end
            self:TriggerEvent(newSelected and BG.Event.Selected or BG.Event.Unselected, button, self:GetButtonIndex(button))
        end
        function RBG:AddInternal(button)
            selectable(button)
            button:SetSelectionChangeInterrupt(function(...) return self:CanChangeSelection(...) end)
            BG.AddInternal(self, button, self.OnSelectionChange, self)
        end
        function RBG:RemoveInternal(button)
            button:SetSelectionChangeInterrupt(nil)
            BG.RemoveInternal(self, button)
        end
        defs.RadioButtonGroupMixin = RBG
        local DRBG = fromMixins(RBG)
        function DRBG:CanChangeSelection() return true end
        defs.DeselectableRadioButtonGroupMixin = DRBG
        defs.CreateRadioButtonGroup = function() return createInit(RBG) end
        defs.CreateDeselectableRadioButtonGroup = function() return createInit(DRBG) end
        ------------------------------------------------------------ Blizzard Lua ports, second batch (feat/l9-blizzlua)
        -- Ports of the Blizzard helpers addons call most that the fake client still stubbed. Nothing is drawn; a frame method a port calls
        -- is skipped when the frame lacks it. A function that opens or toggles a panel does nothing offline (no panel is modeled).
        local function G(name) return rawget(_G, name) end

        -- Cooldown.lua (Blizzard_FrameXMLUtil/Cooldown.lua, era and forever): CooldownFrame_Set / CooldownFrame_Clear.
        defs.CooldownFrame_Clear = function(self) call(self, "Clear") end
        defs.CooldownFrame_Set = function(self, start, duration, enable, forceShowDrawEdge, modRate)
            if enable and enable ~= 0 and start > 0 and duration > 0 then
                call(self, "SetDrawEdge", not not forceShowDrawEdge)
                call(self, "SetCooldown", start, duration, modRate)
            else
                defs.CooldownFrame_Clear(self)
            end
        end
        -- SetDesaturation: Blizzard_UIParent/Shared/UIParent.lua (era). SetItemButtonTextureVertexColor: Blizzard_ItemButton/*/ItemButtonTemplate.lua.
        defs.SetDesaturation = function(texture, desaturation) call(texture, "SetDesaturated", desaturation) end
        defs.SetItemButtonTextureVertexColor = function(button, r, g, b)
            if type(button) ~= "table" then return end
            if type(button.SetItemButtonTextureVertexColor) == "function" then return button:SetItemButtonTextureVertexColor(r, g, b) end
            local name = call(button, "GetName")
            call(button.icon or button.Icon or (name and _G[name .. "IconTexture"]), "SetVertexColor", r, g, b)
        end
        defs.EditBox_ClearFocus = function(self) call(self, "ClearFocus") end
        -- SearchBoxTemplate_OnTextChanged: Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.lua (the clear button and the icon tint).
        defs.SearchBoxTemplate_OnTextChanged = function(self)
            if type(self) ~= "table" then return end
            local empty = call(self, "HasFocus") ~= true and call(self, "GetText") == ""
            call(self.searchIcon, "SetVertexColor", empty and 0.6 or 1, empty and 0.6 or 1, empty and 0.6 or 1)
            call(self.clearButton, empty and "Hide" or "Show")
        end
        -- SetRaidTargetIconTexture: Blizzard_UnitFrame/Classic/TargetFrame.lua (the 4 x 4 sheet of 64 pixel icons in a 256 pixel texture).
        defs.SetRaidTargetIconTexture = function(texture, index)
            index = index - 1
            local left, top = (index % 4) * 0.25, math.floor(index / 4) * 0.25
            call(texture, "SetTexCoord", left, left + 0.25, top, top + 0.25)
        end
        -- SetClampedTextureRotation: Blizzard_SharedXMLBase/TextureUtil.lua. Only the rotation check and the stored angle (no geometry offline).
        defs.SetClampedTextureRotation = function(texture, degrees)
            if degrees ~= 0 and degrees ~= 90 and degrees ~= 180 and degrees ~= 270 then
                error("SetRotation: rotationDegrees must be 0, 90, 180, or 270")
            end
            if type(texture) == "table" then texture.rotationDegrees = degrees end
        end

        -- Difficulty colors: Blizzard_UIParent/Vanilla/UIParent.lua (era: green range, -2) and Blizzard_FrameXMLUtil/Mainline/DifficultyUtil.lua
        -- (forever: trivial range, -4). The color tables are the census's QuestDifficultyColors (Blizzard_FrameXMLBase/Constants.lua).
        local function diffColor(key)
            local c, h = G("QuestDifficultyColors"), G("QuestDifficultyHighlightColors")
            return c and c[key], h and h[key]
        end
        local function playerLevel() local f = G("UnitLevel"); return f and f("player") or 0 end
        defs.GetRelativeDifficultyColor = function(unitLevel, challengeLevel)
            local diff = challengeLevel - unitLevel
            if diff >= 5 then return diffColor("impossible")
            elseif diff >= 3 then return diffColor("verydifficult")
            elseif diff >= (era and -2 or -4) then return diffColor("difficult") end
            local range = era and G("GetQuestGreenRange") and G("GetQuestGreenRange")() or (G("UnitQuestTrivialLevelRange") and G("UnitQuestTrivialLevelRange")("player"))
            if -diff <= (range or 0) then return diffColor("standard") end
            return diffColor("trivial")
        end
        defs.GetCreatureDifficultyColor = function(level) return defs.GetRelativeDifficultyColor(playerLevel(), level) end
        defs.GetQuestDifficultyColor = function(level) return defs.GetRelativeDifficultyColor(playerLevel(), level) end

        -- Blizzard_SharedXMLBase/Color.lua and Blizzard_SharedXML/ColorUtil.lua.
        defs.WrapTextInColorCode = function(text, colorHexString) return ("|c%s%s|r"):format(colorHexString, text) end
        defs.CreateColorFromHexString = function(hexColor)
            if #hexColor == 8 then
                local function byte(i) return tonumber(hexColor:sub(i, i + 1), 16) / 255 end
                return _G.CreateColor(byte(3), byte(5), byte(7), byte(1))
            end
            soft("CreateColorFromHexString input must be hexadecimal digits in this format: AARRGGBB.")
        end
        -- Blizzard_SharedXMLBase: ErrorUtil (CallErrorHandler), MathUtil (Wrap, FrameDeltaLerp), TableUtil (MergeTable), FunctionUtil (RunNextFrame).
        defs.CallErrorHandler = function(...) local h = _G.geterrorhandler and _G.geterrorhandler(); if h then return h(...) end end
        defs.Wrap = function(value, max) return (value - 1) % max + 1 end
        defs.FrameDeltaLerp = function(a, b, amount)
            local tick = G("GetTickTime") and G("GetTickTime")() or 0
            return a + (b - a) * math.min(math.max(amount * tick * 60, 0), 1)
        end
        defs.MergeTable = function(destination, source) for k, v in pairs(source) do destination[k] = v end end
        defs.RunNextFrame = function(callback) return _G.C_Timer.After(0, callback) end
        -- GetAppropriateTooltip (FrameUtil.lua): GameTooltip with a UIParent. SecondsToTimeAbbrev (Blizzard_SharedXML/TimeUtil.lua, deprecated).
        defs.GetAppropriateTooltip = function() return G("GameTooltip") end
        defs.SecondsToTimeAbbrev = function(seconds, thresholdOverride)
            local threshold = thresholdOverride or 1.5
            local units = { { 86400, "DAY_ONELETTER_ABBR", "%d d" }, { 3600, "HOUR_ONELETTER_ABBR", "%d h" }, { 60, "MINUTE_ONELETTER_ABBR", "%d m" } }
            for _, u in ipairs(units) do
                if seconds >= u[1] * threshold then return G(u[2]) or u[3], math.ceil(seconds / u[1]) end
            end
            return G("SECOND_ONELETTER_ABBR") or "%d s", seconds
        end
        -- GetClassAtlas (Blizzard_SharedXML/SharedConstants.lua) and GetMoneyString (FormattingUtil.lua; the texture strings are Constants.lua's).
        defs.GetClassAtlas = function(className) return ("classicon-%s"):format(className) end
        defs.GetMoneyString = function(money, separateThousands, _, showZeroAsGold, color)
            local gold, silver, copper = math.floor(money / 10000), math.floor(money % 10000 / 100), money % 100
            local function tex(name, fallback, n) return (G(name) or fallback):format(n, 0, 0) end
            local goldString = tex("GOLD_AMOUNT_TEXTURE", [[%d|TInterface\MoneyFrame\UI-GoldIcon:%d:%d:2:0|t]], separateThousands and defs.FormatLargeNumber and defs.FormatLargeNumber(gold) or gold)
            local silverString = tex("SILVER_AMOUNT_TEXTURE", [[%d|TInterface\MoneyFrame\UI-SilverIcon:%d:%d:2:0|t]], silver)
            local copperString = tex("COPPER_AMOUNT_TEXTURE", [[%d|TInterface\MoneyFrame\UI-CopperIcon:%d:%d:2:0|t]], copper)
            local parts = {}
            if showZeroAsGold and money == 0 then parts[1] = goldString
            else
                if gold > 0 then parts[#parts + 1] = goldString end
                if silver > 0 then parts[#parts + 1] = silverString end
                if copper > 0 or #parts == 0 then parts[#parts + 1] = copperString end
            end
            local text = table.concat(parts, " ")
            return color and call(color, "WrapTextInColorCode", text) or text
        end
        defs.UIFrameFadeIn = function(frame, timeToFade, startAlpha, endAlpha)
            -- UIFrameFade (FrameUtil.lua): the start alpha is set and the frame shown; the fade needs frames to elapse, so none runs offline.
            if not frame then return end
            frame.fadeInfo = { mode = "IN", timeToFade = timeToFade, startAlpha = startAlpha or 0, endAlpha = endAlpha or 1 }
            call(frame, "SetAlpha", frame.fadeInfo.startAlpha); call(frame, "Show")
        end
        defs.UIFrameFadeOut = function(frame, timeToFade, startAlpha, endAlpha)
            if not frame then return end
            frame.fadeInfo = { mode = "OUT", timeToFade = timeToFade, startAlpha = startAlpha or 1, endAlpha = endAlpha or 0 }
            call(frame, "SetAlpha", frame.fadeInfo.startAlpha); call(frame, "Show")
        end

        -- ToggleDropDownMenu / CloseDropDownMenus: Blizzard_SharedXML/*/UIDropDownMenu.lua. UIDROPDOWNMENU_OPEN_MENU names the open menu; opening
        -- initializes it (the buttons land in frame.dropDownButtons); the same menu again closes it. Nothing is drawn.
        defs.CloseDropDownMenus = function(level)
            if (level or 1) <= 1 then _G.UIDROPDOWNMENU_OPEN_MENU = nil end
        end
        defs.ToggleDropDownMenu = function(level, value, dropDownFrame, anchorName, xOffset, yOffset, menuList)
            level = level or 1
            dropDownFrame = dropDownFrame or _G.UIDROPDOWNMENU_INIT_MENU
            if level == 1 and _G.UIDROPDOWNMENU_OPEN_MENU == dropDownFrame and dropDownFrame ~= nil then
                _G.UIDROPDOWNMENU_OPEN_MENU = nil
                return
            end
            if type(dropDownFrame) ~= "table" then return end
            _G.UIDROPDOWNMENU_MENU_LEVEL, _G.UIDROPDOWNMENU_MENU_VALUE = level, value
            if level == 1 then _G.UIDROPDOWNMENU_OPEN_MENU = dropDownFrame end
            if type(dropDownFrame.initialize) == "function" then
                dropDownFrame.dropDownButtons = dropDownFrame.dropDownButtons or {}
                dropDownFrame.dropDownButtons[level] = {}
                _G.UIDROPDOWNMENU_INIT_MENU = dropDownFrame
                dropDownFrame.initialize(dropDownFrame, level, menuList)
            end
            -- Measured (gap W15): the list shows on FULLSCREEN_DIALOG with one anchor, 16 high for each button and 15 above and below.
            local listFrame = _G["DropDownList" .. level]
            if type(listFrame) == "table" then
                call(listFrame, "SetFrameStrata", "FULLSCREEN_DIALOG")
                call(listFrame, "ClearAllPoints")
                call(listFrame, "SetPoint", "TOPLEFT", _G.UIParent, "BOTTOMLEFT", 0, 0)
                call(listFrame, "SetHeight", (listFrame.numButtons or 0) * 16 + 30)
                call(listFrame, "Show")
            end
        end
        -- CloseMenus (Blizzard_UIParentPanelManager): closes the drop-down menus and the special windows.
        defs.CloseMenus = function() defs.CloseDropDownMenus(); defs.CloseSpecialWindows() end
        defs.SetItemRef = noop -- Blizzard_UIPanels_Game/*/ItemRef.lua: the link handlers show a tooltip; nothing fires offline.
        defs.GameTooltip_SetDefaultAnchor = function(tooltip, parent) -- Blizzard_SharedXML/SharedTooltipTemplates.lua (era: GameTooltip.lua)
            call(tooltip, "SetOwner", parent, "ANCHOR_NONE")
            if type(tooltip) == "table" then tooltip.default = 1 end
        end
        defs.HandleModifiedItemClick = function() return false end -- no modifier is held, so no modified click handles the link

        -- Deprecated action bar functions (Blizzard_DeprecatedActionBar, forever; C functions in era). An idle character has no action.
        for _, name in ipairs({ "HasAction", "IsAttackAction", "IsCurrentAction", "IsAutoRepeatAction", "IsConsumableAction", "IsEquippedAction" }) do
            defs[name] = function() return false end
        end
        defs.IsUsableAction = function() return false, false end
        defs.IsActionInRange = function() return nil end -- nil: the action has no range requirement
        defs.GetActionTexture = function() return nil end
        defs.GetActionText = function() return nil end
        defs.GetActionCount = function() return 0 end
        defs.GetBonusBarOffset = function() return 0 end
        defs.IsEncounterInProgress = function() return false end -- Blizzard_DeprecatedInstanceEncounter; no boss fight is running
        if not era then -- Blizzard_Deprecated/Shared/Deprecated_12_1_0.lua: false for each of the three weapon slots, the rest nil
            defs.GetWeaponEnchantInfo = function() return false, nil, nil, nil, false, nil, nil, nil, false, nil, nil, nil end
        end
        -- Hook targets and panel openers: they open or click a panel that is not modeled. Each answers what the source returns without one.
        for _, name in ipairs({
            "ToggleCharacter", "ToggleBag", "ToggleAllBags", "ToggleFriendsFrame", "ToggleQuestLog", "DevTools_Dump", "RaidNotice_AddMessage",
            "GameTooltip_ShowCompareItem", "FCF_SetWindowName", "FCF_SetChatWindowFontSize", "ChatFrame_OpenChat", "SelectGossipOption",
            "CursorUpdate", "QuestRewardItem_OnClick", "PaperDollItemSlotButton_OnClick", "MerchantItemButton_OnClick",
            "ContainerFrameItemButton_OnClick", "QuestLogTitleButton_OnClick", "QuestLogRewardItem_OnClick", "BankFrameItemButtonGeneric_OnClick",
            "QuestLog_Update", "QuestLog_UpdateQuestDetails", "MoneyFrame_Update", "MerchantFrame_UpdateMerchantInfo", "PutKeyInKeyRing",
            "ActionButtonDown", "ScrollingEdit_OnCursorChanged", "SecureHandlerSetFrameRef", "RegisterUnitWatch", "UnregisterUnitWatch",
            "BNSendGameData", "SetUIPanelAttribute", "SharedTooltip_SetBackdropStyle", "TimerTracker_StartTimerOfType", "UIParentLoadAddOn",
        }) do defs[name] = noop end
        -- Measured (gap W18, Era 1.15.9.71313 and Forever 1.60.1.71309): with the chat box open (Enter), ChatEdit_GetActiveWindow answers
        -- the box, an EditBox that is shown and has focus, with chatType SAY, and ChatEdit_InsertLink answers true and inserts the link at
        -- the cursor. Nothing opens it until the addon calls ChatFrame_OpenChat; the idle character has none open.
        local openChat
        defs.ChatFrame_OpenChat = function(text)
            local box = _G.ChatFrame1EditBox
            if type(box) ~= "table" then return end
            call(box, "Show")
            call(box, "SetAttribute", "chatType", "SAY")
            call(box, "SetText", type(text) == "string" and text or "")
            call(box, "SetFocus")
            openChat = box
        end
        defs.ChatEdit_ActivateChat = function(box)
            box = box or _G.ChatFrame1EditBox
            if type(box) ~= "table" then return end
            call(box, "Show")
            call(box, "SetFocus")
            openChat = box
        end
        defs.ChatEdit_DeactivateChat = function(box)
            if box == openChat then call(box, "ClearFocus"); call(box, "Hide"); openChat = nil end
        end
        defs.ChatEdit_GetActiveWindow = function()
            if openChat and call(openChat, "IsShown") then return openChat end
            return nil
        end
        defs.GetLFGMode = function() return nil end -- not queued

        -- The names this block sets: a census answer for one of them (nothing, as the stub gave) does not replace it (H.level8).
        env.level9Names = {}
        for k, v in pairs(defs) do if before9[k] ~= v then env.level9Names[k] = true end end
    end

    return defs
end
