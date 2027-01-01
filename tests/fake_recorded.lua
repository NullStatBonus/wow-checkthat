-- Offline level 9: the static game data CTProbe v17 recorded (ct recordings: <client>-atlases.json, -spellflags.json, -traits.json,
-- -itemclasses.json, -widgets.json, the "instant" rows of -items.json and the area, group fields of -maps.json). return function(st, rec, ctx)
-- -> the paths installed. rec is H.recordedData(client, dirs) (the maps and items entries are env.data, see H.harvestData).
--
-- A function is replaced only where the client has it and a stub, a typed default (tests/fake_typed.lua), a picked answer
-- (tests/fake_defaults.lua) or a measured-values answer holds it. A model (tests/fake_blizzard.lua, tests/fake_encoding.lua, the harness) and an
-- answer an addon claimed stay. Each replacement answers from the recording for an id or name the recording has, and keeps the answer it
-- replaced for any other, so a client with no recording of a kind (or a recording without that id) answers as before. The call does not reach
-- st.onDefault: a recorded answer is not a default. installedFrom reads "fake_recorded.lua".
-- Where a function is also a model of the character (item info: an item that has not loaded answers nothing), the recording feeds the
-- model: the replacement wraps the model's answer and fills only what it lacks (the gate of st.gateItems, which the runner puts over the item
-- functions after the mocks, still answers nothing for an item that is not cached).
local function lookup(path)
    local ns, member = path:match("^([^.]+)%.(.+)$")
    local holder = ns and rawget(_G, ns) or _G
    if type(holder) ~= "table" then return nil end
    return holder, ns and member or path
end
local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = copy(x) end
    return out
end
local function rv(r, i) -- value i of a recorded widget reading { n = count, [i] = value }
    if type(r) ~= "table" then return nil end
    local v = r[i]
    if v == nil then v = r[tostring(i)] end
    return v
end
local function idOf(x) -- an item or spell id from a number, "item:123" or "123"
    if type(x) == "number" then return x end
    if type(x) == "string" then return tonumber(x) or tonumber(x:match("item:(%d+)") or x:match("spell:(%d+)")) end
end
local function renum(v) -- a decoded JSON object whose keys are digits keeps number keys, at every depth ("1" and 1 are one id here)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[tonumber(k) or k] = renum(x) end
    return out
end
local REPLACES = { ["fake_typed.lua"] = true, ["fake_typed.lua (nothing)"] = true, ["fake_defaults.lua"] = true, ["measured-values"] = true }
-- A state model (tests/fake_character.lua, tests/fake_capi.lua and its item database) keeps its answer; the recording feeds it: the recorded
-- answer comes only where the model answers nothing, only nils or an empty list (an id the model has no state or data for).
local FEEDS = { ["fake_final.lua"] = true, ["character-state"] = true, ["capi-state"] = true, ["item-database"] = true, harvest = true }
local function pack(...) return { n = select("#", ...), ... } end
local function empty(got)
    for i = 1, got.n do
        local v = got[i]
        if v ~= nil and not (type(v) == "table" and next(v) == nil and getmetatable(v) == nil) then return false end
    end
    return true
end

-- Forever 71542, Friz at UI scale .99, 1440 physical pixels high. Each entry
-- is the measured width in pixels of X<char>X, ASCII 32 to 122. These are
-- contextual samples, not independent glyph advances.
local friz = {
    [10] = { em = 20,
        34, 38, 42, 42, 40, 44, 46, 38, 36, 36, 42, 42, 34, 37, 34, 38,
        42, 42, 42, 42, 42, 42, 42, 42, 42, 42, 34, 34, 39, 42, 39, 40,
        46, 44, 42, 42, 44, 40, 38, 45, 45, 35, 35, 42, 40, 49, 44, 46,
        40, 46, 42, 41, 40, 44, 42, 49, 43, 42, 42, 36, 37, 36, 39, 39,
        39, 40, 41, 39, 41, 41, 36, 41, 41, 34, 34, 40, 34, 47, 41, 41,
        41, 41, 36, 38, 36, 41, 40, 45, 40, 39, 39,
    },
    [12] = { em = 23,
        39, 43, 48, 48, 46, 50, 52, 43, 41, 41, 48, 48, 39, 41, 39, 43,
        48, 48, 48, 48, 48, 48, 48, 48, 48, 48, 39, 39, 45, 48, 45, 45,
        53, 50, 47, 47, 49, 46, 44, 51, 51, 40, 40, 48, 46, 56, 51, 50,
        46, 51, 47, 46, 45, 50, 48, 56, 49, 48, 48, 41, 42, 41, 45, 45,
        45, 45, 46, 45, 47, 45, 41, 47, 46, 39, 39, 45, 39, 54, 47, 46,
        47, 47, 41, 44, 41, 46, 46, 52, 46, 45, 45,
    },
}
local function frizWidth(st, self, font, size, text)
    local sample = friz[size]
    -- Era 71313 ships the same font file. Its two panel widths support this
    -- estimate within three pixels. Exact recordings still take precedence.
    local build = st.surface and st.surface.build
    if not sample or (build ~= "1.60.1.71542" and build ~= "1.60.1.71619" and build ~= "1.15.9.71313")
        or font ~= "Fonts\\FRIZQT__.TTF" or text:find("[^ -z]") then return end
    local screen = st.character and st.character.state().screen
    if not (screen and screen.height) then return end
    local scale = self:GetEffectiveScale() * screen.height / 768
    local line = math.floor(size * scale + .5)
    if line < 10 or line > 45 then return end
    local total = 0
    for i = 1, #text do total = total + sample[text:byte(i) - 31] end
    -- Subtract two thirds of XXX per sample. Round once for the complete
    -- string using the same physical line + 1 estimate as the renderer.
    local width = total - #text * sample[string.byte("X") - 31] * 2 / 3
    return math.floor(width * (line + 1) / sample.em + .5) / scale
end

