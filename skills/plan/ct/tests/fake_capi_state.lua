-- Offline level 9 (feat/bar-capi, second file): C_* functions that keep a list or a flag a test can fill (st.capi.set / ctx.state), or that
-- read the character state (tests/fake_character.lua) and the harvested maps. Every area is empty or off by default, as for an idle character.
-- return function(env) -> defs; env.capiSources[path] = "capi-state" (modeled). Areas it adds to st.capi.set:
--   mounts, equipmentSets, lossOfControl, lootHistory, engravings, keystone, challenge, azerite, scenario, bnet, areas, mapGroups, tracking,
--   toyBox, restrictions, secrets, flags, overlays, summons, petSpells, zonePvP, editMode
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
    local function copy(t) if type(t) ~= "table" then return t end; local c = {}; for k, v in pairs(t) do c[k] = copy(v) end; return c end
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
    area("mounts", "NEW_MOUNT_ADDED", {}); area("lossOfControl", "LOSS_OF_CONTROL_UPDATE", {})
    area("lootHistory", "LOOT_HISTORY_FULL_UPDATE", {}); area("engravings", "RUNE_UPDATED", {}); area("keystone", nil, nil)
    area("challenge", nil, { maps = {}, affixes = {} }); area("azerite", "AZERITE_ITEM_EXPERIENCE_CHANGED", nil)
    area("scenario", "SCENARIO_UPDATE", nil); area("areas", nil, {}); area("mapGroups", nil, {})
    area("tracking", "MINIMAP_UPDATE_TRACKING", {}); area("toyBox", "TOYS_UPDATED", {}); area("restrictions", nil, {})
    area("flags", nil, {}); area("overlays", "SPELL_ACTIVATION_OVERLAY_SHOW", {}); area("summons", "INCOMING_SUMMON_CHANGED", {}); area("petSpells", nil, nil)
    area("zonePvP", "ZONE_CHANGED", nil); area("editMode", nil, {})
    -- ONE challenge mode store (ctx.state and ctx.character both name it): maps keyed by id or a list of { id = }, active a map id or
    -- { mapID, level, affixes, wasEnergized }, affixes, score, rating = { currentSeasonScore, runs }.
    capi.areas.challenge = function(v)
        local x = v == false and {} or copy(v)
        if type(x) ~= "table" then error("st.capi.set: challenge is { active = mapID, maps = { [id] = { name =, timeLimit = } }, affixes =, score = }", 0) end
        local maps = {}
        for k, m in pairs(x.maps or {}) do if type(m) == "table" and m.id ~= nil then maps[m.id] = m else maps[k] = m end end
        x.maps, x.affixes = maps, x.affixes or {}
        if type(x.active) == "number" then x.active = { mapID = x.active } end
        S.challenge = x
        return {}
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
        if kind == "equip" then return c.equipment[a], kind, a end
    end
    local function key(kind, a, b) return kind .. ":" .. tostring(a) .. ":" .. tostring(b) end
    local function itemId(x)
        if type(x) == "number" then return x end
        if type(x) == "string" then return tonumber(x:match("item:(%-?%d+)") or x:match("^%s*(%d+)%s*$")) end
    end
    def("C_Item.DoesItemExist", function(loc) return (itemAt(loc)) ~= nil end)
    def("C_Item.IsBound", function(loc) local it = itemAt(loc); return it ~= nil and it.bound == true end)
    -- A lock lasts while the cursor holds the item taken from the slot: ClearCursor, DeleteCursorItem and every other way to empty the cursor release it.
    def("C_Item.IsLocked", function(loc)
        local it, k, a, b = itemAt(loc)
        local cur = C() and C().cursor
        local from = cur and cur.type == "item" and cur.from
        return it ~= nil and S.locked[key(k, a, b)] == true and k == "bag" and from and from.bag == a and from.slot == b or false
    end)
    def("C_Item.IsCurrentItem", function(x) local c = C(); local id = itemId(x); return c ~= nil and c.cursor ~= nil and c.cursor.type == "item" and id ~= nil and c.cursor.id == id end)
    -- Measured (CTProbe v20, Era 1.15.9.71313 and Forever 1.60.1.71309, gap I10): an item pick-up fires CURSOR_CHANGED(false, 1, 0, 0) from the default cursor, then
    -- ITEM_LOCK_CHANGED and ITEM_LOCKED of the bag slot. The old cursor type is 1 when the cursor already held an item (Enum.UICursorType).
    local function takeItem(c, id)
        local old = c.cursor and c.cursor.type == "item" and 1 or 0
        c.cursor = { type = "item", id = id }
        fire("CURSOR_CHANGED", false, 1, old, 0)
    end
    local function pickup(id)
        local c = C()
        if c and id then takeItem(c, id) end
    end
    def("C_Item.PickupItem", function(x) pickup(itemId(x)) end)
    def("C_Item.UseItemByName", function(x, target) S.used[#S.used + 1] = { id = itemId(x), name = type(x) == "string" and x or nil, target = target } end)
    -- Wiki: API C_Item.GetItemGem: the gem ids sit after the enchant in the link; the name comes from the item data.
    def("C_Item.GetItemGem", function(link, index)
        local f = {}
        for v in tostring(link):match("item:([^|]*)"):gmatch("([^:]*):?") do f[#f + 1] = v end
        local gem = tonumber(f[2 + (tonumber(index) or 1)])
        if not gem or gem == 0 then return nil end
        local info = capi.item(gem)
        return info and info[1] or nil, ("item:%d"):format(gem)
    end)
    -- Measured (CTProbe v20/v21, gap I10, issue #462): a put-down of the item on the cursor fires CURSOR_CHANGED(true, 0, 1, 0), ITEM_LOCK_CHANGED and ITEM_UNLOCKED of the
    -- target slot, with no unlock event for the source slot. On both Era 1.15.9 and Forever 1.60.1, dropping into an empty other slot fires CURSOR_CHANGED first,
    -- while putting back into the same slot fires CURSOR_CHANGED last. A put-down on a full other slot (a swap) is unmeasured (gap I10): the fake keeps the old behaviour, the pick-up replaces the cursor.
    local function putDown(c, bag, slot)
        local cur = c.cursor
        local from = cur.from
        local bg = c.bags[bag]
        local sameSlot = from and from.bag == bag and from.slot == slot
        if from and not sameSlot then
            bg.slots[slot] = c.bags[from.bag].slots[from.slot]
            c.bags[from.bag].slots[from.slot] = nil
        elseif not from then
            bg.slots[slot] = { id = cur.id, count = cur.count, link = cur.link }
        end
        if from then S.locked[key("bag", from.bag, from.slot)] = nil end
        S.locked[key("bag", bag, slot)] = nil
        c.cursor = nil
        if not sameSlot then fire("CURSOR_CHANGED", true, 0, 1, 0) end
        fire("ITEM_LOCK_CHANGED", bag, slot)
        fire("ITEM_UNLOCKED", bag, slot)
        if sameSlot then fire("CURSOR_CHANGED", true, 0, 1, 0) end
    end
    def("C_Container.PickupContainerItem", function(bag, slot)
        local c = C()
        local bg = c and c.bags[bag]
        local it = bg and bg.slots[slot]
        if c and bg and c.cursor and c.cursor.type == "item" then
            local from = c.cursor.from
            local inRange = type(slot) == "number" and slot >= 1 and slot <= (tonumber(bg.size) or math.huge) -- as the bag was built (ctx.character bags)
            if (not it and inRange) or (from and from.bag == bag and from.slot == slot) then putDown(c, bag, slot); return end
            if not it then return end
        end
        if it then
            S.locked[key("bag", bag, slot)] = true; takeItem(c, it.id); c.cursor.from = { bag = bag, slot = slot }
            fire("ITEM_LOCK_CHANGED", bag, slot); fire("ITEM_LOCKED", bag, slot)
        end
    end)
    def("C_Container.UseContainerItem", function(bag, slot, unit)
        local c = C()
        local bg = c and c.bags[bag]
        local it = bg and bg.slots[slot]
        if it then
            S.used[#S.used + 1] = { bag = bag, slot = slot, id = it.id, unit = unit }
            if c.merchant ~= nil and (tonumber(it.sellPrice) or 0) > 0 then
                local function doSell()
                    local curItem = bg.slots[slot]
                    if not curItem then return end
                    local gain = (tonumber(curItem.sellPrice) or 0) * (tonumber(curItem.count) or 1)
                    bg.slots[slot] = nil
                    c.money = (c.money or 0) + gain
                    fire("PLAYER_MONEY")
                    fire("BAG_UPDATE", tonumber(bag))
                    fire("BAG_UPDATE_DELAYED")
                end
                if st.delayedServer and st.serverQueue then
                    st.serverQueue[#st.serverQueue + 1] = doSell
                else
                    doSell()
                end
            end
        end
    end)
    -- Blizzard: the bag slots of the paper doll follow the backpack, ContainerIDToInventoryID(1) is slot 20.
    def("C_Container.ContainerIDToInventoryID", function(id) return tonumber(id) and tonumber(id) + 19 or nil end)
    def("C_Container.SetInsertItemsLeftToRight", function(on) S.insertLeftToRight = on and true or false end)

    -- ===== action bars: the slots of ctx.character({ actionbars = ... }) =====
    local function action(slot) local c = C(); return c and c.actionbars[tonumber(slot)] or nil end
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
    local function questById(id) for i, q in ipairs(quests()) do if q.id == id then return q, i end end end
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
    def("C_QuestLog.GetQuestWatchType", function(id)
        local q = questById(id)
        if q and q.watched then local e = rawget(_G, "Enum"); return type(e) == "table" and type(e.QuestWatchType) == "table" and e.QuestWatchType.Manual or 1 end
    end)
    def("C_QuestLog.GetNextWaypointText", function(id) local q = questById(id); return q and q.waypointText or nil end)
    def("C_QuestLog.GetSelectedQuest", function() local qs = quests(); return qs.selectedQuestID or 0 end)
    def("C_QuestLog.SetSelectedQuest", function(id) local qs = quests(); qs.selectedQuestID = id end)
    -- Abandons the selected quest: it leaves the log and QUEST_REMOVED, QUEST_LOG_UPDATE follow.
    def("C_QuestLog.AbandonQuest", function()
        local qs = quests()
        local q, i = questById(qs.selectedQuestID)
        if q then table.remove(qs, i); qs.selectedQuestID = nil; fire("QUEST_REMOVED", q.id, false); fire("QUEST_LOG_UPDATE") end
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
    -- numItems counts the slots the set holds, numEquipped those worn, numInInventory those in the bags, numLost the rest.
    def("C_EquipmentSet.GetEquipmentSetInfo", function(id)
        local s = setById(id)
        if not s then return nil end
        local on, c = worn(), C()
        local bagIds = {}
        for _, bag in pairs(c and c.bags or {}) do for _, it in pairs(bag.slots or {}) do if it.id then bagIds[it.id] = true end end end
        local n, eq, inv = 0, 0, 0
        for slot, itemId in pairs(s.items or {}) do
            n = n + 1
            if on[slot] == itemId then eq = eq + 1 elseif bagIds[itemId] then inv = inv + 1 end
        end
        return s.name, s.icon or 134400, s.id, n > 0 and eq == n, n, eq, inv, n - eq - inv, 0
    end)
    def("C_EquipmentSet.CreateEquipmentSet", function(name, icon)
        if type(name) ~= "string" or name == "" then error("Usage: C_EquipmentSet.CreateEquipmentSet(equipmentSetName [, icon])", 2) end
        S.equipmentSets[#S.equipmentSets + 1] = { id = nextSetId(), name = name, icon = tonumber(icon) or icon, items = worn() }
        fire("EQUIPMENT_SETS_CHANGED")
    end)
    def("C_EquipmentSet.SaveEquipmentSet", function(id, icon)
        local s = setById(id)
        if s then s.items = worn(); if icon then s.icon = tonumber(icon) or icon end; fire("EQUIPMENT_SETS_CHANGED") end
    end)
    def("C_EquipmentSet.DeleteEquipmentSet", function(id) local s, i = setById(id); if s then table.remove(S.equipmentSets, i); fire("EQUIPMENT_SETS_CHANGED") end end)
    def("C_EquipmentSet.UseEquipmentSet", function(id) if setById(id) then fire("EQUIPMENT_SWAP_FINISHED", true, id); return true end; return false end)
    def("C_EquipmentSet.PickupEquipmentSet", function(id) local c = C(); if c and setById(id) then c.cursor = { type = "equipmentset", id = id }; fire("CURSOR_CHANGED", false, 1, 1) end end)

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
    def("C_MountJournal.SummonByID", function(id)
        local m = mount(id)
        if not m or m.isCollected == false or m.isUsable == false then return end
        local was = m.isActive
        for _, o in ipairs(S.mounts) do o.isActive = false end
        m.isActive = not was
        fire("PLAYER_MOUNT_DISPLAY_CHANGED"); fire("MOUNT_JOURNAL_USABILITY_CHANGED")
    end)

    -- ===== loss of control, loot history, engraving =====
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
    -- Wiki: engraving exists in the Season of Discovery only; the state overrides (engravings.enabled).
    def("C_Engraving.IsEngravingEnabled", function()
        if S.engravings.enabled ~= nil then return S.engravings.enabled == true end
        local cs, e = global("C_Seasons.GetActiveSeason"), rawget(_G, "Enum")
        local sod = type(e) == "table" and type(e.SeasonID) == "table" and e.SeasonID.SeasonOfDiscovery or 2
        return cs ~= nil and cs() == sod
    end)
    def("C_Engraving.GetRuneForEquipmentSlot", function(slot) local r = S.engravings[tonumber(slot)]; return copy(r) end)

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
    def("C_ChallengeMode.SlotKeystone", function()
        local k = S.keystone
        if k and k.mapID then CM().slotted = { mapID = k.mapID, level = k.level, affixes = copy(k.affixes or {}) }; fire("CHALLENGE_MODE_KEYSTONE_SLOTTED", k.mapID) end
    end)

    -- ===== Azerite, scenarios, Battle.net =====
    def("C_AzeriteItem.FindActiveAzeriteItem", function() local a = S.azerite; return a and (a.location or { bagID = a.bagID or 0, slotIndex = a.slotIndex or 1 }) or nil end)
    def("C_AzeriteItem.IsAzeriteItemAtMaxLevel", function() local a = S.azerite; return a ~= nil and (a.level or 0) >= (a.maxLevel or 50) end)
    def("C_AzeriteItem.GetAzeriteItemXPInfo", function() local a = S.azerite; if a then return a.xp or 0, a.totalLevelXP or 0 end end)
    def("C_AzeriteItem.GetPowerLevel", function() local a = S.azerite; if a then return a.level or 0 end end)
    def("C_AzeriteItem.IsAzeriteItemEnabled", function() local a = S.azerite; return a ~= nil and a.enabled ~= false end)
    def("C_Scenario.GetStepInfo", function()
        local s = S.scenario
        if s then return s.name, s.currentStage or 1, s.numStages or 1, s.flags or 0, s.hasBonusStep == true, s.isBonusStepComplete == true, s.completed == true, s.xp or 0, s.money or 0 end
    end)
    def("C_ScenarioInfo.GetCriteriaInfo", function(i) local s = S.scenario; return s and copy((s.criteria or {})[tonumber(i)]) or nil end)
    def("C_BattleNet.SendWhisper", function(id, text)
        for _, a in ipairs(((C() or {}).social or {}).bnet or {}) do -- the Battle.net friends of the character's social area
            if a.bnetAccountID == id then S.whispers[#S.whispers + 1] = { id = id, text = text }; return true end
        end
        return false
    end)

    -- ===== maps: the harvested tree and the areas a test names =====
    local maps = (env.data or {}).maps or {}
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
    def("C_Map.ClearUserWaypoint", function() if S.waypoint then S.waypoint = nil; fire("USER_WAYPOINT_UPDATED") end end)
    def("C_Map.GetUserWaypoint", function() return copy(S.waypoint) end)

    -- ===== settings, reload, edit mode, party, guild, chat =====
    def("C_SettingsUtil.OpenSettingsPanel", function(category, element) S.settingsPanel = { category = category, element = element } end)
    def("C_UI.Reload", function() S.reloadRequested = true end)
    local before = global("C_EditMode.GetLayouts")
    def("C_EditMode.GetLayouts", function()
        local r = before and before() or { layouts = {}, activeLayout = 1 }
        if S.editMode.layouts then r.layouts = copy(S.editMode.layouts) end
        if S.editMode.active then r.activeLayout = S.editMode.active end
        return r
    end)
    def("C_EditMode.SetActiveLayout", function(i) S.editMode.active = i; fire("EDIT_MODE_LAYOUTS_UPDATED") end)
    def("C_EditMode.SaveLayouts", function(info) if type(info) == "table" then S.editMode.layouts = copy(info.layouts or {}); S.editMode.active = info.activeLayout or S.editMode.active; fire("EDIT_MODE_LAYOUTS_UPDATED") end end)
    def("C_GuildInfo.GuildRoster", function() fire("GUILD_ROSTER_UPDATE", false) end)
    -- A countdown needs a group (wiki: API C_PartyInfo.DoCountdown); the start event follows.
    def("C_PartyInfo.DoCountdown", function(seconds)
        local c = C()
        if not (c and c.group) or type(seconds) ~= "number" then return false end
        S.countdown = seconds; fire("START_PLAYER_COUNTDOWN", "player", seconds, seconds); return true
    end)
    def("C_PartyInfo.InviteUnit", function(name) S.invites[#S.invites + 1] = name end)
    def("C_ChatInfo.InChatMessagingLockdown", function() return S.flags.chatLockdown == true end)
    def("C_RestrictedActions.IsAddOnRestrictionActive", function(t) return S.restrictions[t] == true end)

    -- ===== flags and lists the test fills =====
    def("C_CooldownViewer.IsCooldownViewerAvailable", function() local on = S.flags.cooldownViewer == true; return on, on and "" or nil end)
    def("C_HouseEditor.IsHouseEditorActive", function() return S.flags.houseEditor == true end)
    def("C_InstanceEncounter.IsEncounterInProgress", function() return S.flags.encounterInProgress == true end)
    def("C_InstanceEncounter.IsEncounterSuppressingRelease", function() return S.flags.encounterSuppressingRelease == true end)
    def("C_StorePublic.IsEnabled", function() return S.flags.store == true end)
    def("C_SpellActivationOverlay.IsSpellOverlayed", function(id) for _, s in ipairs(S.overlays) do if s == id then return true end end; return false end)
    def("C_IncomingSummon.HasIncomingSummon", function(unit) return S.summons[unit] == true end)
    def("C_SpellBook.HasPetSpells", function() if S.petSpells and S.petSpells > 0 then return S.petSpells, "PET" end end)
    def("C_PetInfo.GetPetHappiness", function() local c = C(); local p = c and c.pet; if p and p.happiness then return p.happiness, p.damagePercentage or 100, p.loyaltyRate or 0 end end)
    def("C_PvP.GetZonePVPInfo", function() local z = S.zonePvP; if z then return z.type, z.isFFA == true, z.faction end end)
    def("C_Minimap.GetNumTrackingTypes", function() return #S.tracking end)
    def("C_Minimap.GetTrackingInfo", function(i) return copy(S.tracking[tonumber(i)]) end)
    def("C_ToyBox.GetToyInfo", function(id) local t = S.toyBox[id]; if t then return id, t.name, t.icon or 134400, t.isFavorite == true, t.hasFanfare == true, t.quality or 1 end end)
    -- Wiki: a bit field CVar holds one flag per bit, index 1 is the lowest. Measured by CTProbe (Era 1.15.9.71313, Forever 1.60.1.71309, gap C4): the
    -- bit field CVar closedInfoFrames answers false for the indexes 0, 1, 2, 3, 32 and 33 while its value is empty (Era) or no number; gxVSync, which is no bit
    -- field, and a name that is no CVar answer nothing. Only closedInfoFrames is known as a bit field CVar here.
    local BITFIELD = { closedinfoframes = true }
    def("C_CVar.GetCVarBitfield", function(name, index)
        local f = global("GetCVar")
        local v = f and tonumber(f(name))
        if not v and type(name) == "string" and BITFIELD[name:lower()] and tonumber(index) then v = 0 end
        if not v or not tonumber(index) then return end
        return math.floor(v / 2 ^ (index - 1)) % 2 == 1
    end)
    def("C_CVar.SetCVarBitfield", function(name, index, value)
        local get, set = global("GetCVar"), global("SetCVar")
        local v = get and tonumber(get(name))
        if not v or not set or not tonumber(index) then return false end
        local bit = 2 ^ (index - 1)
        local on = math.floor(v / bit) % 2 == 1
        if on ~= (value and true or false) then v = v + (value and bit or -bit) end
        set(name, tostring(v))
        return true
    end)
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
    return d
end
