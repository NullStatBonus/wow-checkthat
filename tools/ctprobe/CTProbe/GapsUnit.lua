-- CTProbe v19 gap readers: unit, stats, spells and talents (gaps U and S of tools/ctprobe/gaps.json). See Gaps.lua for the rules every reader follows.
local ns = select(2, ...) or {}
local G = ns.gaps
local pack = ns.pack

-- Helpers shared by the readers below.
-- The first of several dotted names that is a function, read with G.ret (or G.retText); the name that answered is saved as "via".
local function try(names, ...)
    for _, n in ipairs(names) do
        if type(G.resolve(n)) == "function" then local r = G.ret(n, ...); r.via = n; return r end
    end
    return { missing = true }
end
local function tryText(names, ...)
    for _, n in ipairs(names) do
        if type(G.resolve(n)) == "function" then local r = G.retText(n, ...); r.via = n; return r end
    end
    return { missing = true }
end
-- A game table with its strings kept as game text and its numbers and booleans as they are (depth 3, 60 keys); skip(key) drops a key.
local function tx(v, depth, skip)
    local t = type(v)
    if t == "string" then
        if v:find("^%a+%-%d") then return G.mask(v) end
        return G.text(v)
    end
    if t == "number" or t == "boolean" then return v end
    if t == "nil" then return nil end
    if t ~= "table" then return { type = t } end
    if depth <= 0 then return { truncated = true } end
    local out, count = {}, 0
    for k, x in pairs(v) do
        if not (skip and skip(k)) then
            count = count + 1
            if count > 60 then out.more = true; break end
            if type(k) == "number" or (type(k) == "string" and k:find("^[%a_][%w_]*$")) then out[k] = tx(x, depth - 1, skip) end
        end
    end
    return out
end
-- pcall(fn, ...) with every returned value read by tx: { n, v } or { err } or { missing } for a name that is not a function.
local function txRet(names, skip, ...)
    if type(names) == "string" then names = { names } end
    for _, name in ipairs(names) do
        local fn = G.resolve(name)
        if type(fn) == "function" then
            local r = pack(pcall(fn, ...))
            if not r[1] then return { err = G.text(tostring(r[2])), via = name } end
            local out = {}
            for i = 2, r.n do out[i - 1] = tx(r[i], 3, skip) end
            return { n = r.n - 1, v = out, via = name }
        end
    end
    return { missing = true }
end
local function lvl() local ok, v = pcall(UnitLevel, "player"); return ok and v or nil end
-- The class id of the player (third return of UnitClass), or nil.
local function classID() local ok, _, _, id = pcall(UnitClass, "player"); return ok and id or nil end

-- U1: UnitStat 1..5 (current, effective, positive buff, negative buff) with the level, on a fresh character.
G.idle("U1", function()
    local stats = {}
    for i = 1, 5 do stats[i] = G.ret("UnitStat", "player", i) end
    return { level = lvl(), stats = stats }
end)

-- U2: UnitDefense("player") (base, modifier) with the level.
G.idle("U2", function()
    return { level = lvl(), defense = G.ret("UnitDefense", "player") }
end)

-- U3: UnitXP, UnitXPMax, GetXPExhaustion and the level: one row of the per-level experience table.
G.idle("U3", function()
    return { level = lvl(), xp = G.ret("UnitXP", "player"), xpMax = G.ret("UnitXPMax", "player"), exhaustion = G.ret("GetXPExhaustion") }
end)

-- U6: UnitSelectionColor and UnitSelectionType on "target" when the target changes, one reading for each kind of target.
local function targetVariant()
    if not UnitExists("target") then return nil end
    if UnitIsUnit("target", "player") then return "player" end
    if UnitIsPlayer("target") and (UnitInParty("target") or UnitInRaid("target")) then return "party" end
    if UnitIsDead("target") then return "dead" end
    local tapped
    if UnitIsTapDenied then tapped = UnitIsTapDenied("target")
    elseif UnitIsTapped then tapped = UnitIsTapped("target") and not UnitIsTappedByPlayer("target") end
    if tapped then return "tapped" end
    if UnitCanAttack("player", "target") then
        -- v20: a red creature (reaction 1 to 3) is "hostile", a yellow one (reaction 4) "neutralAttackable", and an attackable unit with
        -- reaction 5 or more (a duel, a free-for-all zone) "attackableFriendly"; v19 read them all as "hostile". "neutral" stays the yellow
        -- unit that cannot be attacked.
        local okR, reaction = pcall(UnitReaction, "player", "target")
        if okR and reaction == 4 then return "neutralAttackable" end
        if okR and type(reaction) == "number" and reaction >= 5 then return "attackableFriendly" end
        return "hostile"
    end
    if UnitIsFriend("player", "target") then return "friendly" end
    return "neutral"
