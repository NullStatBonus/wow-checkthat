local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

-- Read-only queries with fixed result counts, including their empty responses.
-- The character can differ from the recording. Only compare the number of fields.
local queries = {
    "UnitGUID", "UnitSex", "UnitPhaseReason", "UnitGetIncomingHeals", "UnitPvpClassification",
    "UnitThreatSituation", "UnitThreatPercentageOfLead", "UnitTokenFromGUID", "UnitPosition",
    "C_UnitAuras.GetAuraDataBySpellName", "C_UnitAuras.GetPlayerAuraBySpellID", "C_UnitAuras.GetUnitAuraBySpellID",
    "C_Spell.IsSpellInRange", "C_Item.IsItemInRange", "C_Item.GetItemNameByID", "C_Item.GetItemQualityByID",
    "FindSpellBookSlotBySpellID", "GetShapeshiftFormID", "GetQuestLogLeaderBoard", "C_Map.GetPlayerMapPosition",
    "C_CreatureInfo.GetClassInfo",
}
local specific = { era = { "GetTradeSkillReagentInfo", "GetCraftReagentInfo" }, forever = { "C_QuestLog.GetQuestWatchType" } }

for _, client in ipairs(W.BOTH) do
    local name, toc = unpack(client)
    test(name .. " recorded CTProbe query field counts without recorded answers", function()
        -- Keep the oracle out of the providers installed inside the test.
        local old = package.loaded["checkthat.measuredValuesFile"]
        W.withMeasured(nil)
        local measurements = H.measuredValues(name)
        W.withMeasured(old)
        T.eq(H.measuredValues(name), nil, "recordings must not supply the answer")
        local current
        W.final(function(ctx, st)
            local build = measurements.GetCVarBool.player.build
            current = build == st.surface.build
            T.ok(current or name == "forever" and build == "1.60.1.71427" and st.surface.build == "1.60.1.71619")
            local total = 0
            local function compare(path, values)
                local ns, member = path:match("^([^.]+)%.(.+)$")
                local fn = ns and _G[ns][member] or _G[path]
                local checked = 0
                for key, row in pairs(assert(measurements[path], path)) do
                    if row.build == build and not key:find("guid:", 1, true) then
                        local args = {}
                        for token in key:gmatch("[^,]+") do args[#args + 1] = tonumber(token) or token end
                        local function check(...)
                            local label = path .. "(" .. key .. ")"
                            T.eq(select("#", ...), row.n, label)
                            if values then
                                for i = 1, row.n do
                                    T.eq(select(i, ...), row.v[tostring(i)], label .. " field " .. i)
                                end
                            end
                        end
                        check(fn(unpack(args)))
                        checked = checked + 1
                    end
                end
                T.ok(checked > 0, path .. " needs samples from the reference build")
                total = total + checked
            end
            for _, path in ipairs(queries) do compare(path) end
            for _, path in ipairs(specific[name]) do compare(path) end
            T.ok(total >= (name == "era" and 348 or 328), "recorded query field samples")

            -- Era recorded a pet. Forever recorded no pet.
            if name == "era" then ctx.character({ pet = { name = "Wolf" } }) end
            total = 0
            for _, path in ipairs({ "GetWeaponEnchantInfo", "IsActiveBattlefieldArena", "UnitIsSameServer",
                    "UnitBattlePetLevel", "C_UIFileAsset.IsKnownFile", "C_Item.IsEquippableItem" }) do
                compare(path, true)
            end
            T.ok(total >= (name == "era" and 80 or 74), "current idle answer samples")
            for _, id in ipairs({ 25, 2589, 6948 }) do
                T.eq(C_Item.IsEquippableItem("item:" .. id), id == 25)
            end
            total = 0
            ctx.character({ spellbook = { tabs = { { spells = { 6603 } } } } })
            for _, path in ipairs({ "C_Secrets.GetSpellAuraSecrecy", "IsPlayerSpell", "IsSpellKnown",
                    "IsSpellKnownOrOverridesKnown", "C_SpellBook.IsSpellKnown", "C_SpellBook.IsSpellInSpellBook",
                    "C_SpellBook.IsSpellKnownOrInSpellBook" }) do
                compare(path, true)
            end
            T.ok(total >= (name == "era" and 92 or 103), "current spell answer samples")
            -- Match the inventory, pet commands and stance independently of the timer samples.
            local slots = { 6948 }
            if name == "era" then
                slots[2] = { id = 2589, count = 12 }
                ctx.character({ pet = { name = "Wolf", actions = {
                    { name = "PET_ACTION_ATTACK", texture = "PET_ATTACK_TEXTURE", isToken = true },
                    { name = "PET_ACTION_FOLLOW", texture = "PET_FOLLOW_TEXTURE", isToken = true, active = true },
                } } })
            else
                ctx.character({ player = { forms = { { name = "Stealth", icon = 132320, spellID = 1784 } } } })
            end
            ctx.character({ bags = { [0] = { size = 2, slots = slots } } })
            compare("GetShapeshiftFormInfo", true)
            compare("GetPetActionInfo", true)
            compare("GetPetActionCooldown", true)
            compare("GetShapeshiftFormCooldown", true)
            compare("C_Container.GetItemCooldown", true)
            if name == "forever" then compare("C_Item.GetItemCooldown", true) end
            ctx.character({ bags = { [0] = { size = 2, slots = {} } } })
            T.eq(W.J(C_Container.GetItemCooldown(6948)), "0|0|0")
            ctx.character({ cooldowns = { items = { [6948] = { start = 4, duration = 60 } },
                petactions = { [3] = { start = 5, duration = 6 } } } })
            T.eq(W.J(C_Container.GetItemCooldown(6948)), "4|60|1")
            T.eq(W.J(GetPetActionCooldown(3)), "5|6|1")
            if name == "forever" then
                T.eq(W.J(C_Item.GetItemCooldown("item:6948")), "4|60|true")
                ctx.character({ bags = { [0] = { size = 1, slots = { { id = 6948, name = "Stone" } } } } })
                T.eq(W.J(C_Item.GetItemCooldown("Stone")), "4|60|true")
            end
            ctx.character({ pet = { name = "Wolf", actions = {
                { name = "Bite", spellID = 17253, inRange = false },
                { name = "Claw", spellID = 16827, inRange = true },
            } } })
            T.eq(W.J(select(8, GetPetActionInfo(1))), "true|false")
            T.eq(W.J(select(8, GetPetActionInfo(2))), "true|true")
            T.eq(W.J(GetPetActionCooldown(1)), "0|0|1")
            T.raises(function()
                ctx.character({ pet = { name = "Wolf", actions = { { name = "Bite", inRange = "no" } } } })
            end, "inRange")
            compare("GetMaxLevelForExpansionLevel", true)
            for _, path in ipairs({ "GetCVarBool", "C_CVar.GetCVarBool" }) do
                local row = measurements[path].player
                local read = path == "GetCVarBool" and GetCVarBool or C_CVar.GetCVarBool
                T.eq(row.build, build)
                T.eq(select("#", read("player")), row.n)
                T.eq(read("player"), row.v["1"], path)
                SetCVar("autoLootDefault", "0")
                T.eq(read("autoLootDefault"), false)
                SetCVar("autoLootDefault", "1")
                T.eq(read("autoLootDefault"), true)
            end
            ctx.character({ player = { weaponEnchants = { off = { id = 7, charges = 3, expires = 800 } } },
                target = { name = "Scout", otherRealm = true }, pvp = { match = { kind = "arena", state = 2, rated = true } } })
            T.eq(W.J(GetWeaponEnchantInfo()), "false|nil|nil|nil|true|800|3|7|false|nil|nil|nil")
            T.eq(W.J(IsActiveBattlefieldArena()), "true|true")
            T.eq(UnitIsSameServer("target"), false)
            T.eq(C_UIFileAsset.IsKnownFile(134400), true)
        end, toc)
        local log = os.getenv("CT_CALIBRATION_LOG")
        if log and current then
            local file = assert(io.open(log, "a"))
            assert(file:write(name, " query-fields\n"))
            assert(file:close())
        end
    end)
end
W.finish()
