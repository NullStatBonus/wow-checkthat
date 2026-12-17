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
    test(name .. " current CTProbe query field counts without recorded answers", function()
        -- Keep the oracle out of the providers installed inside the test.
        local old = package.loaded["checkthat.measuredValuesFile"]
        W.withMeasured(nil)
        local measurements = H.measuredValues(name)
        W.withMeasured(old)
        T.eq(H.measuredValues(name), nil, "recordings must not supply the answer")
        W.final(function(_, st)
            local total = 0
            local function compare(path)
                local ns, member = path:match("^([^.]+)%.(.+)$")
                local fn = ns and _G[ns][member] or _G[path]
                local checked = 0
                for key, row in pairs(assert(measurements[path], path)) do
                    if row.build == st.surface.build and not key:find("guid:", 1, true) then
                        local args = {}
                        for token in key:gmatch("[^,]+") do args[#args + 1] = tonumber(token) or token end
                        T.eq(select("#", fn(unpack(args))), row.n, path .. "(" .. key .. ")")
                        checked = checked + 1
                    end
                end
                T.ok(checked > 0, path .. " needs current samples")
                total = total + checked
            end
            for _, path in ipairs(queries) do compare(path) end
            for _, path in ipairs(specific[name]) do compare(path) end
            T.ok(total >= (name == "era" and 348 or 328), "current query field samples")
        end, toc)
        local log = os.getenv("CT_CALIBRATION_LOG")
        if log then
            local file = assert(io.open(log, "a"))
            assert(file:write(name, " query-fields\n"))
            assert(file:close())
        end
    end)
end
W.finish()