end
-- v20: a v19 "hostile" reading of a yellow creature (reaction 4) moves to "neutralAttackable", so the session reads a red one; a reading
-- already there is kept. Runs at login, before the status is rebuilt (G.rebuildStatus).
function G.fixStale(recs)
    local u6 = type(recs) == "table" and recs.U6
    local h = type(u6) == "table" and type(u6.v) == "table" and u6.v.hostile
    local r = type(h) == "table" and type(h.reaction) == "table" and type(h.reaction.v) == "table" and h.reaction.v[1]
    if r == 4 then u6.v.neutralAttackable = u6.v.neutralAttackable or h; u6.v.hostile = nil end
end
-- #911: keep both directions on repeat visits without changing the first U6 reading.
local function friendlySample(build, row)
    if row.isPlayer then return "target is a player" end
    if row.reaction.n ~= 1 or row.reaction.v[1] ~= 5 then return "need a friendly NPC with reaction 5" end
    local reverse = row.targetReaction.n == 1 and row.targetReaction.v[1]
    if type(reverse) ~= "number" or reverse < 1 or reverse > 8 or reverse % 1 ~= 0 then
        return "reverse reaction unavailable"
    end
    local kind = row.selectionType.n == 1 and row.selectionType.v[1]
    if (kind ~= 2 and kind ~= 3) or row.selectionTypeExtended.n ~= 1
            or type(row.selectionTypeExtended.v[1]) ~= "number" then return "selection type unavailable" end
    for _, color in ipairs({ row.color, row.colorExtended }) do
        if color.n ~= 4 then return "selection color unavailable" end
        for i = 1, 4 do
            local v = color.v[i]
            if type(v) ~= "number" or not (v >= 0 and v <= 1) then return "selection color unavailable" end
        end
    end
    CTProbeDB.friendlySelection = CTProbeDB.friendlySelection or {}
    local samples = CTProbeDB.friendlySelection[build] or {}
    local key = reverse .. "-" .. kind
    if samples[key] then return "friendly selection already saved", true end
    samples[key] = row
    CTProbeDB.friendlySelection[build] = samples
    return "friendly selection saved in memory", true
end
function G.friendlyNotice(reason)
    if not G.watching or G.watching[reason] then return end
    G.watching[reason] = true
    ns.say("U6: " .. reason .. ".")
end
local function selectionReading(variant)
    return {
        color = G.ret("UnitSelectionColor", "target"),
        colorExtended = G.ret("UnitSelectionColor", "target", true),
        selectionType = G.ret("UnitSelectionType", "target"),
        selectionTypeExtended = G.ret("UnitSelectionType", "target", true),
        reaction = G.ret("UnitReaction", "player", "target"),
        targetReaction = variant == "friendly" and G.ret("UnitReaction", "target", "player") or nil,
        isPlayer = UnitIsPlayer("target") and true or false,
    }
end

-- Separate from U6 and watch diagnostics. Only the two reactions choose the slot.
local function selectionCandidate()
    if targetVariant() ~= "friendly" then return end
    local row = selectionReading("friendly")
    if row.isPlayer or row.reaction.n ~= 1 or row.reaction.v[1] ~= 5 then return end
    local reverse = row.targetReaction.n == 1 and row.targetReaction.v[1]
    if reverse ~= 4 and reverse ~= 5 then return end
    return tostring(reverse), row
end

