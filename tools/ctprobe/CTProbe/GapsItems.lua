-- CTProbe v19 gap readers: items, bags, bank, merchant, loot, quests and tooltips (gaps I and T of tools/ctprobe/gaps.json). See Gaps.lua for the rules every reader follows.
local ns = select(2, ...) or {}
local G = ns.gaps
local pack = ns.pack

-- Helpers shared by the readers below.
local function round(x) return type(x) == "number" and math.floor(x * 1000 + 0.5) / 1000 or nil end
-- The Lua type of every field of a table, by field name (the shape of a record, no values).
local function shape(t)
    if type(t) ~= "table" then return { type = type(t) } end
    local out = {}
    for k, v in pairs(t) do out[tostring(k)] = type(v) end
    return out
end
-- A call by dotted name that keeps only counts: a table return becomes { count, len }, a string return is redacted by G.keep.
local function cnt(name, ...)
    local fn = G.resolve(name)
    if type(fn) ~= "function" then return { missing = true } end
    local r = pack(pcall(fn, ...))
    if not r[1] then return { err = G.text(tostring(r[2])) } end
    local out = {}
    for i = 2, r.n do
        local v = r[i]
        if type(v) == "table" then
            local n = 0
            for _ in pairs(v) do n = n + 1 end
            out[i - 1] = { count = n, len = #v }
        else out[i - 1] = G.keep(v) end
    end
    return { n = r.n - 1, v = out }
end
-- A raw call by dotted name: ok, first return, second return (nothing is kept, the caller counts).
local function raw(name, ...)
    local fn = G.resolve(name)
    if type(fn) ~= "function" then return false end
    local r = pack(pcall(fn, ...))
    if not r[1] then return false end
    return true, r[2], r[3]
end
-- A method call on an object: the same record as G.ret (strings kept as game text when text is true).
local function method(obj, name, text, ...)
    if type(obj) ~= "table" or type(obj[name]) ~= "function" then return { missing = true } end
    local r = pack(pcall(obj[name], obj, ...))
    if not r[1] then return { err = G.text(tostring(r[2])) } end
    local out = {}
    for i = 2, r.n do out[i - 1] = (text and type(r[i]) == "string") and G.text(r[i]) or G.keep(r[i]) end
    return { n = r.n - 1, v = out }
end
-- The records of a list return (options, quests): the count, and the first rows with every field (strings as game text, tables by name only).
local function dump(t, cap)
    if type(t) ~= "table" then return G.keep(t) end
    local out = { count = 0, rows = {} }
    for _ in pairs(t) do out.count = out.count + 1 end
    for i = 1, math.min(#t, cap or 3) do
        local e, row = t[i], {}
        if type(e) == "table" then
            for k, v in pairs(e) do
                if type(v) == "string" then row[tostring(k)] = G.text(v)
                elseif type(v) == "table" then row[tostring(k)] = { table = true }
                else row[tostring(k)] = G.keep(v) end
            end
        else row = G.keep(e) end
        out.rows[i] = row
    end
    return out
end
-- A tooltip line is game text, except a line in angle brackets (the made-by line holds a player name): that one is redacted.
-- A line made from a global format with a "%s" that holds a name the player typed or made (EQUIPMENT_SETS: the gear sets of a character,
-- ITEM_CREATED_BY, ITEM_WRAPPED_BY) is redacted too: matched by the text around the "%s" (colour codes ignored), or by its prefix.
local NAME_FORMATS = { "EQUIPMENT_SETS", "ITEM_CREATED_BY", "ITEM_WRAPPED_BY" }
local function escapePart(p) return (p:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) end
local function nameLine(s)
    local plain = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    for _, g in ipairs(NAME_FORMATS) do
        local fmt = rawget(_G, g)
        if type(fmt) == "string" and fmt:find("%s", 1, true) then
            local fmtPlain = fmt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            local parts = {}
            for part in (fmtPlain .. "%s"):gmatch("(.-)%%s") do parts[#parts + 1] = escapePart(part) end
            if parts[#parts] == "" then parts[#parts] = nil end
            local pat = table.concat(parts, ".*")
            if pat ~= "" and plain:find(pat) then return true end
            local prefix = fmtPlain:match("^(.-)%%s")
            if prefix and prefix ~= "" and plain:sub(1, #prefix) == prefix then return true end
        end
    end
    return false
end
G.nameLine = nameLine
local function lineText(s)
    if type(s) ~= "string" then return nil end
    if s:find("<", 1, true) or nameLine(s) then return { redacted = true, len = #s } end
    return G.text(s)
end
local function colour(fs, getter, shapeOnly)
    local ok, r, g, b = pcall(fs[getter], fs)
    if shapeOnly then
        local function channel(v) return type(v) == "number" and v >= 0 and v <= 1 end
        if not ok or not channel(r) or not channel(g) or not channel(b) then error("invalid tooltip colour") end
    end
    if ok and type(r) == "number" then return { round(r), round(g), round(b) } end
end
-- The lines of a tooltip: per line the left and right text and their colours.
local function tipLines(tip, cap, shapeOnly)
    local out = { lines = {} }
    local ok, n = pcall(tip.NumLines, tip)
    if shapeOnly then
        if not ok or type(n) ~= "number" or n < 1 or n > 12 or n % 1 ~= 0 then return end
        out.numLines = n
    else
        out.numLines = ok and G.keep(n) or nil
    end
    local name = tip:GetName()
    for i = 1, math.min(ok and tonumber(n) or 0, cap or 12) do
        local e = {}
        for _, side in ipairs({ "Left", "Right" }) do
            local fs = name and _G[name .. "Text" .. side .. i]
            if type(fs) == "table" and fs.GetText then
                local okT, text = pcall(fs.GetText, fs)
                if shapeOnly and not okT then return end
                if okT and type(text) == "string" and text ~= "" then
                    e[side:lower()] = shapeOnly or lineText(text)
                    e[side:lower() .. "Colour"] = colour(fs, "GetTextColor", shapeOnly)
                end
            end
        end
        out.lines[i] = e
    end
    return out
end
-- The tooltip the readers share: a GameTooltipTemplate tooltip of the probe's own, so no addon's hook sees it as GameTooltip.
local tipObj
local function ownTip()
    if tipObj then return tipObj end
    local ok, t = pcall(CreateFrame, "GameTooltip", "CTProbeGapTip", UIParent, "GameTooltipTemplate")
    if ok and type(t) == "table" then tipObj = t end
    return tipObj
end
-- Runs fn in pcall for a timer callback of an async reader: an error finishes the reading with the error text.
local function later(finish, fn)
    return function()
        local ok, err = pcall(fn)
        if not ok then finish({ err = G.text(tostring(err)) }) end
    end
end

-- I3 (scene, MERCHANT_SHOW): CanMerchantRepair, GetRepairAllCost (a price, never GetMoney) and GetInventoryItemDurability of each slot.
-- Variant "repair" at a vendor that can repair (a later visit with nothing to repair keeps the first reading), "norepair" otherwise.
G.scene("I3", { events = { "MERCHANT_SHOW" }, read = function()
    local can = G.ret("CanMerchantRepair")
    local out = { canRepair = can, cost = G.ret("GetRepairAllCost"), slots = {}, damaged = 0 }
    local dur = G.resolve("GetInventoryItemDurability")
    if type(dur) == "function" then
        for slot = 1, 19 do
            local ok, cur, max = pcall(dur, slot)
            if ok and type(cur) == "number" then
                out.slots[slot] = { cur, max }
                if type(max) == "number" and cur < max then out.damaged = out.damaged + 1 end
            end
        end
    else out.slots = { missing = true } end
    if can.v and can.v[1] == true then
        local cost = out.cost.v and out.cost.v[1]
        if G.has("I3", "repair") and not (type(cost) == "number" and cost > 0) then return nil end
        return "repair", out
    end
    return "norepair", out
end })

-- I4 (async): GetItemInfo and GetItemInfoInstant for ids that do not exist, then RequestLoadItemDataByID and the events that follow
-- (ITEM_DATA_LOAD_RESULT with false, GET_ITEM_INFO_RECEIVED), kept for 4 seconds.
G.async("I4", function(finish)
    local BAD = 999999999
    local out = { events = {}, answers = {} }
    local tries = { big = BAD, zero = 0, negative = -1, link = "item:" .. BAD, text = "notanitem" }
    for label, id in pairs(tries) do
        out.answers[label] = {
            info = G.ret("C_Item.GetItemInfo", id), globalInfo = G.ret("GetItemInfo", id),
            instant = G.ret("C_Item.GetItemInfoInstant", id), globalInstant = G.ret("GetItemInfoInstant", id),
        }
    end
    out.answers.nilId = { info = G.ret("C_Item.GetItemInfo", nil), instant = G.ret("C_Item.GetItemInfoInstant", nil) }
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "ITEM_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED" }) do pcall(f.RegisterEvent, f, e) end
    f:SetScript("OnEvent", function(_, e, id, ok)
        if id == BAD and #out.events < 20 then out.events[#out.events + 1] = { event = e, success = G.keep(ok), time = round(GetTime and GetTime() or 0) } end
    end)
    out.request = G.ret("C_Item.RequestLoadItemDataByID", BAD)
    C_Timer.After(4, later(finish, function()
        pcall(f.UnregisterAllEvents, f)
        f:SetScript("OnEvent", nil)
        finish(out)
    end))
end)

-- I6 (collect stage "itemfields"): GetItemInfo of every item id already saved in CTProbeDB.harvest.items, in parts of 20000 ids, a few
-- hundred a frame (requests paced on Forever, see fieldPace). Writes G.put("I6", { fields, items, complete }) with items[id] = a row string (ns.packRow) of { b = bind type (14), p = sell price (11), s = stack (8),
-- l = min level (5), x = expansion (15), t = set id (16), r = crafting reagent (1 or 0) (17) }. An id with no answer is asked for again
-- once at the end of its part.
local FIELD_PART, FIELD_FRAME = 20000, 300
local FIELD_KEYS = "b=bind type, p=sell price, s=stack size, l=min level, x=expansion id, t=set id, r=crafting reagent (1 or 0)"
local function itemIds()
    local items = CTProbeDB and CTProbeDB.harvest and CTProbeDB.harvest.items
    local ids = {}
    if type(items) == "table" then for id in pairs(items) do if type(id) == "number" then ids[#ids + 1] = id end end end
    table.sort(ids)
    return ids
end
local function readFields(id)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    if type(get) ~= "function" then return nil end
    local r = pack(pcall(get, id))
    if not (r[1] and type(r[2]) == "string") then return nil end
    local function n(v) if type(v) == "boolean" then return v and 1 or 0 end if type(v) == "number" then return v end end
    return { b = n(r[15]), p = n(r[12]), s = n(r[9]), l = n(r[6]), x = n(r[16]), t = n(r[17]), r = n(r[18]) }
end
-- Item data is static, so one character's complete reading serves the whole build: the stage is skipped when any character of this build has it.
-- The part count (parts) looks at the other characters only, so it does not shrink in the middle of a run when this character completes it.
local function fieldsComplete(otherOnly)
    local b = CTProbeDB and CTProbeDB.gaps and CTProbeDB.gaps[G.build()]
    local mine = otherOnly and G.charKey()
    for key, recs in pairs(b or {}) do
        local r = key ~= mine and type(recs) == "table" and recs.I6
        if type(r) == "table" and type(r.v) == "table" and r.v.complete == true then return true end
    end
    return false
end
-- Item requests are paced like the v18 harvest (CTProbe.lua itemPace) on Forever, where a flood of them crashed the client: 100 a frame and at most
-- 1,000 waiting for an answer; answers that stay away for 3 s stop holding the stage back. Era asks without a limit.
local function fieldPace()
    local _, _, _, toc = GetBuildInfo()
    if (tonumber(toc) or 0) >= 16000 then return 100, 1000 end
end
local fieldRun, fieldEvents -- the running part: { items, pending, n }; the answers of the item events go there
local function packField(e) return ns.packRow and ns.packRow(e) or e end
local function itemFieldsStage(st, done, again)
    if not st.pos and fieldsComplete() then if ns.say then ns.say("gaps: I6 is complete for this build, the item fields stage is skipped") end; done(true) return end
    local ids = itemIds()
    local rec = G.db().I6
    if not st.pos or not (rec and type(rec.v) == "table" and type(rec.v.items) == "table") then
        G.put("I6", { fields = FIELD_KEYS, items = {} })
        st.pos = st.pos or 1
    end
    local items = G.db().I6.v.items
    local stop = math.min(st.pos + FIELD_PART - 1, #ids)
    local missed = {}
    local request = C_Item and C_Item.RequestLoadItemDataByID
    local perFrame, maxPending = fieldPace()
    local run = { pending = {}, n = 0 }
    fieldRun = run
    if not fieldEvents then
        fieldEvents = CreateFrame("Frame")
        for _, ev in ipairs({ "ITEM_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED" }) do pcall(fieldEvents.RegisterEvent, fieldEvents, ev) end
        fieldEvents:SetScript("OnEvent", function(_, _, id, ok)
            local r = fieldRun
            if r and type(id) == "number" and r.pending[id] then
                r.pending[id] = nil; r.n = r.n - 1
                local e = ok ~= false and readFields(id)
                if e and r.items then r.items[id] = packField(e) end
            end
        end)
    end
    run.items = items
    local function finish()
        run.items = nil
        if st.pos > #ids then
            local r = G.db().I6
            if type(r) == "table" and type(r.v) == "table" then r.v.complete = true end
            st.pos = nil; done()
        else again() end
    end
    local function retry()
        for _, id in ipairs(missed) do if items[id] == nil then local e = readFields(id); if e then items[id] = packField(e) end end end
        finish()
    end
    local settled, lastN = 0, nil
    local function settle() -- the end of a part: wait for the answers still out, or 3 s without one
        if run.n <= 0 or settled >= 3 then retry() return end
        if lastN and run.n < lastN then settled = 0 else settled = settled + 1 end
        lastN = run.n
        C_Timer.After(1, settle)
    end
    local waited, waitN = 0, 0
    local function slice()
        if maxPending and run.n >= maxPending then -- wait for answers before the next burst; silence for 3 s lets go of the ones out
            if run.n < waitN then waited = 0 end
            waitN = run.n
            waited = waited + 1
            if waited >= 15 then run.pending = {}; run.n = 0; waited = 0 else C_Timer.After(0.2, slice) return end
        end
        waited = 0
        local last = math.min(st.pos + FIELD_FRAME - 1, stop)
        local asked = 0
        local i = st.pos
        while i <= last do
            local id = ids[i]
            local e = readFields(id)
            if e then items[id] = packField(e)
            else
                missed[#missed + 1] = id
                if type(request) == "function" and pcall(request, id) and not run.pending[id] then run.pending[id] = true; run.n = run.n + 1 end
                asked = asked + 1
            end
            i = i + 1
            if perFrame and asked >= perFrame then break end
        end
        st.pos = i
        if st.pos <= stop then C_Timer.After(0, slice)
        elseif #missed > 0 then if maxPending then settle() else C_Timer.After(2, retry) end
        else finish() end
    end
    slice()
end
-- Manual I6 only. Keep an incomplete scan outside gaps so it cannot replace
-- a complete reading. No inventory, harvest, collect or automatic login path.
function G.refreshItems()
    local scope = ns.itemScope
    local build = G.refreshBuild()
    if not build or not scope or scope.build ~= "1.60.1.71346" then
        ns.say("I6: different build from the bundled item list")
        return
    end
    local ids = {}
    for first, last in scope.ranges:gmatch("(%d+)%-(%d+)") do
        first, last = tonumber(first), tonumber(last)
        if first <= (ids[#ids] or 0) or last < first or last - first >= scope.count then
            ns.say("I6: invalid item list")
            return
        end
        for id = first, last do ids[#ids+1] = id end
    end
    if #ids == 0 or #ids ~= scope.count then ns.say("I6: incomplete item list") return end
    G.db()
    for _, rows in pairs(CTProbeDB.gaps[build]) do
        if rows.I6 and G.DONE.I6(rows.I6) then
            ns.say("I6: this build already has a completed reading")
            return
        end
    end
    local scan = CTProbeDB.itemRefresh
    if type(scan) ~= "table" or scan.build ~= build or type(scan.items) ~= "table" then
        scan = { build = build, items = {} }
        CTProbeDB.itemRefresh = scan
    end
    local items = {}
    local pos, pending, attempt = 1, {}, 0
    local nextReport, paused = GetTime() + 15, false
    local function progress(stopped)
        local state = stopped and "Paused" or InCombatLockdown() and "Paused for combat"
            or pending[1] and ("Waiting for item " .. pending[1]) or "Scanning"
        local hint = stopped and "/reload to save, then /ctp gaps items to resume" or "/ctp gaps stop to pause"
        ns.say(("I6: %d of %d items checked. %s. %s"):format(pos - 1 - #pending, #ids, state, hint))
        nextReport = GetTime() + 15
    end
    local function slice()
        if G.itemScan ~= progress then return end
        if G.refreshBuild() ~= build then G.itemScan = nil; ns.say("I6: build changed. Scan stopped"); return end
        local combat = InCombatLockdown() and true or false
        if combat ~= paused or (not combat and GetTime() >= nextReport) then progress() end
        paused = combat
        if combat then C_Timer.After(1, slice) return end
        -- No more than eight IDs in flight. Never release another batch
        -- while the client still owes a reply to this one.
        if #pending == 0 then
            attempt = 0
            local stop = math.min(#ids, pos + 255)
            while pos <= stop and #pending < 8 do
                local id = ids[pos]
                local saved = scan.items[id]
                local fields = type(saved) == "string" and ns.unpackRow(saved)
                if type(fields) == "table" and next(fields) then items[id] = saved
                else pending[#pending+1] = id end
                pos = pos + 1
            end
        end
        for i = #pending, 1, -1 do
            local id = pending[i]
            local row = readFields(id)
            if row and next(row) then
                items[id] = packField(row)
                scan.items[id] = items[id]
                table.remove(pending, i)
            elseif attempt == 0 and C_Item and C_Item.RequestLoadItemDataByID then
                pcall(C_Item.RequestLoadItemDataByID, id)
            end
        end
        if #pending > 0 then
            attempt = attempt + 1
            if attempt <= 4 then C_Timer.After(attempt * 0.4, slice) return end
            G.itemScan = nil
            ns.say("I6: waiting for item " .. pending[1] .. ". /reload to save, then /ctp gaps items to resume")
        elseif pos <= #ids then
            C_Timer.After(0.05, slice)
        else
            G.itemScan = nil
            G.put("I6", { fields = FIELD_KEYS, items = items, complete = true })
            CTProbeDB.itemRefresh = nil
            ns.say("I6: " .. #ids .. " items complete. /reload to save")
        end
    end
    G.itemScan = progress
    ns.say("I6: checking " .. #ids .. " items. Combat pauses the scan. /ctp gaps stop to pause")
    slice()
end

G.itemFieldsStage = { "itemfields", itemFieldsStage, part = true, parts = function() return fieldsComplete(true) and 0 or math.max(1, math.ceil(#itemIds() / FIELD_PART)) end }
if ns.addCollectStage then ns.addCollectStage(G.itemFieldsStage) end

-- I7 (scene, BANKFRAME_OPENED and the Forever interaction event for the banker): GetNumBankSlots, GetContainerNumSlots(-1 .. 20) and,
-- where C_Bank exists, CanViewBank, FetchNumPurchasedBankTabs, HasMaxBankTabs and the field names of FetchPurchasedBankTabData for each
-- Enum.BankType. Counts and field names only: tab names are player text. The variant is the event.
local function readBank()
    local out = { numBankSlots = cnt("GetNumBankSlots"), containers = {}, types = {} }
    for bag = -1, 20 do
        local ok, n = raw("C_Container.GetContainerNumSlots", bag)
        if not ok then ok, n = raw("GetContainerNumSlots", bag) end
        out.containers[tostring(bag)] = ok and G.keep(n) or { missing = true }
    end
    local bt = G.resolve("Enum.BankType")
    if type(bt) == "table" then
        for name, value in pairs(bt) do
            local e = { value = G.keep(value), canView = G.ret("C_Bank.CanViewBank", value), tabs = G.ret("C_Bank.FetchNumPurchasedBankTabs", value),
                maxTabs = G.ret("C_Bank.HasMaxBankTabs", value) }
            local ok, data = raw("C_Bank.FetchPurchasedBankTabData", value)
            if ok and type(data) == "table" then e.tabData = { count = #data, fields = shape(data[1]) } elseif not ok then e.tabData = { missing = true } end
            out.types[tostring(name)] = e
        end
    else out.types = { missing = true } end
    return out
end
G.scene("I7", { events = { "BANKFRAME_OPENED", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" }, read = function(e, kind)
    if e == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
        local banker = G.resolve("Enum.PlayerInteractionType.Banker")
        if kind == nil or kind ~= banker then return nil end
    end
    local out = readBank()
    out.eventArg = G.keep(kind)
    return e, out
end })

-- I9 (scene, LOOT_READY, LOOT_OPENED, LOOT_SLOT_CLEARED, LOOT_CLOSED): GetNumLootItems, per slot GetLootSlotType and GetLootSlotInfo
-- (item names are game text), and the order of the events with their arguments. Variants "ready" and "opened" (the first window with an
-- item), "order" (written when the window closes).
local lootSeq = {}
local function lootSlots()
    local out = { num = cnt("GetNumLootItems"), slots = {} }
    local n = out.num.v and out.num.v[1]
    if type(n) == "number" then
        for i = 1, math.min(n, 16) do
            out.slots[i] = { type = G.ret("GetLootSlotType", i), info = G.retText("GetLootSlotInfo", i), has = G.ret("LootSlotHasItem", i) }
        end
    end
    out.method = G.ret("GetLootMethod")
    return out, n
end
local function sameLootValue(a, b)
    if a == b then return true end
    if type(a) ~= "table" or type(b) ~= "table" then return false end
    for key, value in pairs(a) do
        if not sameLootValue(value, b[key]) then return false end
    end
    for key in pairs(b) do
        if a[key] == nil then return false end
    end
    return true
end
-- Keep this shape in step with complete_loot_window in verify_addon.py.
local function completeLootWindow(window)
    local order = type(window) == "table" and window.order
    if type(order) ~= "table" or #order < 3 then return false end
    local function matches(index, event, snapshot)
        local row = order[index]
        return type(row) == "table" and row.event == event
            and type(snapshot) == "table" and snapshot.args ~= nil and snapshot.num ~= nil
            and sameLootValue(row.args, snapshot.args) and sameLootValue(row.numLoot, snapshot.num)
    end
    if not matches(1, "LOOT_READY", window.ready) or not matches(2, "LOOT_OPENED", window.opened) then return false end
    local last = order[#order]
    if type(last) ~= "table" or last.event ~= "LOOT_CLOSED" then return false end
    for i = 3, #order - 1 do
        local row = order[i]
        if type(row) ~= "table" or (row.event ~= "LOOT_SLOT_CLEARED" and row.event ~= "LOOT_SLOT_CHANGED") then return false end
    end
    return true
end
G.scene("I9", { events = { "LOOT_READY", "LOOT_OPENED", "LOOT_SLOT_CLEARED", "LOOT_SLOT_CHANGED", "LOOT_CLOSED" }, read = function(e, ...)
    -- A watch keeps ready, opened and close from the same nonempty window.
    local watch = G.watching
    if watch then
        local saved = G.db().I9
        local v = saved and saved.v
        if completeLootWindow(v) then return end
        if e == "LOOT_READY" then watch.loot = { order = {} } end
        if not watch.loot then return end
    end
    local a = pack(...)
    local row = { event = e, args = {} }
    for i = 1, a.n do row.args[i] = G.keep(a[i]) end
    row.numLoot = cnt("GetNumLootItems")
    local seq = watch and watch.loot.order or lootSeq
    if #seq < 40 then seq[#seq + 1] = row end
    if e == "LOOT_CLOSED" then
        if watch then
            local captured = watch.loot
            watch.loot = nil
            if not completeLootWindow(captured) then return end
            G.put("I9", captured.ready, "ready")
            G.put("I9", captured.opened, "opened")
        else lootSeq = {} end
        return "order", seq
    elseif e == "LOOT_READY" or e == "LOOT_OPENED" then
        local variant = e == "LOOT_READY" and "ready" or "opened"
        local out, n = lootSlots()
        out.args = row.args
        if not (type(n) == "number" and n > 0) then return nil end
        if watch then watch.loot[variant] = out; return end
        if G.has("I9", variant) then return nil end
        return variant, out
    end
end })

-- I10 (scene, ITEM_LOCK_CHANGED, ITEM_LOCKED, ITEM_UNLOCKED, CURSOR_CHANGED, CURSOR_UPDATE): the events of up to six pick-ups, each
-- a "pickup" (events less than 5 seconds apart, or while an item is held on the cursor): event name, seconds since the first, payload
-- and the item on the cursor.
-- v20: only an item lock event or a cursor that is no longer the default one starts a pick-up.
-- v21 (#462/#468): keep the burst open while an item is held so a slow drop still captures CURSOR_CHANGED(true) and every unlock;
-- also save putdownSame (dropped back on the source slot) and putdownEmpty (dropped on another slot) pointing to the same burst table
-- so trailing events on both source and target slots are kept.
local burst, burstStart, burstLast, burstSeq = 0, 0, nil, nil
local holdBag, holdSlot, itemWatch
local LOCK = { ITEM_LOCK_CHANGED = true, ITEM_LOCKED = true, ITEM_UNLOCKED = true }
G.scene("I10", { events = { "ITEM_LOCK_CHANGED", "ITEM_LOCKED", "ITEM_UNLOCKED", "CURSOR_CHANGED", "CURSOR_UPDATE" }, read = function(e, ...)
    local now = GetTime and GetTime() or 0
    local watch = G.watching
    if itemWatch ~= watch then
        itemWatch = watch
        burst, burstSeq, holdBag, holdSlot = 0, nil, nil, nil
    end
    local holding = holdBag ~= nil
    if not burstSeq or (not holding and now - burstLast > 5) then
        -- The focused replay needs the same-slot move followed by the empty-slot move.
        -- Finish trailing unlocks before ignoring later activity during this watch.
        if watch and (burst >= 2 or (burst == 0 and G.has("I10", "putdownSame")
            and G.has("I10", "putdownEmpty") and G.has("I10", "pickup2"))) then return nil end
        if not (LOCK[e] or (e == "CURSOR_CHANGED" and (...) == false)) then return nil end
        burst = burst + 1; burstStart = now; burstSeq = {}
        holdBag, holdSlot = nil, nil
    end
    burstLast = now
    if burst > 6 then return nil end
    local a = pack(...)
    local row = { event = e, t = round(now - burstStart), args = {} }
    for i = 1, a.n do row.args[i] = G.keep(a[i]) end
    local ok, kind, id = raw("GetCursorInfo")
    if ok then row.cursor = G.text(kind); row.cursorId = G.keep(id) end
    if #burstSeq < 30 then burstSeq[#burstSeq + 1] = row end
    if e == "ITEM_LOCKED" and type(a[1]) == "number" and type(a[2]) == "number" and holdBag == nil then
        holdBag, holdSlot = a[1], a[2]
    elseif e == "ITEM_UNLOCKED" and type(a[1]) == "number" and type(a[2]) == "number" and holdBag ~= nil then
        local variant = (a[1] == holdBag and a[2] == holdSlot) and "putdownSame" or "putdownEmpty"
        G.put("I10", burstSeq, variant)
        -- The same-slot unlock can precede the cursor clearing on Forever.
        if variant == "putdownSame" or not (ok and kind == "item") then holdBag, holdSlot = nil, nil end
    elseif e == "CURSOR_CHANGED" and a[1] == true and not (ok and kind == "item") then
        -- Cursor returned to default; keep holdBag/holdSlot briefly if ITEM_UNLOCKED follows in the same frame/tick.
        -- If no unlock arrived within 5s the next burst resets it anyway.
    end
    return "pickup" .. burst, burstSeq
end })

-- I12 (idle, also on the fresh character): the counts of the lists the fake client chooses as empty. Counts only, never a name.
G.idle("I12", function()
    return {
        mounts = { total = cnt("C_MountJournal.GetNumMounts"), displayed = cnt("C_MountJournal.GetNumDisplayedMounts"), ids = cnt("C_MountJournal.GetMountIDs") },
        toys = { total = cnt("C_ToyBox.GetNumTotalDisplayedToys"), learned = cnt("C_ToyBox.GetNumLearnedDisplayedToys") },
        equipmentSets = { num = cnt("C_EquipmentSet.GetNumEquipmentSets"), ids = cnt("C_EquipmentSet.GetEquipmentSetIDs") },
        lossOfControl = { count = cnt("C_LossOfControl.GetActiveLossOfControlDataCount") },
        lootHistory = { num = cnt("C_LootHistory.GetNumItems"), count = cnt("GetNumLootHistoryItems") },
        azerite = { has = cnt("C_AzeriteItem.HasActiveAzeriteItem"), essences = cnt("C_AzeriteEssence.GetMilestones") },
        scenario = { inScenario = cnt("C_Scenario.IsInScenario"), info = cnt("C_ScenarioInfo.GetScenarioInfo"), steps = cnt("C_Scenario.GetStepInfo") },
        mythicPlus = { affixes = cnt("C_MythicPlus.GetCurrentAffixes"), history = cnt("C_MythicPlus.GetRunHistory"), active = cnt("C_ChallengeMode.IsChallengeModeActive") },
        engraving = { enabled = cnt("C_Engraving.IsEngravingEnabled"), known = cnt("C_Engraving.GetNumRunesKnown"), categories = cnt("C_Engraving.GetRuneCategories", false, false) },
    }
end)

-- I13 (scene, GOSSIP_SHOW): C_GossipInfo.GetOptions (the option records, text as game text), GetAvailableQuests and GetActiveQuests
-- (counts and field names), the old gossip counts. Variant "options", "quests" or "empty".
G.scene("I13", { events = { "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL" }, read = function(event)
    local watch = G.watching
    if event == "QUEST_GREETING" or event == "QUEST_DETAIL" then
        if watch and not watch.questWindow and not G.has("I13", "quests") then
            watch.questWindow = true
            ns.say("I13: quest window opened. Still waiting for a conversation menu with quests only.")
        end
        return nil
    end
    local out = {}
    local okO, options = raw("C_GossipInfo.GetOptions")
    out.options = okO and dump(options, 6) or { missing = true }
    local okA, avail = raw("C_GossipInfo.GetAvailableQuests")
    out.available = okA and { count = type(avail) == "table" and #avail or nil, fields = type(avail) == "table" and shape(avail[1]) or nil } or { missing = true }
    local okV, active = raw("C_GossipInfo.GetActiveQuests")
    out.active = okV and { count = type(active) == "table" and #active or nil, fields = type(active) == "table" and shape(active[1]) or nil } or { missing = true }
    out.numOptions = cnt("C_GossipInfo.GetNumOptions")
    out.legacy = { options = cnt("GetNumGossipOptions"), available = cnt("GetNumGossipAvailableQuests"), active = cnt("GetNumGossipActiveQuests") }
    local text = select(2, raw("C_GossipInfo.GetText"))
    out.textLength = type(text) == "string" and #text or nil
    if watch and (not okO or type(options) ~= "table" or not okA or type(avail) ~= "table"
        or not okV or type(active) ~= "table") then return nil end
    local quests = (okA and type(avail) == "table" and #avail > 0) or (okV and type(active) == "table" and #active > 0)
    if okO and type(options) == "table" and #options > 0 then
        if quests and watch and not watch.mixedMenu and not G.has("I13", "quests") then
            watch.mixedMenu = true
            ns.say("I13: quests with dialogue choices count as an options menu.")
        end
        return "options", out
    end
    if quests then return "quests", out end
    return "empty", out
end })

-- I14 (Forever): C_Item.CanScrapItem and C_Item.IsBoundToAccountUntilEquip of every bag item's ItemLocation (bags 0 to 5). Counts only.
-- Read without the scrapping machine: Forever has no machine in the world, and both calls take only an ItemLocation.
G.idle("I14", function()
    local out = { slots = 0, items = 0, scrappable = 0, notScrappable = 0, scrapNil = 0, accountUntilEquip = 0, accountNil = 0, errors = 0 }
    local ILM = G.resolve("ItemLocation")
    local create = type(ILM) == "table" and ILM.CreateFromBagAndSlot
    if type(create) ~= "function" then out.noItemLocation = true return out end
    for bag = 0, 5 do
        local ok, n = raw("C_Container.GetContainerNumSlots", bag)
        if ok and type(n) == "number" then
            for slot = 1, n do
                out.slots = out.slots + 1
                local okL, loc = pcall(create, ILM, bag, slot)
                if okL then
                    local _, exists = raw("C_Item.DoesItemExist", loc)
                    if exists then
                        out.items = out.items + 1
                        local okS, can = raw("C_Item.CanScrapItem", loc)
                        if not okS then out.errors = out.errors + 1
                        elseif can == true then out.scrappable = out.scrappable + 1
                        elseif can == false then out.notScrappable = out.notScrappable + 1
                        else out.scrapNil = out.scrapNil + 1 end
                        local okB, acc = raw("C_Item.IsBoundToAccountUntilEquip", loc)
                        if okB and acc == true then out.accountUntilEquip = out.accountUntilEquip + 1
                        elseif not okB or acc == nil then out.accountNil = out.accountNil + 1 end
                    end
                else out.errors = out.errors + 1 end
            end
        end
    end
    return out
end)

-- I15 (idle): C_NamePlate.GetNamePlateSize (and the enemy and friendly sizes) and the name plate CVars with their defaults (GetCVar and
-- GetCVarDefault read only).
G.idle("I15", function()
    local out = { size = G.ret("C_NamePlate.GetNamePlateSize"), enemy = G.ret("C_NamePlate.GetNamePlateEnemySize"),
        friendly = G.ret("C_NamePlate.GetNamePlateFriendlySize"), cvars = {} }
    for _, name in ipairs({ "nameplateGlobalScale", "nameplateMinScale", "nameplateMaxScale", "nameplateSelectedScale", "nameplateLargerScale",
        "nameplateMaxDistance", "nameplateMinAlpha", "nameplateMaxAlpha", "nameplateOtherTopInset", "nameplateOtherBottomInset",
        "nameplateHorizontalScale", "nameplateVerticalScale", "NamePlateHorizontalScale", "NamePlateVerticalScale", "nameplateShowAll",
        "nameplateShowEnemies", "nameplateShowFriends", "UnitNameplateShowAll", "nameplateMotion" }) do
        out.cvars[name] = { value = G.retText("GetCVar", name), default = G.retText("GetCVarDefault", name) }
    end
    return out
end)

-- I16 (idle): C_Calendar.GetMonthInfo (the record), GetNumDayEvents (a count) and the pet journal counts C_PetJournal.GetNumPetSources.
G.idle("I16", function()
    local okM, month = raw("C_Calendar.GetMonthInfo")
    return {
        month = okM and dump({ month }, 1) or { missing = true },
        monthRaw = G.ret("C_Calendar.GetMonthInfo", 0).err and G.ret("C_Calendar.GetMonthInfo", 0) or nil,
        dayEvents = cnt("C_Calendar.GetNumDayEvents", 0, 1),
        petSources = cnt("C_PetJournal.GetNumPetSources"),
        petTypes = cnt("C_PetJournal.GetNumPetTypes"),
        numPets = cnt("C_PetJournal.GetNumPets"),
    }
end)

-- I17 (async, Forever). The value is { closed = reading, open = reading }.
-- closed (v19): with Edit Mode closed, C_EncounterTimeline.AddEditModeEvents, then GetEventList and GetEventInfo of each event (a record, text
-- as game text), then CancelEditModeEvents to undo it. Read once.
-- open (v20): v19 read 0 from AddEditModeEvents and no event. Blizzard's Encounter Timeline adds the Edit Mode events itself while Edit Mode
-- is open (Blizzard_EncounterTimeline/EncounterTimeline.lua, StartEditModeEvents), so with Edit Mode open the reader only reads the list,
-- waiting up to 10 tenths of a second for it, and the visibility CVars. With Edit Mode closed and the closed reading saved, it waits.
local function timelineList()
    local okL, list = raw("C_EncounterTimeline.GetEventList")
    local events = {}
    if okL and type(list) == "table" then
        for i = 1, math.min(#list, 6) do
            local ok, info = raw("C_EncounterTimeline.GetEventInfo", list[i])
            events[i] = ok and dump({ info }, 1).rows[1] or { missing = true }
        end
    end
    return okL and { count = type(list) == "table" and #list or nil } or { missing = true }, events
end
local function editModeOpen()
    local f = rawget(_G, "EditModeManagerFrame")
    return type(f) == "table" and type(f.IsShown) == "function" and f:IsShown() and true or false
end
G.async("I17", function(finish)
    local ET = G.resolve("C_EncounterTimeline")
    if type(ET) ~= "table" or type(ET.AddEditModeEvents) ~= "function" then finish({ missing = true }) return end
    local prev = G.db().I17
    prev = type(prev) == "table" and type(prev.v) == "table" and prev.v or nil
    local closed = prev and (prev.closed or (prev.add and prev)) or nil -- a v19 value is the closed reading itself
    if editModeOpen() then
        local tries = 0
        local function readOpen()
            tries = tries + 1
            local list, events = timelineList()
            if (list.count or 0) == 0 and tries < 10 then C_Timer.After(0.1, later(finish, readOpen)) return end
            local cvars = {}
            for _, name in pairs(type(rawget(_G, "EncounterTimelineVisibilityCVars")) == "table" and EncounterTimelineVisibilityCVars or {}) do
                if type(name) == "string" then cvars[name] = G.retText("C_CVar.GetCVar", name) end
            end
            if (list.count or 0) > 0 then ns.say("gaps: I17 timeline events read with Edit Mode open")
            else ns.say("gaps: I17 no timeline events with Edit Mode open (the timeline may be turned off); saved the settings") end
            finish({ closed = closed, open = { list = list, events = events, tries = tries, cvars = cvars } })
        end
        readOpen()
        return
    end
    if closed then ns.say("gaps: I17 needs Edit Mode open: open it and wait 2 seconds") finish(G.WAIT) return end
    local out = { add = G.ret("C_EncounterTimeline.AddEditModeEvents") }
    -- The events are read and cancelled in the same call when the list is already there, so no frame draws them; otherwise one frame is waited.
    local function read()
        local okL, list = raw("C_EncounterTimeline.GetEventList")
        out.list = okL and { count = type(list) == "table" and #list or nil } or { missing = true }
        out.events = {}
        if okL and type(list) == "table" then
            for i = 1, math.min(#list, 6) do
                local ok, info = raw("C_EncounterTimeline.GetEventInfo", list[i])
                out.events[i] = ok and dump({ info }, 1).rows[1] or { missing = true }
            end
        end
        out.cancel = G.ret("C_EncounterTimeline.CancelEditModeEvents")
        finish({ closed = out, open = prev and prev.open })
    end
    local okNow, now = raw("C_EncounterTimeline.GetEventList")
    if okNow and type(now) == "table" and #now > 0 then read() else out.waitedAFrame = true; C_Timer.After(0, later(finish, read)) end
end)

-- v20: opening Edit Mode reads I17 by itself half a second later (Blizzard_EditMode EditModeManager.lua fires EventRegistry "EditMode.Enter"),
-- when the scenes are on, so the player types nothing while Edit Mode is open.
G.onScenes(function()
    if type(EventRegistry) ~= "table" or type(EventRegistry.RegisterCallback) ~= "function" or G.client() ~= "forever" then return end
    EventRegistry:RegisterCallback("EditMode.Enter", function()
        local function enabled()
            if not CTProbeDB or not CTProbeDB.gapsScenes or G.batch then return false end
            local saved = G.db().I17
            return not (saved and saved.v and saved.v.readOnly)
        end
        if enabled() then
            C_Timer.After(0.5, function()
                if enabled() then G.idleStage(function() end, { "I17" }) end
            end)
        end
    end, G)
end)

-- I18 (scene, MIRROR_TIMER_START): the event payload, GetMirrorTimerInfo(1 to 3) and GetMirrorTimerProgress of the timer. The variant is
-- the timer token (BREATH, EXHAUSTION, FEIGNDEATH) or "timer".
G.scene("I18", { events = { "MIRROR_TIMER_START" }, read = function(_, timer, value, maxValue, scale, paused, label)
    local out = { args = { G.keep(timer), G.keep(value), G.keep(maxValue), G.keep(scale), G.keep(paused), G.text(label) }, info = {} }
    for i = 1, 3 do out.info[i] = G.retText("GetMirrorTimerInfo", i) end
    out.progress = G.ret("GetMirrorTimerProgress", timer)
    local variant = type(timer) == "string" and timer:find("^%u+$") and timer or "timer"
    return variant, out
end })

-- T1 (async): GameTooltip:GetAnchorType before any use, the probe's own fresh tooltip (before and after SetOwner), GetPadding, and
-- FadeOut: is the tooltip still shown at once, and 2 seconds later.
G.async("T1", function(finish)
    local t = ownTip()
    local out = { gameTooltipAnchor = method(GameTooltip, "GetAnchorType") }
    if not t then out.noTooltip = true finish(out) return end
    out.freshAnchor = method(t, "GetAnchorType")
    out.freshPadding = method(t, "GetPadding")
    out.gameTooltipPadding = method(GameTooltip, "GetPadding")
    method(t, "SetOwner", false, UIParent, "ANCHOR_RIGHT")
    out.ownedAnchor = method(t, "GetAnchorType")
    out.ownedPadding = method(t, "GetPadding")
    method(t, "AddLine", false, "CTProbe", 1, 1, 1)
    method(t, "Show", false)
    out.beforeFade = { shown = method(t, "IsShown"), alpha = method(t, "GetAlpha") }
    out.fadeOut = method(t, "FadeOut")
    out.atOnce = { shown = method(t, "IsShown"), alpha = method(t, "GetAlpha") }
    C_Timer.After(2, later(finish, function()
        out.later = { shown = method(t, "IsShown"), alpha = method(t, "GetAlpha") }
        method(t, "Hide", false)
        finish(out)
    end))
end)

-- T2 (idle): what the tooltip does with nothing to show: SetHyperlink and SetItemByID of an item that is not cached (999999 range),
-- SetInventoryItem of an empty slot, SetBagItem of a bag that does not exist, SetSpellByID of an id that does not exist, SetUnit of a
-- unit token with no unit (target, else focus). Each: what the call returned, an error, NumLines, GetItem.
local function probeSet(t, name, ...)
    if type(t[name]) ~= "function" then return { missing = true } end
    pcall(t.SetOwner, t, UIParent, "ANCHOR_NONE")
    pcall(t.ClearLines, t)
    local out = method(t, name, true, ...)
    local ok, n = pcall(t.NumLines, t)
    out.numLines = ok and G.keep(n) or nil
    local gi = pack(pcall(t.GetItem, t))
    out.getItem = gi[1] and { n = gi.n - 1, hasName = gi[2] ~= nil, hasLink = gi[3] ~= nil } or { err = G.text(tostring(gi[2])) }
    local gs = pack(pcall(t.GetSpell, t))
    out.getSpell = gs[1] and { n = gs.n - 1, hasName = gs[2] ~= nil, hasId = gs[3] ~= nil } or { missing = true }
    return out
end
G.idle("T2", function()
    local t = ownTip()
    if not t then return { noTooltip = true } end
    local out = {}
    out.uncachedLink = probeSet(t, "SetHyperlink", "item:9999999")
    out.uncachedItemId = probeSet(t, "SetItemByID", 9999999)
    if G.batch then pcall(t.Hide, t); return out end
    local empty
    for slot = 1, 19 do
        local ok, id = raw("GetInventoryItemID", "player", slot)
        if ok and id == nil then empty = slot break end
    end
    out.emptySlot = empty and probeSet(t, "SetInventoryItem", "player", empty) or { skipped = true }
    out.missingBag = probeSet(t, "SetBagItem", 99, 1)
    out.missingSpell = probeSet(t, "SetSpellByID", 999999999)
    local unit
    for _, u in ipairs({ "target", "focus" }) do
        local ok, exists = raw("UnitExists", u)
        if ok and not exists then unit = u break end
    end
    out.emptyUnit = unit and probeSet(t, "SetUnit", unit) or { skipped = true }
    out.emptyUnitToken = unit
    return out
end)

-- T3 (idle): the lines of the tooltips for gear (SetInventoryItem of the first 4 worn items), a bag item (SetBagItem of the first 2 in
-- bags 0 to 4), spells (SetSpellByID 1459 and 2061) and an aura (SetUnitAura or SetUnitBuff on "player", index 1): line count, per
-- line the left and right text (game text) and their colours. Never SetUnit("player"). A line in angle brackets is redacted.
local function tipOf(t, name, ...)
    if type(t[name]) ~= "function" then return { missing = true } end
    pcall(t.SetOwner, t, UIParent, "ANCHOR_NONE")
    pcall(t.ClearLines, t)
    local r = pack(pcall(t[name], t, ...))
    local out = tipLines(t)
    out.ret = r[1] and G.keep(r[2]) or nil
    if not r[1] then out.err = G.text(tostring(r[2])) end
    return out
end
local function publicTip(t, name, ...)
    t:SetOwner(UIParent, "ANCHOR_NONE")
    t:ClearLines()
    local first = t[name](t, ...)
    local row = tipLines(t, 12, true)
    if not row or not row.lines[1].left then return end
    if issecretvalue and issecretvalue(first) then return end
    if first ~= nil and type(first) ~= "boolean" then return end
    row.ret = first
    return row
end

-- Keep only line presence, count, colour and a boolean result. Quality and
-- dispel presence are independent inputs for the offline title checks.
local function readPublicTooltip(t)
    local gear, bags = {}, {}
    for slot = 1, 19 do
        local ok, quality = raw("GetInventoryItemQuality", "player", slot)
        if ok and type(quality) == "number" and quality >= 0 and quality <= 8 and quality % 1 == 0 then
            gear[#gear + 1] = { slot = slot, quality = quality }
            if #gear == 4 then break end
        end
    end
    local okN, slots = raw("C_Container.GetContainerNumSlots", 0)
    if okN and type(slots) == "number" then
        for slot = 1, math.min(slots, 16) do
            local ok, info = raw("C_Container.GetContainerItemInfo", 0, slot)
            local quality = ok and type(info) == "table" and info.quality
            if type(quality) == "number" and quality >= 0 and quality <= 8 and quality % 1 == 0 then
                bags[#bags + 1] = { slot = slot, quality = quality }
                if #bags == 2 then break end
            end
        end
    end
    local ok, aura = raw("C_UnitAuras.GetAuraDataByIndex", "player", 1, "HELPFUL")
    if #gear < 4 or #bags < 2 or not ok or type(aura) ~= "table" then return end
    local hasDispel = type(aura.dispelName) == "string" and aura.dispelName ~= ""
    local out = { gear = {}, bags = {}, spells = {}, aura = {} }
    for _, item in ipairs(gear) do
        local row = publicTip(t, "SetInventoryItem", "player", item.slot)
        if not row then return end
        row.quality = item.quality
        out.gear[tostring(item.slot)] = row
    end
    for _, item in ipairs(bags) do
        local row = publicTip(t, "SetBagItem", 0, item.slot)
        if not row then return end
        row.quality = item.quality
        out.bags["0:" .. item.slot] = row
    end
    for _, id in ipairs({ 1459, 2061 }) do
        local row = publicTip(t, "SetSpellByID", id)
        if not row then return end
        out.spells[tostring(id)] = row
    end
    out.aura.unitAura = publicTip(t, "SetUnitAura", "player", 1, "HELPFUL")
    out.aura.unitBuff = publicTip(t, "SetUnitBuff", "player", 1)
    if not out.aura.unitAura or not out.aura.unitBuff then return end
    out.aura.unitAura.hasDispel, out.aura.unitBuff.hasDispel = hasDispel, hasDispel
    return out
end

function G.publicTooltip()
    local t = ownTip()
    if not t then return G.WAIT end
    local ok, out = pcall(readPublicTooltip, t)
    pcall(t.Hide, t)
    return ok and out or G.WAIT
end

G.idle("T3", function(public)
    if public then return G.publicTooltip() end
    local t = ownTip()
    if not t then return { noTooltip = true } end
    local out = { gear = {}, bags = {}, spells = {}, aura = {} }
    local n = 0
    for slot = 1, 19 do
        local ok, id = raw("GetInventoryItemID", "player", slot)
        if ok and id ~= nil and n < 4 then n = n + 1; out.gear[tostring(slot)] = tipOf(t, "SetInventoryItem", "player", slot) end
    end
    local found = 0
    for bag = 0, 4 do
        local okN, slots = raw("C_Container.GetContainerNumSlots", bag)
        if okN and type(slots) == "number" then
            for slot = 1, slots do
                local ok, info = raw("C_Container.GetContainerItemInfo", bag, slot)
                if ok and info ~= nil and found < 2 then found = found + 1; out.bags[bag .. ":" .. slot] = tipOf(t, "SetBagItem", bag, slot) end
            end
        end
    end
    for _, id in ipairs({ 1459, 2061 }) do out.spells[tostring(id)] = tipOf(t, "SetSpellByID", id) end
    out.aura.unitAura = tipOf(t, "SetUnitAura", "player", 1, "HELPFUL")
    out.aura.unitBuff = tipOf(t, "SetUnitBuff", "player", 1)
    return out
end)

-- T4 (async): the TooltipDataProcessor post calls (Enum.TooltipDataType.Item) the probe's own tooltip runs for SetHyperlink("item:6948"),
-- then after RefreshData (counts), 1.5 seconds each. Without TooltipDataProcessor the reading holds only which methods exist.
local postCalls, postHooked = 0, false
G.async("T4", function(finish)
    local t = ownTip()
    local TDP = G.resolve("TooltipDataProcessor")
    local out = { hasProcessor = type(TDP) == "table", refreshData = t and type(t.RefreshData) == "function", gameTooltipRefreshData = type(GameTooltip) == "table" and type(GameTooltip.RefreshData) == "function" }
    if not t then out.noTooltip = true finish(out) return end
    local itemType = G.resolve("Enum.TooltipDataType.Item")
    if type(TDP) == "table" and type(TDP.AddTooltipPostCall) == "function" and not postHooked then
        postHooked = true
        out.addPostCall = G.errText(TDP.AddTooltipPostCall, itemType or 0, function(tooltip) if tooltip == t then postCalls = postCalls + 1 end end)
    end
    pcall(t.SetOwner, t, UIParent, "ANCHOR_NONE")
    postCalls = 0
    out.setHyperlink = method(t, "SetHyperlink", false, "item:6948")
    C_Timer.After(1.5, later(finish, function()
        out.afterSet = postCalls
        out.linesAfterSet = tipLines(t, 3).numLines
        out.refresh = method(t, "RefreshData")
        C_Timer.After(1.5, later(finish, function()
            out.afterRefresh = postCalls
            out.linesAfterRefresh = tipLines(t, 3).numLines
            method(t, "Hide", false)
            finish(out)
        end))
    end))
end)

-- I19 (idle): C_Item.ItemHasRange (and the old global) for a bow (2504), a gun (2508), a wand (11287), a sword (25), a mace (36) and a
-- potion (118), by item id and by "item:id", with the class and subclass ids from GetItemInfoInstant.
G.idle("I19", function()
    local out = {}
    for label, id in pairs({ bow = 2504, gun = 2508, wand = 11287, sword = 25, mace = 36, potion = 118 }) do
        local ok, _, _, _, _, _, class, sub = pcall(GetItemInfoInstant or C_Item.GetItemInfoInstant, id)
        out[label] = { id = id, class = ok and G.keep(class) or nil, subClass = ok and G.keep(sub) or nil,
            byId = G.ret("C_Item.ItemHasRange", id), byLink = G.ret("C_Item.ItemHasRange", "item:" .. id), legacy = G.ret("ItemHasRange", id) }
    end
    return out
end)

-- I20 (async): the link GetItemInfo builds for a sample of item ids of each quality (item data is requested first, read 1.5 seconds
-- later): link text with the item id replaced by ID, the field count and the quality colour.
G.async("I20", function(finish)
    local ids = { 6948, 2589, 2592, 118, 25, 2504, 4540, 1210, 1206, 12404, 14047, 6265, 12940, 12939, 13262, 19019, 17182, 7005 }
    local request = C_Item and C_Item.RequestLoadItemDataByID
    local batch = G.batch
    local function interrupted()
        return batch and (G.batch ~= batch or G.pendingBatch ~= finish or InCombatLockdown())
    end
    local function readLinks()
        if interrupted() then finish(nil) return end
        local out = { samples = {}, missing = 0 }
        local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
        for _, id in ipairs(ids) do
            local ok, name, link, quality = pcall(get, id)
            if ok and type(link) == "string" then
                local _, colons = link:gsub(":", "")
                out.samples[#out.samples + 1] = { quality = G.keep(quality), colons = colons, colour = link:match("^|c(%x%x%x%x%x%x%x%x)"),
                    link = G.text((link:gsub("item:" .. id, "item:ID"))) }
            else out.missing = out.missing + 1 end
        end
        finish(out)
    end
    local function readLater() C_Timer.After(1.5, later(finish, readLinks)) end
    if G.pendingBatch == finish and type(request) == "function" then
        local index = 1
        local function step()
            if interrupted() then finish(nil) return end
            pcall(request, ids[index])
            index = index + 1
            if ids[index] then C_Timer.After(0, step) else readLater() end
        end
        step()
    else
        if type(request) == "function" then for _, id in ipairs(ids) do pcall(request, id) end end
        readLater()
    end
end)