return function(st, rec, ctx)
    local installed = {}
    local data = ctx.data or {}
    local function install(path, make, overModel) -- overModel: the recording answers over a state model's idle answer (it checks the state itself)
        local holder, key = lookup(path)
        local current = holder and rawget(holder, key)
        if type(current) ~= "function" then return end -- the client lacks the name: nothing is invented
        local from = st.installedFrom and st.installedFrom[path]
        local g = st.generated and st.generated[path]
        local isStub = from == nil and g ~= nil and g ~= true and current == g
        if not (isStub or REPLACES[from] or FEEDS[from]) then return end
        if FEEDS[from] and not overModel then
            local model = current
            rawset(holder, key, function(...)
                local got = pack(model(...))
                if not empty(got) then return unpack(got, 1, got.n) end
                return make(function() return unpack(got, 1, got.n) end)(...)
            end)
            installed[#installed + 1] = path
            return -- the model still answers: its source stays (the coverage report counts it modeled)
        else
            rawset(holder, key, make(current))
        end
        st.installedFrom[path] = "fake_recorded.lua"
        installed[#installed + 1] = path
    end
    local function each(paths, make, overModel) for _, p in ipairs(paths) do install(p, make, overModel) end end

    ---------------------------------------------------------------- atlases (C_Texture.GetAtlasInfo, GetAtlasInfo, SetAtlas, CreateAtlasMarkupWithAtlasSize)
    local atlases, lowered = rec.atlases or {}, {}
    for name in pairs(atlases) do lowered[name:lower()] = name end
    local function atlas(name)
        if type(name) ~= "string" then return nil end
        local key = atlases[name] and name or lowered[name:lower()]
        return atlases[key], key
    end
    if next(atlases) then
        install("C_Texture.GetAtlasInfo", function(before)
            return function(name, ...)
                local e, key = atlas(name)
                if not e then return before(name, ...) end
                local out = copy(e)
                out.elementName = out.elementName or key
                out.rawSize = out.rawSize or (out.width and { x = out.width, y = out.height }) or nil
                return out
            end
        end)
        -- The legacy global (Era): filename or file id, width, height, the four coordinates, tiling.
        install("GetAtlasInfo", function(before)
            return function(name)
                local e = atlas(name)
                if not e then return before(name) end
                return e.filename or e.file, e.width, e.height, e.leftTexCoord, e.rightTexCoord, e.topTexCoord, e.bottomTexCoord,
                    e.tilesHorizontally, e.tilesVertically
            end
        end)
        -- Blizzard_SharedXMLBase/TextureUtil.lua: CreateAtlasMarkupWithAtlasSize reads C_Texture.GetAtlasInfo for the size (a client that lacks
        -- the function keeps lacking it).
        install("CreateAtlasMarkupWithAtlasSize", function(before)
            return function(atlasName, offsetX, offsetY, r, g, b, scale)
                local info = _G.C_Texture.GetAtlasInfo(atlasName)
                local round = rawget(_G, "Round") or function(x) return math.floor(x + 0.5) end
                local width = scale and round(info.width * scale) or info.width
                local height = scale and round(info.height * scale) or info.height
                return _G.CreateAtlasMarkup(atlasName, width, height, offsetX, offsetY, r, g, b)
            end
        end)
    end

    ---------------------------------------------------------------- spell flags
    -- The spell flags (a 5 MB file) are decoded on the first call that reads one (perf/surface-cache); ctx.has tells without decoding them.
    local has = ctx.has or function(t, k) return type(t[k]) == "table" and next(t[k]) ~= nil end
    -- A table is kept only once its source is built whole (rawset in rec): a decode that failed is tried again on the next read.
    local flags = setmetatable({}, { __index = function(t, k)
        local src = rec.spellflags
        if rawget(rec, "spellflags") ~= nil then setmetatable(t, nil) end
        for id, e in pairs(renum(src or {})) do rawset(t, id, e) end
        return rawget(t, k)
    end })
    if has(rec, "spellflags") then
        local function flagID(x)
            if type(x) == "number" then return x end
            if type(x) == "string" then return st.lookupSpell(x) end
        end
        local function boolFn(field, paths)
            each(paths, function(before)
                return function(...)
                    local x, book = ...
                    if field == "hasRange" and st.level10 and book == nil then -- a range that the test gave the spell
                        local _, row, own = st.lookupSpell(x)
                        if own and (row.hasRange ~= nil or row.maxRange ~= nil) then return st.spellReaches(row) end
                    end
                    local e = book == nil and flags[flagID(x)] -- IsPassiveSpell(index, bookType) names a spell book slot
                    if e and e[field] ~= nil then return e[field] end
                    return before(...) -- a synthetic nil would change the measured lookup key
                end
            end)
        end
        boolFn("passive", { "IsPassiveSpell", "C_Spell.IsSpellPassive" })
        boolFn("harmful", { "IsHarmfulSpell", "C_Spell.IsSpellHarmful" })
        boolFn("helpful", { "IsHelpfulSpell", "C_Spell.IsSpellHelpful" })
        boolFn("hasRange", { "SpellHasRange", "C_Spell.SpellHasRange" })
        boolFn("autoRepeat", { "IsAutoRepeatSpell", "C_Spell.IsAutoRepeatSpell" })
        boolFn("important", { "IsSpellImportant", "C_Spell.IsSpellImportant" })
        local function valueFn(field, paths)
            each(paths, function(before)
                return function(x, ...)
                    local e = flags[flagID(x)]
                    if e and e[field] ~= nil then return e[field] end
                    return before(x, ...)
                end
            end)
        end
        valueFn("subtext", { "GetSpellSubtext", "C_Spell.GetSpellSubtext" })
        valueFn("description", { "GetSpellDescription", "C_Spell.GetSpellDescription" })
        valueFn("maxStacks", { "GetSpellMaxCumulativeAuraApplications", "C_Spell.GetSpellMaxCumulativeAuraApplications" })
        each({ "GetSpellBaseCooldown", "C_Spell.GetSpellBaseCooldown" }, function(before)
            return function(x, ...)
                local e = flags[flagID(x)]
                if e and (e.baseCooldown ~= nil or e.baseGcd ~= nil) then return e.baseCooldown, e.baseGcd end
                return before(x, ...)
            end
        end)
        each({ "IsUsableSpell", "C_Spell.IsSpellUsable" }, function(before)
            return function(x, ...)
                local e = flags[flagID(x)]
                if e and e.usable ~= nil then return e.usable, e.noMana end
                return before(x, ...)
            end
        end)
        each({ "GetSpellPowerCost", "C_Spell.GetSpellPowerCost" }, function(before)
            return function(x, ...)
                local id = flagID(x)
                local costs = st.character.state().player.spellCosts
                if costs and costs[id] ~= nil then return before(x, ...) end
                local e = flags[id]
                if e and type(e.powerCost) == "table" then return copy(e.powerCost) end
                return before(x, ...)
            end
        end)
    end
    local schools = setmetatable({}, { __index = function(_, k) local s = rec.schoolStrings; return s and s[k] end })
    if has(rec, "schoolStrings") then
        install("GetSchoolString", function(before)
            return function(school) return schools[school] or before(school) end
        end)
        -- C_Spell.GetSchoolString answers the same strings, so a mask of several schools has its measured name (gap S10: Holystrike for 3, Chaos for 127).
        local holder, key = lookup("C_Spell.GetSchoolString")
        local model = holder and rawget(holder, key)
        if type(model) == "function" then
            rawset(holder, key, function(school) local s = model(school); if s ~= nil then return s end; return schools[school] end)
        end
    end

    ---------------------------------------------------------------- talents and traits
    local traits = renum(rec.traits or {})
    -- A tab without a name is not used: the Era recording (CTProbe v17) holds the talents of the tester's class only, with no tab name and no class,
    -- so it cannot be told apart from another class's trees; the character model keeps answering then.
    local tabs = {}
    for i, t in pairs(traits.tabs or {}) do if type(t) == "table" and type(t.name) == "string" then tabs[i] = t end end
    if next(tabs) then -- Era: the trees of the recorded character's class, with no points spent unless a test gives the character some
        local function tab(i) return tabs[i] end
        local function talent(t, i) local x = tab(t); return x and type(x.talents) == "table" and x.talents[i] or nil end
        -- The character's talents (ctx.character({ talents = { tabs = ... } })) are state: they answer when a test gave them; the recorded trees
        -- answer for the idle character, with no points spent.
        local function own() local s = st.character and st.character.state and st.character.state(); return s and s.talents and s.talents.tabs ~= nil end
        local function ranks() return 0 end
        local function count(t) local n = 0; for _ in pairs(t.talents or {}) do n = n + 1 end return n end
        local function spent(t) local n = 0; for i in pairs(tab(t).talents or {}) do n = n + ranks(t, i) end return n end
        install("GetNumTalentTabs", function(before)
            return function(...) if own() then return before(...) end local n = 0; for _ in pairs(tabs) do n = n + 1 end return n end
        end, true)
        install("GetTalentTabInfo", function(before)
            return function(t, ...)
                local inspect, pet, group = ...
                local x = not inspect and not pet and not group and not own() and tab(t)
                if not x then return before(t, ...) end
                if ctx.client == "era" then
                    return x.id or t, x.name, x.description or "", x.icon, spent(t), x.background, 0, x.isUnlocked ~= false
                end
                return x.name, x.icon, spent(t), x.background, 0
            end
        end, true)
        install("GetNumTalents", function(before)
            return function(t, ...) local x = not own() and tab(t); if not x then return before(t, ...) end return count(x) end
        end, true)
        install("GetTalentInfo", function(before)
            return function(t, i, ...)
                local inspect, pet, group = ...
                local x = not inspect and not pet and not group and not own() and talent(t, i)
                if not x then return before(t, i, ...) end
                local rank = ranks(t, i)
                if ctx.client == "era" then
                    return x.name, x.icon, x.tier, x.column, rank, x.maxRank, true, rank, true,
                        x.exceptional == true, x.hasGoldBorder == true, x.id
                end
                -- name, icon, tier, column, rank, maxRank, isExceptional, available. Measured (CTProbe v19, Era 1.15.9, gap S5): every talent of a
                -- fresh level 1 and a level 10 character answers available true, at any tier.
                return x.name, x.icon, x.tier, x.column, rank, x.maxRank, x.exceptional or false, true, rank, true
            end
        end, true)
        install("GetTalentPrereqs", function(before)
            return function(t, i, ...)
                local x = not own() and talent(t, i)
                if not x then return before(t, i, ...) end
                local out = {}
                for _, p in ipairs(x.prereqs or {}) do out[#out + 1] = p.tier; out[#out + 1] = p.column; out[#out + 1] = false end
                return unpack(out)
            end
        end, true)
    end
    local specs, entries, defs = traits.specs or {}, traits.entries or {}, traits.definitions or {}
    local byClass = {}
    if next(specs) then -- Forever: the talent trees of every specialization
        local byTree = {}
        for specID, s in pairs(specs) do
            if s.treeID then byTree[s.treeID] = s end
            if s.classID then byClass[s.classID] = byClass[s.classID] or {}; byClass[s.classID][s.index or 0] = specID end
        end
        local function node(id) for _, s in pairs(specs) do local n = s.nodes and s.nodes[id]; if n then return n end end end
        install("C_ClassTalents.GetTraitTreeForSpec", function(before)
            return function(specID, ...) local s = specs[specID]; if s and s.treeID then return s.treeID end return before(specID, ...) end
        end)
        install("C_Traits.GetTreeNodes", function(before)
            return function(treeID, ...)
                local state = st.character and st.character.state()
                local trees = state and state.traits and state.traits.trees
                if trees and trees[treeID] and trees[treeID].nodes then return before(treeID, ...) end
                local s = byTree[treeID]
                if not s then return before(treeID, ...) end
                local out = {}
                for id in pairs(s.nodes or {}) do out[#out + 1] = id end
                table.sort(out)
                return out
            end
        end)
        install("C_Traits.GetNodeInfo", function(before)
            return function(configID, nodeID, ...)
                local n = node(nodeID)
                if not n then return before(configID, nodeID, ...) end
                -- ranks stay 0 for an idle character with no loadout (a talent a test buys is the model's to keep)
                return { ID = nodeID, type = n.type, maxRanks = n.maxRanks, posX = n.posX, posY = n.posY, flags = n.flags, entryIDs = copy(n.entryIDs or {}),
                    ranksPurchased = 0, currentRank = 0, activeRank = 0, canPurchaseRank = false, canRefundRank = false, isAvailable = false,
                    isVisible = true, isSelectable = false }
            end
        end)
        install("C_Traits.GetEntryInfo", function(before)
            return function(configID, entryID, ...)
                local e = entries[entryID]
                if not e then return before(configID, entryID, ...) end
                return { definitionID = e.definitionID, type = e.type, maxRanks = e.maxRanks, isAvailable = false }
            end
        end)
        install("C_Traits.GetDefinitionInfo", function(before)
            return function(definitionID, ...)
                local d = defs[definitionID]
                if not d then return before(definitionID, ...) end
                return { spellID = d.spellID }
            end
        end)
        each({ "GetNumSpecializationsForClassID", "C_SpecializationInfo.GetNumSpecializationsForClassID" }, function(before)
            return function(classID, ...)
                local list = byClass[classID]
                if list and #list > 0 then return #list end
                return before(classID, ...)
            end
        end)
    end
    -- S3 measures class catalogs on both clients, and Warrior and Hunter trees on Era.
    local calibration = rec.talentCalibration
    if calibration or next(byClass) then
        each({ "GetSpecializationInfoForClassID", "C_SpecializationInfo.GetSpecializationInfoForClassID" }, function(before)
            return function(classID, index, gender)
                local specID = byClass[classID] and byClass[classID][index]
                local s = specID and specs[specID]
                local catalog = gender == nil and calibration and calibration.specs[classID]
                if catalog and type(index) == "number" and index % 1 == 0 and index >= 1 and index <= 3 then
                    local spec = catalog[index]
                    if not spec then return end
                    return spec.id, spec.name, "", spec.icon, (s and s.role) or "", false, false, nil, nil
                end
                if s then return specID, s.name or ("Spec " .. tostring(specID)), "", s.icon or 134400, s.role or "DAMAGER" end
                return before(classID, index, gender)
            end
        end, calibration ~= nil)
    end
    if calibration and not next(tabs) then
        local function measuredTab(index, inspect, pet, group)
            if inspect or pet or group then return end
            local state = st.character.state()
            if state.talents and state.talents.tabs then return end
            local _, _, classID = UnitClass("player")
            local tree = calibration.trees[classID]
            return tree and tree[index], classID
        end
        install("C_SpecializationInfo.GetSpecializationInfo", function(before)
            return function(index, inspect, pet, target, sex, group, class)
                local tab, classID = measuredTab(index, inspect, pet, group)
                local spec = calibration.specs[classID] and calibration.specs[classID][index]
                if spec and target == nil and sex == nil and class == nil then
                    if tab then return spec.id, tab.name, "", tab.icon, nil, nil, 0, tab.background, 0, true end
                    if ctx.client == "forever" then
                        local details = st.specByID and st.specByID[spec.id] or {}
                        return spec.id, spec.name, "", spec.icon, details.role, details.primaryStat, 0, nil, 0, true
                    end
                end
                return before(index, inspect, pet, target, sex, group, class)
            end
        end, true)
        if next(calibration.trees) then
            install("GetNumTalents", function(before)
                return function(index, ...)
                    local tab = measuredTab(index, ...)
                    if tab then return #tab.talents end
                    return before(index, ...)
                end
            end, true)
            install("C_SpecializationInfo.GetTalentInfo", function(before)
                return function(query)
                    if type(query) == "table" and query.specializationIndex and query.talentIndex and not query.target then
                        local tab, classID = measuredTab(query.specializationIndex, query.isInspect, query.isPet, query.groupIndex)
                        local talent = tab and tab.talents[query.talentIndex]
                        local availability = calibration.availability[classID]
                        local flags
                        if availability and availability.level == UnitLevel("player") and availability.tabs then
                            local row = availability.tabs[query.specializationIndex]
                            flags = row and row[query.talentIndex]
                        end
                        if talent then
                            return { name = talent.name, icon = talent.icon, tier = talent.tier, column = talent.column, rank = 0,
                                maxRank = talent.maxRank, meetsPrereq = flags and flags.available, previewRank = 0,
                                isExceptional = flags and flags.exceptional }
                        end
                    end
                    return before(query)
                end
            end, true)
            install("GetTalentPrereqs", function(before)
                return function(index, talentIndex, ...)
                    local tab = measuredTab(index, ...)
                    local talent = tab and tab.talents[talentIndex]
                    if not talent then return before(index, talentIndex, ...) end
                    local out = {}
                    for _, req in ipairs(talent.prereqs) do
                        out[#out + 1], out[#out + 2], out[#out + 3] = req.tier, req.column, false
                    end
                    return unpack(out)
                end
            end, true)
        end
    end

    ---------------------------------------------------------------- item classes
    local classes = renum(rec.itemclasses or {})
    if next(classes) then
        each({ "GetItemClassInfo", "C_Item.GetItemClassInfo" }, function(before)
            return function(id, ...) local c = classes[id]; if c and c.name then return c.name end return before(id, ...) end
        end)
        each({ "GetItemSubClassInfo", "C_Item.GetItemSubClassInfo" }, function(before)
            return function(class, sub, ...)
                local c = classes[class]
                local s = c and type(c.sub) == "table" and c.sub[sub]
                if s and s.name then return s.name, s.isArmorType == true end
                return before(class, sub, ...)
            end
        end)
    end

    ---------------------------------------------------------------- items (static fields feed the item model)
    -- The items (5 MB files) are decoded on the first call that reads one (perf/surface-cache).
    local items = setmetatable({}, { __index = function(_, k) local all = data.items; return all and all[k] end })
    local instant = setmetatable({}, { __index = function(t, k)
        local src = rec.instant
        if rawget(rec, "instant") ~= nil then setmetatable(t, nil) end
        for id, row in pairs(renum(src or {})) do rawset(t, id, row) end
        return rawget(t, k)
    end })
    if has(data, "items") or has(rec, "instant") then
        local function className(c) local x = classes[c]; return x and x.name or nil end
        local function subName(c, s) local x = classes[c]; x = x and x.sub and x.sub[s]; return x and x.name or nil end
        -- GetItemInfo: nReturns values, with the positions in nilReturns nil. A value the model answered stays; what it lacks is filled.
        local function pack(...) return { n = select("#", ...), ... } end
        local function info(before, path)
            return function(x, ...)
                local id = idOf(x)
                local e = id and items[id]
                if not (e and e.name) then return before(x, ...) end
                -- A recorded item is known like a harvested one: the model is asked only when its database has the item, so it does not
                -- mark the item uncached (tests/fake_capi.lua asks the client for an item it lacks).
                local db = st.capi and st.capi.item
                local r = (not db or db(x) ~= nil) and pack(before(x, ...)) or { n = 0 }
                -- The collector blanks character fields in recorded links. Preserve populated links.
                if type(r[2]) == "string" and r[2]:match("|Hitem:%d+:+|h") then r[2] = nil end
                local fill = { [1] = e.name, [2] = st.character.itemLink(id, e.name, tonumber(e.quality) or 1), [3] = e.quality, [4] = e.level,
                    [5] = e.minLevel, [8] = e.maxStack, [9] = e.equipLoc, [10] = e.icon, [11] = e.sellPrice,
                    [12] = e.classID, [13] = e.subClassID, [14] = e.bindType, [15] = e.expansionID,
                    [16] = e.setID, [17] = e.isCraftingReagent, [18] = e.itemDescription }
                if e.classID then fill[6] = className(e.classID) end
                if e.classID and e.subClassID then fill[7] = subName(e.classID, e.subClassID) end
                for _, p in ipairs(e.nilReturns or {}) do fill[p] = nil end -- a recorded nil fills nothing; it never clears a value the model gave
                for p, v in pairs(fill) do if r[p] == nil then r[p] = v end end
                local n = math.max(tonumber(e.nReturns) or r.n, r.n) -- recorded counts never cut a value the model gave
                for p in pairs(fill) do if p > n then n = p end end
                -- A recorded arity alone cannot supply the values absent from a partial harvest.
                if st.onChosen and e.nReturns then
                    local unused
                    for p = 1, tonumber(e.nReturns) or 0 do
                        if r[p] == nil then
                            local recordedNil = false
                            for _, pos in ipairs(e.nilReturns or {}) do
                                if pos == p then recordedNil = true; break end
                            end
                            if not recordedNil then
                                unused = unused or st.unusedItemInfo and st.unusedItemInfo() or {}
                                if not unused[p] then st.onChosen(path); break end
                            end
                        end
                    end
                end
                return unpack(r, 1, math.max(n, 1))
            end
        end
        for _, path in ipairs({ "GetItemInfo", "C_Item.GetItemInfo" }) do
            install(path, function(before) return info(before, path) end, true)
        end
        local function field(names, get)
            each(names, function(before)
                return function(x, ...)
                    local id = idOf(x)
                    local e = id and items[id]
                    if e and select("#", get(e)) > 0 then return get(e) end
                    return before(x, ...)
                end
            end)
        end
        field({ "GetItemFamily", "C_Item.GetItemFamily" }, function(e) if e.family ~= nil then return e.family end end)
        field({ "GetItemSpell", "C_Item.GetItemSpell" }, function(e) if e.spellName ~= nil or e.spellID ~= nil then return e.spellName, e.spellID end end)
        field({ "IsUsableItem", "C_Item.IsUsableItem" }, function(e) if e.usable ~= nil then return e.usable, e.noMana end end)
        field({ "GetItemSetInfo", "C_Item.GetItemSetInfo" }, function(e) if e.set ~= nil then return e.set end end)
        field({ "IsItemKeystoneByID", "C_Item.IsItemKeystoneByID" }, function(e) if e.isKeystone ~= nil then return e.isKeystone end end)
        each({ "GetItemStats", "C_Item.GetItemStats" }, function(before)
            return function(x, ...)
                -- CTProbe harvests stats by item link. Numeric IDs have separate measured answers.
                if type(x) == "number" then return before(x, ...) end
                local id = idOf(x)
                local e = id and items[id]
                if not (e and type(e.stats) == "table") then return before(x, ...) end
                local into = ...
                local out = type(into) == "table" and into or {}
                for k, v in pairs(e.stats) do out[k] = v end
                return out
            end
        end)
        each({ "GetItemInfoInstant", "C_Item.GetItemInfoInstant" }, function(before)
            return function(x, ...)
                local id = idOf(x)
                local e, row = id and items[id], id and instant[id]
                if row and type(row.v) == "table" then
                    local out = {}
                    for p = 1, tonumber(row.n) or 0 do out[p] = row.v[p] or row.v[tostring(p)] end
                    return unpack(out, 1, tonumber(row.n) or 0)
                end
                if e and e.classID ~= nil then
                    return id, e.classID and className(e.classID), e.classID and e.subClassID and subName(e.classID, e.subClassID), e.equipLoc, e.icon, e.classID, e.subClassID
                end
                return before(x, ...)
            end
        end)
        -- Level 10: a type name that the recording hides comes from the functions that name item types, whichever part answered (#1108).
        local function named(id, class, sub, equipLoc, icon, classID, subClassID, ...)
            if classID and type(class) == "string" and class:find("^x+$") then class = _G.C_Item.GetItemClassInfo(classID) or class end
            if subClassID and type(sub) == "string" and sub:find("^x+$") then sub = _G.C_Item.GetItemSubClassInfo(classID, subClassID) or sub end
            return id, class, sub, equipLoc, icon, classID, subClassID, ...
        end
        for _, path in ipairs(st.level10 and { "GetItemInfoInstant", "C_Item.GetItemInfoInstant" } or {}) do
            local holder, key = lookup(path)
            local answer = holder and rawget(holder, key)
            if type(answer) == "function" then
                rawset(holder, key, function(...)
                    local got = pack(answer(...))
                    if got.n < 7 then return unpack(got, 1, got.n) end -- no item
                    return named(unpack(got, 1, got.n))
                end)
            end
        end
    end

    ---------------------------------------------------------------- maps: C_Map.GetMapGroupID and GetMapGroupMembersInfo have one model,
    -- tests/fake_capi_state.lua, which reads the same map rows (group, groupIndex) and the groups a test sets (ctx.state mapGroups).

    ---------------------------------------------------------------- the mouse
    local w = rec.widgets or {}
    st.measuredWidgets = next(w) and w or nil -- the widget model reads the measured defaults here (tests/fake_recorded.lua installs its own answers)
    local cursor = w.cursor
    if type(cursor) == "table" and type(cursor.mouseFoci) == "table" and cursor.mouseFoci.n ~= nil then
        -- GetMouseFoci answers a list: with the cursor over the world (the idle character) the game lists WorldFrame, and an empty list when
        -- the client measured none. The object type the probe saw is kept in first.object.
        local n = tonumber(cursor.mouseFoci.n) or 0
        install("GetMouseFoci", function(before)
            return function()
                if n > 0 and type(rawget(_G, "WorldFrame")) == "table" then return { _G.WorldFrame } end
                return {}
            end
        end)
    end

    ---------------------------------------------------------------- widgets
    if st.frames then
        local frames = st.frames
        frames.noAnswer9 = frames.noAnswer9 or {}
        local NO = frames.noAnswer9
        local S = setmetatable({}, { __mode = "k" })
        frames.recordedWidgetState = S -- available to the opt-in visual inspector
        local M = {}
        local REGION = { texture = true, fontstring = true, line = true, masktexture = true, animationgroup = true, animation = true }
        local function kindOf(self) return tostring(rawget(self, "kind") or "Frame") end
        local function frameLike(self) return not REGION[kindOf(self):lower()] end
        local function typeRow(section, self) -- A Frame sample cannot override a different widget type.
            local rows = type(section) == "table" and section or {}
            local k = kindOf(self):lower()
            for name, row in pairs(rows) do if name:lower() == k then return row end end
        end
        local levels = w.levels
        local lv = type(levels) == "table" and levels or nil
        local uiParent = lv and lv.uiParent
        local function recordedLevel(r) return type(r) == "table" and rv(r.level, 1) or nil end
        local function recordedStrata(r) return type(r) == "table" and rv(r.strata, 1) or nil end
        local delta = lv and lv.underDialog7 and recordedLevel(lv.underDialog7) and recordedLevel(lv.underDialog7) - 7 or nil
        local followsStrata = lv and lv.afterParentStrata and recordedStrata(lv.afterParentStrata) == "TOOLTIP"
        local followsLevel = lv and lv.afterParentLevel and delta and recordedLevel(lv.afterParentLevel) == 20 + delta
        local function parentOf(self)
            local s = S[self]
            return s and s.parent
        end
        local function isUIParent(p) return p == nil or p == rawget(_G, "UIParent") end
        local function state(self)
            local s = S[self]
            if not s then s = { parent = nil, lazy = true }; S[self] = s end
            return s
        end
        -- The parent now (Frame:SetParent moves it), and only a frame counts: a function, a plain table or a region as parent is no parent here.
        local function liveParent(self)
            local s = state(self)
            local gp = self.GetParent
            local ok, p
            if type(gp) == "function" then
                ok, p = pcall(gp, self)
            else
                ok = false
            end
            if not ok then p = s.parent end
            if type(p) ~= "table" or not frameLike(p) or type(p.GetFrameStrata) ~= "function" or type(p.GetFrameLevel) ~= "function" then return nil end
            return p
        end
        local baseStrata = lv and recordedStrata(lv.underUIParent)
        local baseLevel = lv and recordedLevel(lv.underUIParent)
        local function strata(self)
            local s = state(self)
            if s.strata then return s.strata end
            local p = liveParent(self)
            if self == rawget(_G, "UIParent") and uiParent then return recordedStrata(uiParent) end
            if not isUIParent(p) then
                if followsStrata then return p:GetFrameStrata() end
                return s.strata0 or p:GetFrameStrata()
            end
            return s.strata0 or baseStrata
        end
        local function level(self)
            local s = state(self)
            if s.level then return s.level end
            local p = liveParent(self)
            if self == rawget(_G, "UIParent") and uiParent then return recordedLevel(uiParent) end
            if not isUIParent(p) and delta then
                if followsLevel then return p:GetFrameLevel() + delta end
                return s.level0 or (p:GetFrameLevel() + delta)
            end
            return s.level0 or baseLevel
        end
        -- Frame:GetFrameLevel and GetFrameStrata (measured, CTProbe v17): a frame under UIParent starts at the recorded level and strata; a child
        -- starts one level (the recorded step) over its parent in the parent's strata, and keeps following the parent until it is set itself.
        if lv and baseLevel then
            frames.created9 = function(made, parent, kind)
                if REGION[tostring(kind):lower()] then return end
                local s = { parent = parent }
                S[made] = s
                if made == rawget(_G, "UIParent") and uiParent then
                    s.strata0, s.level0 = recordedStrata(uiParent), recordedLevel(uiParent)
                elseif type(parent) == "table" and not isUIParent(parent) and frameLike(parent) then
                    local ps = S[parent]
                    if ps and ps.strata then s.strata0 = ps.strata
                    elseif ps and ps.strata0 and not followsStrata then s.strata0 = ps.strata0
                    elseif not followsStrata then s.strata0 = strata(made)
                    else s.strata0 = ps and (ps.strata or ps.strata0) or strata(parent) end
                    if delta then
                        if ps and ps.level then s.level0 = ps.level + delta
                        elseif ps and ps.level0 then s.level0 = ps.level0 + delta
                        else s.level0 = level(parent) + delta end
                    else
                        s.level0 = baseLevel
                    end
                else
                    s.strata0, s.level0 = baseStrata, baseLevel
                end
            end
            M.GetFrameLevel = function(self) if not frameLike(self) then return NO end return level(self) end
            M.GetFrameStrata = function(self) if not frameLike(self) then return NO end return strata(self) end
            -- A setter also reaches the widget state model (tests/fake_widgetstate.lua, NO passes the call on), so the mouse focus and the other
            -- readers of that model see the same level and strata.
            M.SetFrameLevel = function(self, l) if frameLike(self) then state(self).level = tonumber(l) end return NO end
            M.SetFrameStrata = function(self, s) if frameLike(self) then state(self).strata = s end return NO end
        end
        -- New-frame defaults: mouse, keyboard, wheel, movable, resizable, clamped, user placed.
        local DEFAULTS = { IsMouseEnabled = "EnableMouse", IsKeyboardEnabled = "EnableKeyboard", IsMouseWheelEnabled = "EnableMouseWheel",
            IsMovable = "SetMovable", IsResizable = "SetResizable", IsClampedToScreen = "SetClampedToScreen", IsUserPlaced = "SetUserPlaced" }
        if type(w.defaults) == "table" then
            for getter, setter in pairs(DEFAULTS) do
                M[getter] = function(self)
                    if not frameLike(self) then return NO end
                    local s = state(self)
                    if s[getter] ~= nil then return s[getter] end
                    local row = typeRow(w.defaults, self)
                    local v = row and rv(row[getter], 1)
                    if type(v) ~= "boolean" then return NO end
                    return v
                end
                M[setter] = function(self, v)
                    if frameLike(self) then state(self)[getter] = v ~= false and v ~= nil end -- what a setter stored, its getter answers
                    return NO -- and the widget state model keeps it too
                end
            end
        end
        -- Texture:SetAtlas(atlas, useAtlasSize): with useAtlasSize the texture takes the atlas's size (wiki: API Texture_SetAtlas). The atlas info is the
        -- client's own answer (C_Texture.GetAtlasInfo, the recording when it has the atlas). GetAtlas answers the atlas set.
        if next(atlases) then
            local function isTexture(self) return kindOf(self):lower() == "texture" end
            M.SetAtlas = function(self, name, useAtlasSize)
                if not isTexture(self) then return NO end
                state(self).atlas = name
                ctx.paintOver(self)
                if type(name) ~= "string" or name == "" then return end
                local frames = rawget(self, "_frames8")
                if frames and frames.recorded10 then
                    if not useAtlasSize then return end
                    local e = atlas(name)
                    if e and e.width and e.height then self:SetSize(e.width, e.height); return end
                end
                local info = type(rawget(_G, "C_Texture")) == "table" and _G.C_Texture.GetAtlasInfo and _G.C_Texture.GetAtlasInfo(name)
                if useAtlasSize and type(info) == "table" and info.width and info.height then self:SetSize(info.width, info.height) end
            end
            M.GetAtlas = function(self) if not isTexture(self) then return NO end return state(self).atlas end
        end
        -- Security readings: the same on every addon frame (IsForbidden, HasSecretValues ...).
        local sec = type(w.security) == "table" and w.security.addonFrame
        if type(sec) == "table" then
            for _, name in ipairs({ "IsForbidden", "HasSecretValues", "CanBeAccessedInContext", "IsAnchoringRestricted" }) do
                local v = rv(sec[name], 1)
                -- the widget state model wins on a frame the game forbade (AddForbiddenAspects): the reading is the idle addon frame's
                if type(v) == "boolean" then
                    M[name] = function(self)
                        if type(self.GetForbiddenAspects) == "function" and self:GetForbiddenAspects() ~= 0 then return NO end
                        return v
                    end
                end
            end
        end
        -- Texture getters: nil until the button has a texture of that kind (set), or an object where the game makes one at once.
        if type(w.textures) == "table" then
            -- Only supply the initial presence. Setters, atlas changes, named XML parts and
            -- clears share the widget model so a read cannot replace an addon-supplied region.
            for _, part in ipairs({ "Normal", "Highlight", "Pushed", "Disabled", "Checked", "DisabledChecked", "Thumb", "StatusBar" }) do
                local getter = "Get" .. part .. "Texture"
                M[getter] = function(self)
                    local row = typeRow(w.textures, self)
                    local r = row and row[getter]
                    if type(r) ~= "table" or r.missing or r.error or not frameLike(self) then return NO end
                    local stock = ctx.blizzard and ctx.blizzard[self] and (part == "Normal" or part == "Pushed" or part == "Highlight")
                    return ctx.part(self, part, r.isNil == false or stock)
                end
            end
        end
        -- Font string metrics (the sizes and samples the probe measured; any other text and size is scaled from them).
        local fs = w.fontstrings
        if type(fs) == "table" and not fs.missing then
            local LONG = "The quick brown fox jumps over the lazy dog and keeps running"
            local function sizes() local t = {}; for k in pairs(fs) do if tonumber(k) then t[#t + 1] = tonumber(k) end end table.sort(t) return t end
            local function near(size) local best; for _, s in ipairs(sizes()) do if not best or math.abs(s - size) < math.abs(best - size) then best = s end end return best end
            local function num(row, field) return row and type(row[field]) == "table" and rv(row[field], 1) or nil end
            local function measure(self)
                local font, size = self:GetFont()
                size = tonumber(size) or 12
                local base = near(size)
                local row = base and fs[tostring(base)]
                if not row then return nil end
                local k = size / base
                local text = tostring(rawget(self, "text") or "")
                local lineH = (num(row.abcd, "height") or num(row.long, "height") or 0) * k
                local charW = num(row.long, "unbounded") and num(row.long, "unbounded") / #LONG * k or nil
                local sample = text == "" and row.empty or text == "abcd" and row.abcd or text == "abcd\nefgh" and row.twoLines or text == LONG and row.long or nil
                local m = { lines = 1, letters = #text }
                local limit = ctx.width(self) -- the fresh 1 px readback is not a wrapping constraint
                if sample then
                    m.width, m.height, m.unbounded = (num(sample, "width") or 0) * k, (num(sample, "height") or 0) * k, (num(sample, "unbounded") or num(sample, "width") or 0) * k
                    m.lines, m.letters = num(sample, "lines") or 1, num(sample, "letters") or #text
                elseif charW then
                    local width, n = 0, 0
                    local wrap = limit > 0 and state(self).wordWrap ~= false
                    for _, line in ipairs(ctx.visibleLines(text, size)) do
                        local estimate = frizWidth(st, self, font, size, line.text)
                        if estimate then m.inferred = true end
                        local span = (estimate or line.letters * charW) + line.inline
                        n = n + (wrap and math.max(1, math.ceil(span / limit)) or 1)
                        width = math.max(width, span)
                    end
                    m.unbounded, m.width, m.lines, m.height = width, width, math.max(n, 1), math.max(n, 1) * lineH
                else return nil end
                if text == "" then m.lines = 0 end
                -- a width limit: wrapped text takes as many lines as the width needs; unwrapped text is cut (the recorded 60 point row for the long text)
                if limit > 0 and m.unbounded > limit then
                    local wrap = state(self).wordWrap
                    if wrap == nil then wrap = true end
                    if text == LONG and limit == 60 and row[wrap and "width60Wrap" or "width60NoWrap"] then
                        local r = row[wrap and "width60Wrap" or "width60NoWrap"]
                        m.width, m.lines = (num(r, "width") or limit) * k, num(r, "lines") or m.lines
                        m.truncated = num(r, "truncated")
                    elseif wrap then
                        m.lines = math.max(m.lines, math.ceil(m.unbounded / limit)); m.width = math.min(m.unbounded, limit); m.height = m.lines * lineH
                    else
                        m.width, m.truncated = math.min(m.unbounded, limit), true
                    end
                end
                return m
            end
            local function isFontString(self) return kindOf(self):lower() == "fontstring" end
            local function reader(name, field)
                M[name] = function(self)
                    if not isFontString(self) then return NO end
                    local m = measure(self)
                    if m and m.inferred and st.onChosen and field ~= "letters" then st.onChosen("widgetMethods." .. name, "inferred") end
                    if not m or m[field] == nil then return NO end
                    return m[field]
                end
            end
            reader("GetStringWidth", "width"); reader("GetStringHeight", "height"); reader("GetNumLines", "lines")
            -- The game keeps the count of a wrapped text after SetWordWrap(false), at once and 0.1 s later on Forever, 0.1 s later on Era (measured, #1234, #1108).
            -- Not measured (gap W7): when it counts again. Here a new text, font size or width does it.
            local function drawn(self) local _, size = self:GetFont(); return table.concat({ tostring(rawget(self, "text")), tostring(size), tostring(ctx.width(self)) }, "\1") end
            local count = M.GetNumLines
            M.GetNumLines = function(self)
                local kept = isFontString(self) and state(self).keptLines
                if kept and kept.of == drawn(self) then return kept.lines end
                return count(self)
            end
            reader("GetUnboundedStringWidth", "unbounded"); reader("GetNumLetters", "letters")
            M.IsTruncated = function(self)
                if not isFontString(self) then return NO end
                local m = measure(self)
                if not m then return NO end
                if m.inferred and st.onChosen then st.onChosen("widgetMethods.IsTruncated", "inferred") end
                return m.truncated == true
            end
            M.SetWordWrap = function(self, v)
                if not isFontString(self) then return NO end
                local on = v ~= false and v ~= nil
                local keeps = st.level10
                local lines = keeps and not on and state(self).wordWrap ~= false and count(self)
                if on then state(self).keptLines = nil
                elseif type(lines) == "number" and lines > 1 then state(self).keptLines = { lines = lines, of = drawn(self) } end
                state(self).wordWrap = on
            end
            M.CanWordWrap = function(self) if not isFontString(self) then return NO end local v = state(self).wordWrap; if v == nil then return true end return v end
        end
        -- PlayerModel getters keep what SetDisplayInfo, SetModel and ClearModel set.
        local pm = w.playermodel
        if type(pm) == "table" and not pm.missing then
            local function snapshot(self, name)
                local s = state(self).model or "before"
                local snap = pm[s]
                local r = snap and snap[name]
                local v = rv(r, 1)
                if type(v) == "number" and state(self).modelArg ~= nil and (s == "afterDisplayInfo5" or s == "afterModel123") then return state(self).modelArg end
                if type(v) == "table" then return nil end
                return v
            end
            local function isModel(self) return kindOf(self):lower():find("model", 1, true) ~= nil end
            M.GetDisplayInfo = function(self) if not isModel(self) or not pm.before then return NO end return snapshot(self, "displayInfo") end
            M.GetModelFileID = function(self) if not isModel(self) or not pm.before then return NO end return snapshot(self, "fileID") end
            M.GetModelUnitGUID = function(self) if not isModel(self) or not pm.before then return NO end return snapshot(self, "unitGUIDType") end
            M.SetDisplayInfo = function(self, id) if not isModel(self) then return NO end local s = state(self); s.model, s.modelArg = "afterDisplayInfo5", id; return NO end
            M.SetModel = function(self, m)
                if not isModel(self) then return NO end
                local s = state(self)
                s.model, s.modelArg = type(m) == "number" and "afterModel123" or "afterModelPath", type(m) == "number" and m or nil
                return NO -- also update the geometry state without replacing recorded getter answers
            end
            M.ClearModel = function(self) if not isModel(self) then return NO end local s = state(self); s.model, s.modelArg = "afterClear", nil; return NO end
        end
        -- SimpleHTML:GetContentHeight: the recorded heights of 1, 2 and 5 paragraphs, by line.
        local html = w.simplehtml
        if type(html) == "table" and not html.missing then
            M.GetContentHeight = function(self)
                if kindOf(self):lower() ~= "simplehtml" or rawget(self, "text") == nil then return NO end
                local row = html[(tonumber(self:GetWidth()) or 0) > 0 and "fixedWidth" or "noWidth"]
                if type(row) ~= "table" then return NO end
                local _, n = tostring(rawget(self, "text") or ""):gsub("<[pP]>", "")
                local h1, h2, h5 = rv(row["1"], 1), rv(row["2"], 1), rv(row["5"], 1)
                if not (h1 and h2 and h5) then return NO end
                if n <= 0 then return 0 end
                if n == 1 then return h1 end
                if n <= 2 then return h1 + (n - 1) * (h2 - h1) end
                return h2 + (n - 2) * (h5 - h2) / 3
            end
        end
        if next(M) then
            frames.measured9 = M
            frames.memberCache = nil
            frames.memberGen = (frames.memberGen or 0) + 1
            st.measuredFrameMethods = {}
            for name in pairs(M) do st.measuredFrameMethods[#st.measuredFrameMethods + 1] = name end
            table.sort(st.measuredFrameMethods)
        end
    end
    return installed
end