function G.readSelection()
    local build = G.refreshBuild()
    if build ~= "1.60.1.71427" then return end
    CTProbeDB.selectionCalibration = CTProbeDB.selectionCalibration or {}
    local pair = CTProbeDB.selectionCalibration[build] or {}
    if not (pair["4"] and pair["5"]) then
        local ok, key, row = pcall(selectionCandidate)
        if not ok then return ns.say("selection: target reader failed. Try another friendly NPC.") end
        if not key then return end
        for field, count in pairs({ selectionType = 1, selectionTypeExtended = 1, color = 4, colorExtended = 4 }) do
            local result = row[field]
            for i = 1, count do
                if result.n ~= count or type(result.v[i]) ~= "number" then
                    return ns.say("selection: invalid " .. field .. " for reaction " .. key .. ". Report this reading.")
                end
            end
        end
        if pair[key] then
            if not G.sameValue(pair[key], row) then
                pair.conflict = true
                ns.say("selection: conflict for reaction " .. key .. ". Kept the first reading.")
            end
            return
        end
        pair[key] = row
        CTProbeDB.selectionCalibration[build] = pair
    end
    if pair["4"] and pair["5"] then
        G.watching = nil
        ns.say(pair.conflict and "selection: conflict in readings. /reload to save and report it."
            or "selection: both readings complete. /reload to save.")
    else
        ns.say("selection: one reading saved. Target another friendly NPC with a different selection circle color.")
    end
end

function G.planYellow(build)
    if targetVariant() ~= "friendly" then return end
    local row = selectionReading("friendly")
    local _, saved = friendlySample(build, row)
    if saved and row.selectionType.v[1] == 2 and row.color.v[1] == 1 and row.color.v[2] == 1
            and row.color.v[3] == 0 then return row end
end

G.scene("U6", {
    events = { "PLAYER_TARGET_CHANGED" },
    read = function(event)
        local okV, variant = pcall(targetVariant)
        if not okV then return G.friendlyNotice("target classification failed") end
        if event == "watch" and variant ~= "friendly" then return G.friendlyNotice("waiting for a friendly NPC") end
        if not variant then return nil end
        local saved = G.has("U6", variant)
        local compare = variant == "friendly" and G.watching and G.refreshBuild()
        if saved and not compare then return nil end
        local row = selectionReading(variant)
        if compare then G.friendlyNotice(friendlySample(compare, row)) end
        if event ~= "watch" and not saved then return variant, row end
    end,
})

-- Read an existing target for diagnostics only. No target change occurred.
function G.watchFriendly()
    if not pcall(G.readers.U6.spec.read, "watch") then G.friendlyNotice("target reader failed") end
end

-- U7: UnitNameUnmodified("player"): only the type and length of each return (the call returns the name and the realm).
G.idle("U7", function()
    local r = pack(pcall(UnitNameUnmodified, "player"))
    if not r[1] then return { err = G.text(tostring(r[2])) } end
    local out = { n = r.n - 1 }
    for i = 2, r.n do out[i - 1] = { type = type(r[i]), len = type(r[i]) == "string" and #r[i] or nil } end
    return out
end)

-- U8: UnitCastingInfo and UnitChannelInfo on "player" when a cast, a channel or a finished cast arrives: field types, the cast ids masked.
local function castFields(fn)
    local r = pack(pcall(fn, "player"))
    if not r[1] then return { err = G.text(tostring(r[2])) } end
    local fields = {}
    for i = 2, r.n do fields[i - 1] = tx(r[i], 2) end
    return { n = r.n - 1, fields = fields }
end
G.scene("U8", {
    events = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_SUCCEEDED" },
    read = function(event, ...)
        local unit, castGUID, spellID = ...
        if unit ~= "player" then return nil end
        local variant = event == "UNIT_SPELLCAST_START" and "start" or event == "UNIT_SPELLCAST_CHANNEL_START" and "channel" or "succeeded"
        if G.has("U8", variant) then return nil end
        local v = { eventArgs = select("#", ...), castGUID = G.mask(castGUID), spellIDType = type(spellID) }
        if variant == "start" then v.casting = castFields(UnitCastingInfo)
        elseif variant == "channel" then v.channel = castFields(UnitChannelInfo)
        else v.casting = castFields(UnitCastingInfo) end
        return variant, v
    end,
})

-- U9: C_Item.GetItemGUID of the first bag item (digits masked) and C_Item.GetItemIDByGUID of it. Needs one item in the bags.
G.idle("U9", function()
    if G.batch and C_Container.GetContainerItemID(0, 1) ~= 6948 then return G.WAIT end
    local make = ItemLocation and ItemLocation.CreateFromBagAndSlot
    if type(make) ~= "function" or type(G.resolve("C_Item.GetItemGUID")) ~= "function" then return { missing = true } end
    local slots = G.resolve("C_Container.GetContainerNumSlots") or GetContainerNumSlots
    if type(slots) ~= "function" then return { missing = true, noContainerApi = true } end
    local tries = 0
    for bag = 0, G.batch and 0 or 4 do
        local ok, n = pcall(slots, bag)
        local count = ok and tonumber(n) or 0
        for slot = 1, G.batch and math.min(count, 1) or count do
            tries = tries + 1
            if tries > 120 then return { noItem = true, tries = tries } end
            local okLoc, loc = pcall(make, ItemLocation, bag, slot)
            if okLoc and loc then
                local okG, guid = pcall(C_Item.GetItemGUID, loc)
                if okG and type(guid) == "string" and guid ~= "" then
                    local out = { guidLen = #guid }
                    if not G.batch then out.guid = G.mask(guid) end
                    out.itemIDByGUID = G.ret("C_Item.GetItemIDByGUID", guid)
                    out.itemIDByBadGUID = G.ret("C_Item.GetItemIDByGUID", "Item-0-0-0")
                    return out
                end
            end
        end
    end
    return { noItem = true, tries = tries }
end)

-- U10: the first HELPFUL aura of "player" when UNIT_AURA arrives, from C_UnitAuras.GetAuraDataByIndex and from UnitAura. sourceUnit is dropped,
-- GUID-like strings are masked. The updateInfo of the event is saved as key names and counts.
local function auraSkip(k) return k == "sourceUnit" or k == "source" end
G.scene("U10", {
    events = { "UNIT_AURA" },
    read = function(_, unit, updateInfo)
        if unit ~= "player" or G.has("U10", "buff") then return nil end
        local data = txRet("C_UnitAuras.GetAuraDataByIndex", auraSkip, "player", 1, "HELPFUL")
        local old = txRet("UnitAura", auraSkip, "player", 1, "HELPFUL")
        local hasAura = (data.v and data.v[1] ~= nil) or (old.v and old.v[1] ~= nil)
        if not hasAura then return nil end
        local info
        if type(updateInfo) == "table" then
            info = {}
            for k, x in pairs(updateInfo) do
                if type(k) == "string" then info[k] = type(x) == "table" and { count = #x, first = type(x[1]) == "table" and tx(x[1], 2, auraSkip) or x[1] } or x end
            end
        else info = { type = type(updateInfo) } end
        local first = data.v and data.v[1]
        return "buff", { auraData = data, unitAura = old, updateInfo = info, auraInstanceID = type(first) == "table" and first.auraInstanceID or nil }
    end,
})

-- U11: GetRaidDifficultyID, GetDungeonDifficultyID, GetLegacyRaidDifficultyID and the idle returns of GetInstanceInfo.
G.idle("U11", function()
    return {
        raid = G.ret("GetRaidDifficultyID"),
        dungeon = G.ret("GetDungeonDifficultyID"),
        legacyRaid = G.ret("GetLegacyRaidDifficultyID"),
        instanceInfo = G.retText("GetInstanceInfo"),
    }
end)

-- U12: skill line, currency and chat channel counts on a fresh character. Skill line names are game text; channel names are never read.
G.idle("U12", function()
    local out = {
        skillLines = try({ "GetNumSkillLines", "C_SkillInfo.GetNumSkillLines" }),
        currencies = try({ "GetCurrencyListSize", "C_CurrencyInfo.GetCurrencyListSize" }),
        channels = try({ "GetNumDisplayChannels", "C_ChatInfo.GetNumActiveChannels" }),
        channelList = G.ret("GetChannelList"),
    }
    out.channelList.v = nil -- the list holds channel names: only the count stays
    local n = out.skillLines.v and out.skillLines.v[1]
    if type(n) == "number" then
        local lines = {}
        for i = 1, math.min(n, 40) do
            local r = txRet({ "GetSkillLineInfo", "C_SkillInfo.GetSkillLineInfo" }, nil, i)
            local first = r.v and r.v[1]
            if type(first) == "table" then lines[i] = { header = first.isHeader, name = first.skillLineName or first.skillName }
            elseif r.v then lines[i] = { name = r.v[1], header = r.v[2] }
            else lines[i] = r end
        end
        out.lines = lines
    end
    return out
end)

-- U14: C_PartyInfo.GetLootMethod (and the old GetLootMethod) with the group state it depends on.
G.idle("U14", function()
    return {
        lootMethod = try({ "C_PartyInfo.GetLootMethod", "GetLootMethod" }),
        inGroup = G.ret("IsInGroup"),
        inRaid = G.ret("IsInRaid"),
        members = G.ret("GetNumGroupMembers"),
    }
end)

-- S1: the idle cooldown answers: GetSpellCooldown (and C_Spell) of an unknown id, GetActionCooldown of an empty slot, GetItemCooldown of an item id.
G.idle("S1", function()
    local slot
    if type(HasAction) == "function" then
        for i = 1, 120 do local ok, has = pcall(HasAction, i); if ok and not has then slot = i; break end end
    end
    if not slot and G.batch then return G.WAIT end
    slot = slot or 120
    return {
        spellOld = G.ret("GetSpellCooldown", 999999999),
        spellNew = txRet("C_Spell.GetSpellCooldown", nil, 999999999),
        actionOld = G.ret("GetActionCooldown", slot),
        actionNew = txRet("C_ActionBar.GetActionCooldown", nil, slot),
        itemOld = G.ret("GetItemCooldown", 999999999),
        itemNew = G.ret("C_Container.GetItemCooldown", 999999999),
        item6948 = try({ "C_Container.GetItemCooldown", "GetItemCooldown" }, 6948),
    }
end)

-- S2: the spell book layout of a fresh character: tabs (GetNumSpellTabs, GetSpellTabInfo; C_SpellBook skill lines on Forever) and slot 1.
G.idle("S2", function()
    local out = { numTabs = try({ "GetNumSpellTabs", "C_SpellBook.GetNumSpellBookSkillLines" }), tabs = {} }
    local n = out.numTabs.v and out.numTabs.v[1]
    if type(n) == "number" then
        for i = 1, math.min(n, 12) do out.tabs[i] = txRet({ "GetSpellTabInfo", "C_SpellBook.GetSpellBookSkillLineInfo" }, nil, i) end
    end
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
    out.item1 = txRet({ "C_SpellBook.GetSpellBookItemInfo" }, nil, 1, bank)
    out.item1Old = txRet({ "GetSpellBookItemInfo" }, nil, 1, "spell")
    out.name1 = tryText({ "GetSpellBookItemName", "C_SpellBook.GetSpellBookItemName" }, 1, "spell")
    out.classID = classID()
    return out
end)

-- The talent tabs and talents of Era. On 1.15.9 GetTalentTabInfo and GetTalentInfo exist only as shims (Deprecated_Specialization_Vanilla.lua, with
-- the CVar loadDeprecationFallbacks) that return a different order than the old calls, so the C_SpecializationInfo calls come first, read by
-- field name; the globals are the fallback, told apart by their count of returns. Rank, points spent and preview rank are never read.
local function tabOf(tab)
    local fn = G.resolve("C_SpecializationInfo.GetSpecializationInfo")
    if type(fn) == "function" then
        local r = pack(pcall(fn, tab))
        if r[1] and r[2] ~= nil then return { source = "C_SpecializationInfo.GetSpecializationInfo", name = r[3], icon = r[5], background = r[9] } end
    end
    local info = pack(pcall(GetTalentTabInfo, tab))
    if not info[1] then return nil end
    if type(info[2]) == "number" then -- the shim: specId, name, description, icon, pointsSpent, background
        return { source = "GetTalentTabInfo (specId first)", name = info[3], icon = info[5], background = info[7] }
    end
    return { source = "GetTalentTabInfo (name first)", name = info[2], icon = info[3], background = info[5] }
end
local function talentOf(tab, i)
    local fn = G.resolve("C_SpecializationInfo.GetTalentInfo")
    if type(fn) == "function" then
        local ok, t = pcall(fn, { specializationIndex = tab, talentIndex = i })
        if ok and type(t) == "table" then
            return { source = "C_SpecializationInfo.GetTalentInfo", name = t.name, icon = t.icon, tier = t.tier, column = t.column, maxRank = t.maxRank,
                available = t.meetsPrereq, exceptional = t.isExceptional }
        end
    end
    local ti = pack(pcall(GetTalentInfo, tab, i))
    if not ti[1] then return { err = ti[2] } end
    if ti.n - 1 >= 12 then -- the shim: ..., rank, maxRank, meetsPrereq, previewRank, meetsPreviewPrereq, isExceptional, ...
        return { source = "GetTalentInfo (shim order)", name = ti[2], icon = ti[3], tier = ti[4], column = ti[5], maxRank = ti[7], available = ti[8], exceptional = ti[11], returns = ti.n - 1 }
    end
    return { source = "GetTalentInfo (old order)", name = ti[2], icon = ti[3], tier = ti[4], column = ti[5], maxRank = ti[7], available = ti[9], exceptional = ti[8], returns = ti.n - 1 }
end

-- S3: the class tabs of Era (GetSpecializationInfoForClassID for the classes) and the talent tabs of the player's class: tab names and the
-- shape of every talent (name, tier, column, max rank, prerequisite positions). Points, ranks and preview ranks are never saved.
G.idle("S3", function()
    local out = { specs = {}, tabs = {} }
    for class = 1, 13 do
        local row = {}
        for i = 1, 3 do
            local r = txRet({ "C_SpecializationInfo.GetSpecializationInfoForClassID", "GetSpecializationInfoForClassID" }, nil, class, i)
            if r.v and r.v[1] ~= nil then row[i] = { id = r.v[1], name = r.v[2], icon = r.v[4] } elseif r.missing or r.err then row[i] = r end
        end
        out.specs[class] = row
    end
    out.classID = classID()
    local nTabs = try({ "GetNumTalentTabs" })
    out.numTabs = nTabs
    local n = nTabs.v and nTabs.v[1]
    if type(n) == "number" then
        for tab = 1, math.min(n, 4) do
            local info = tabOf(tab)
            local t = { source = info and info.source, name = info and tx(info.name, 1) or nil, icon = info and tx(info.icon, 1) or nil, background = info and tx(info.background, 1) or nil, talents = {} }
            local nt = G.ret("GetNumTalents", tab)
            t.numTalents = nt
            local count = nt.v and nt.v[1]
            if type(count) == "number" then
                for i = 1, math.min(count, 30) do
                    local ti = talentOf(tab, i)
                    local pre = pack(pcall(GetTalentPrereqs, tab, i))
                    local pr = {}
                    if pre[1] then for j = 2, pre.n, 3 do if type(pre[j]) == "number" then pr[#pr + 1] = { tier = pre[j], column = pre[j + 1] } end end end
                    t.talents[i] = not ti.err and { name = tx(ti.name, 1), icon = tx(ti.icon, 1), tier = ti.tier, column = ti.column, maxRank = ti.maxRank, prereqs = pr, returns = ti.returns, source = ti.source } or { err = G.text(tostring(ti.err)) }
                end
            end
            out.tabs[tab] = t
        end
    end
    return out
end)

-- The trait trees of the player's class on Forever without a loadout: the tree id of each spec (C_ClassTalents.GetTraitTreeForSpec), the node
-- ids (C_Traits.GetTreeNodes) and the nodes, entries and definitions read in the view configuration (Constants.TraitConsts.VIEW_TRAIT_CONFIG_ID).
-- No loadout and no player configuration is read, and InitializeViewLoadout is never called. Rank fields are dropped.
local function rankKey(k) return type(k) == "string" and (k:lower():find("rank", 1, true) ~= nil or k:lower():find("purchase", 1, true) ~= nil) end
local function viewConfig()
    local c = Constants and Constants.TraitConsts
    return type(c) == "table" and c.VIEW_TRAIT_CONFIG_ID or nil
end
local function playerTrees()
    local trees, seen, specs = {}, {}, {}
    local class = classID()
    local n = class and G.ret("C_SpecializationInfo.GetNumSpecializationsForClassID", class) or nil
    local count = n and n.v and n.v[1]
    if type(count) ~= "number" then count = 0 end
    for i = 1, math.min(count, 5) do
        local okS, specID = pcall(function() return (C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfoForClassID or GetSpecializationInfoForClassID)(class, i) end)
        if not (okS and type(specID) == "number") then okS, specID = pcall(GetSpecializationInfoForClassID, class, i) end
        if okS and type(specID) == "number" then
            local okT, tree = pcall(C_ClassTalents.GetTraitTreeForSpec, specID)
            specs[i] = { specID = specID, treeID = okT and tree or nil, err = (not okT) and G.text(tostring(tree)) or nil }
            if okT and type(tree) == "number" and not seen[tree] then seen[tree] = true; trees[#trees + 1] = tree end
        end
    end
    return trees, specs, count
end

-- Opt-in S4 reading after the native crash (#844). One node-list call per tree.
function G.treeNodesOnly(done)
    if G.client() ~= "forever" then return done(nil, "S4 node lists require Forever") end
    if InCombatLockdown() then return done(nil, "S4 node lists are unavailable in combat") end
    local trees, specs, count = playerTrees()
    if #trees == 0 or count > 5 then return done(nil, "S4 could not read the class trees") end
    for i = 1, count do
        local tree = specs[i] and specs[i].treeID
        if type(tree) ~= "number" or tree <= 0 or tree % 1 ~= 0 then
            return done(nil, "S4 could not read the tree for specialization " .. i)
        end
    end
    local out = { specs = specs, treeIDs = trees, trees = {} }
    for i, tree in ipairs(trees) do
        local list = G.ret("C_Traits.GetTreeNodes", tree)
        local ids = list.v and list.v[1]
        local err = "S4 could not read node IDs for tree " .. tree
        if list.n ~= 1 or type(ids) ~= "table" or #ids == 0 then return done(nil, err) end
        for _, id in ipairs(ids) do
            if type(id) ~= "number" or id <= 0 or id % 1 ~= 0 then return done(nil, err) end
        end
        out.trees[i] = { treeID = tree, nodeList = list, nodeCount = #ids }
    end
    done(out)
end

G.async("S4", function(finish)
    local out = { viewConfigID = viewConfig(), hasInitializeViewLoadout = type(G.resolve("C_ClassTalents.InitializeViewLoadout")) == "function" }
    local trees, specs = playerTrees()
    out.specs, out.treeIDs, out.trees = specs, trees, {}
    local cfg = viewConfig()
    local pending = #trees
    if pending == 0 then finish(out) return end
    for ti, tree in ipairs(trees) do
        local rec = { treeID = tree, nodeList = G.ret("C_Traits.GetTreeNodes", tree), nodes = {}, entries = {}, definitions = {} }
        out.trees[ti] = rec
        local ids = {}
        local list = pack(pcall(C_Traits.GetTreeNodes, tree))
        if list[1] and type(list[2]) == "table" then for _, id in ipairs(list[2]) do ids[#ids + 1] = id end end
        rec.nodeCount = #ids
        if not cfg then rec.noViewConfig = true; pending = pending - 1; if pending == 0 then finish(out) end
        else
            local i = 0
            local function slice()
                local stop = i + 20
                local okSlice, errSlice = pcall(function()
                while i < stop and i < #ids and i < 150 do
                    i = i + 1
                    local id = ids[i]
                    local okN, node = pcall(C_Traits.GetNodeInfo, cfg, id)
                    rec.nodes[tostring(id)] = okN and tx(node, 3, rankKey) or { err = G.text(tostring(node)) }
                    local first = okN and type(node) == "table" and type(node.entryIDs) == "table" and node.entryIDs[1]
                    if first and not rec.entries[tostring(first)] then
                        local okE, entry = pcall(C_Traits.GetEntryInfo, cfg, first)
                        rec.entries[tostring(first)] = okE and tx(entry, 3, rankKey) or { err = G.text(tostring(entry)) }
                        local def = okE and type(entry) == "table" and entry.definitionID
                        if def and not rec.definitions[tostring(def)] then
                            local okD, d = pcall(C_Traits.GetDefinitionInfo, def)
                            rec.definitions[tostring(def)] = okD and tx(d, 3, rankKey) or { err = G.text(tostring(d)) }
                        end
                    end
                end
                end)
                if not okSlice then rec.err = G.text(tostring(errSlice)); i = #ids end
                if i < #ids and i < 150 then C_Timer.After(0, slice)
                else pending = pending - 1; if pending == 0 then finish(out) end end
            end
            slice()
        end
    end
end)

-- S5: the talents of Era on a fresh character: tier, column and the "available" answer of GetTalentInfo (the 8th return). Ranks are never saved.
G.idle("S5", function()
    local out = { level = lvl(), tabs = {} }
    local nTabs = try({ "GetNumTalentTabs" })
    out.numTabs = nTabs
    local n = nTabs.v and nTabs.v[1]
    if type(n) == "number" then
        for tab = 1, math.min(n, 4) do
            local t = {}
            local nt = G.ret("GetNumTalents", tab)
            local count = nt.v and nt.v[1]
            if type(count) == "number" then
                for i = 1, math.min(count, 30) do
                    local ti = talentOf(tab, i)
                    t[i] = not ti.err and { tier = ti.tier, column = ti.column, available = ti.available, exceptional = ti.exceptional, returns = ti.returns, source = ti.source } or { err = G.text(tostring(ti.err)) }
                end
            end
            out.tabs[tab] = t
        end
    end
    return out
end)

-- S6: C_SpecializationInfo.GetNumSpecializationsForClassID (and the global of the same name) for the class ids 1 to 13.
G.idle("S6", function()
    local out = {}
    for class = 1, 13 do
        out[class] = try({ "C_SpecializationInfo.GetNumSpecializationsForClassID", "GetNumSpecializationsForClassID" }, class)
    end
    return out
end)

-- S8: the specialization and talent group counts: GetNumSpecGroups, GetActiveSpecGroup, GetNumTalentGroups, GetActiveTalentGroup.
G.idle("S8", function()
    return {
        numSpecGroupsC = G.ret("C_SpecializationInfo.GetNumSpecGroups"),
        numSpecGroups = G.ret("GetNumSpecGroups"),
        activeSpecGroupC = G.ret("C_SpecializationInfo.GetActiveSpecGroup"),
        activeSpecGroup = G.ret("GetActiveSpecGroup"),
        numTalentGroups = G.ret("GetNumTalentGroups"),
        activeTalentGroup = G.ret("GetActiveTalentGroup"),
    }
end)

-- S11: C_SpellBook.FindSpellBookSlotForSpell for an unlearned id, with IsSpellKnown of the same id and the Auto Attack id as a contrast.
G.idle("S11", function()
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    return {
        unknown = G.ret("C_SpellBook.FindSpellBookSlotForSpell", 999999999),
        unknownHidden = G.ret("C_SpellBook.FindSpellBookSlotForSpell", 999999999, true, true, true),
        unknownBank = G.ret("C_SpellBook.FindSpellBookSlotForSpell", 999999999, false, false, false, false, false),
        autoAttack = G.ret("C_SpellBook.FindSpellBookSlotForSpell", 6603),
        isKnown = G.ret("IsSpellKnown", 999999999),
        playerBank = bank,
    }
end)

-- S13: the trait tree hash (C_Traits.GetTreeHash) of each tree of the player's class and the config ids C_Traits.GetConfigIDBySystemID answers
-- for the system ids 1 to 12. The import string itself is not read: GenerateImportString needs a real loadout.
G.idle("S13", function()
    local out = { classID = classID(), hasGenerateImportString = type(G.resolve("C_Traits.GenerateImportString")) == "function", hashes = {}, systems = {} }
    local trees = type(G.resolve("C_ClassTalents.GetTraitTreeForSpec")) == "function" and playerTrees() or {}
    for i, tree in ipairs(trees) do
        local r = pack(pcall(C_Traits.GetTreeHash, tree))
        out.hashes[i] = { treeID = tree, ok = r[1], type = type(r[2]), v = r[1] and tx(r[2], 2) or { err = G.text(tostring(r[2])) } }
    end
    for sys = 1, 12 do
        local r = G.ret("C_Traits.GetConfigIDBySystemID", sys)
        if r.v and r.v[1] ~= nil then out.systems[sys] = r end
    end
    return out
end)

-- U4: the idle health and power of the character (UnitHealth, UnitHealthMax, UnitPower, UnitPowerMax, UnitPowerType) with the level;
-- the fresh character gives the level 1 answer.
G.idle("U4", function()
    return { level = lvl(), health = G.ret("UnitHealth", "player"), healthMax = G.ret("UnitHealthMax", "player"),
        power = G.ret("UnitPower", "player"), powerMax = G.ret("UnitPowerMax", "player"), powerType = G.ret("UnitPowerType", "player") }
end)

-- U13: the maximum level: GetMaxPlayerLevel, GetMaxLevelForPlayerExpansion and MAX_PLAYER_LEVEL_TABLE (numbers only).
G.idle("U13", function()
    local t = rawget(_G, "MAX_PLAYER_LEVEL_TABLE")
    local tableOut
    if type(t) == "table" then tableOut = {}; for k, v in pairs(t) do if type(k) == "number" and type(v) == "number" then tableOut[k] = v end end end
    return { max = G.ret("GetMaxPlayerLevel"), forExpansion = G.ret("GetMaxLevelForPlayerExpansion"), levelTable = tableOut or { isNil = t == nil } }
end)
