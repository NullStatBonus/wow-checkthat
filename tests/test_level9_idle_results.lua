local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs(W.BOTH) do
    local name, toc = unpack(client)
    test(name .. " absent focus positions and idle Era queries keep empty fields", function()
        W.ok(9, function()
            T.eq(W.J(UnitPosition("focus")), name == "era" and "nil|nil|nil|nil" or "nil|nil|nil|0")
            if name == "era" then
                T.eq(W.J(C_CreatureInfo.GetClassInfo(0)), "nil")
                T.eq(W.J(GetTradeSkillReagentInfo(1, 1)), "nil|nil|nil|nil")
                T.eq(W.J(GetCraftReagentInfo(1, 1)), "nil|nil|nil|nil")
            end
        end, toc)
    end)
    test(name .. " missing items, spells, forms and quest objectives preserve nil fields", function()
        W.ok(9, function()
            T.eq(W.J(C_Item.GetItemNameByID(1)), "nil")
            T.eq(W.J(C_Item.GetItemQualityByID(1)), "nil")
            T.eq(W.J(FindSpellBookSlotBySpellID(133)), "nil")
            T.eq(W.J(GetShapeshiftFormID()), "nil")
            T.eq(W.J(GetQuestLogLeaderBoard(1, 1)), "nil|nil|nil")
            T.eq(W.J(C_Map.GetPlayerMapPosition(1414, 1)), "nil")
            if name == "forever" then T.eq(W.J(C_QuestLog.GetQuestWatchType(1)), "nil") end
        end, toc)
    end)
    test(name .. " absent units, auras and unknown ranges return one nil", function()
        W.ok(9, function(ctx)
            local function absent(api, ...)
                T.eq(select("#", ...), 1, api)
                T.eq((...), nil, api)
            end
            for _, api in ipairs({ "UnitGUID", "UnitSex", "UnitPhaseReason", "UnitGetIncomingHeals",
                    "UnitThreatSituation", "UnitPvpClassification" }) do
                absent(api, _G[api]("focus"))
            end
            absent("lead", UnitThreatPercentageOfLead("focus", "target"))
            absent("token", UnitTokenFromGUID("target"))
            absent("aura name", C_UnitAuras.GetAuraDataBySpellName("player", "1", "HELPFUL"))
            absent("player aura", C_UnitAuras.GetPlayerAuraBySpellID(133))
            absent("unit aura", C_UnitAuras.GetUnitAuraBySpellID("player", 1))
            absent("spell range", C_Spell.IsSpellInRange(133, "target"))
            absent("item range", C_Item.IsItemInRange(6948, "target"))
            ctx.character({ target = { name = "Wolf", guid = "Creature-123", inRange = false } })
            T.eq(UnitGUID("target"), "Creature-123")
            T.eq(UnitTokenFromGUID("Creature-123"), "target")
            T.eq(C_Spell.IsSpellInRange(133, "target"), false)
            T.eq(C_Item.IsItemInRange(6948, "target"), false)
        end, toc)
    end)
    test(name .. " stat and equipment queries preserve trailing results", function()
        W.ok(9, function(ctx)
            local forever = name == "forever"
            T.eq(W.J(GetInventoryItemCooldown("player", 1)), forever and "0|0|0|false" or "0|0|0")
            T.eq(W.J(GetInventoryItemCooldown("target")), forever and "0|0|0|false" or "0|0|0")
            T.eq(W.J(UnitAttackSpeed("target")), forever and "0|nil|nil" or "0|nil")
            ctx.character({ stats = { expertise = 1, offhandExpertise = 2, rangedExpertise = 3,
                attackSpeed = { [1] = 2, [3] = 4 }, attackBothHands = { 1, 2, 3, 4, 5, 6 },
                rangedHasteList = { 3, 5 }, pvpItemLevel = 44 },
                cooldowns = { inventory = { [1] = { start = 2, duration = 8, isOnGCD = true } } } })
            T.eq(W.J(GetInventoryItemCooldown("player", 1)), forever and "2|8|1|true" or "2|8|1")
            T.eq(W.J(UnitAttackSpeed("player")), forever and "2|nil|4" or "2|nil")
            T.eq(W.J(GetExpertisePercent()), "1|2|3")
            T.eq(select(3, GetAverageItemLevel()), 44)
            T.eq(W.J(GetRangedHaste()), forever and "3|5" or "3")
            if not forever then T.eq(W.J(UnitAttackBothHands("player")), "1|2|3|4|5|6") end
        end, toc)
    end)
    test(name .. " player GUID result includes level only on Forever", function()
        W.ok(9, function(ctx)
            ctx.character({ player = { level = 17 } })
            local guid = UnitGUID("player")
            T.eq(select("#", GetPlayerInfoByGUID(guid)), name == "era" and 7 or 8)
            if name == "forever" then T.eq(select(8, GetPlayerInfoByGUID(guid)), 17) end
            T.eq(select("#", GetPlayerInfoByGUID("target")), 0)
        end, toc)
    end)
end

W.both("empty totem slots return seven fields", function()
    T.eq(W.J(GetTotemInfo(1)), "false||0|0|nil|0|0")
end, "returned []")

W.both("no pending ready check has no answer", function()
    T.eq(select("#", GetReadyCheckStatus("player")), 0)
end, "returned []")

W.both("absent keystone and timeline have no results", function()
    T.eq(select("#", C_MythicPlus.GetOwnedKeystoneLevel()), 0)
    T.eq(select("#", C_MythicPlus.GetOwnedKeystoneChallengeMapID()), 0)
    T.eq(select("#", C_EncounterTimeline.GetEventInfo(1)), 0)
end, "returned []")

test("Era missing professions and invalid rune and totem slots have no results", function()
    W.ok(9, function()
        T.eq(select("#", GetProfessions()), 0)
        T.eq(select("#", GetRuneType(0)), 0)
        T.eq(select("#", GetTotemInfo(0)), 0)
    end, W.ERA)
end)

test("Forever invalid hyperlinks have no tooltip data", function()
    W.ok(9, function()
        T.eq(select("#", C_TooltipInfo.GetHyperlink("player")), 0)
    end, W.FOREVER)
end)
W.both("power index one has no secondary display in the default fixture", function()
    T.eq(select("#", UnitPowerType("player")), 5)
    T.eq(select("#", UnitPowerType("player", 0)), 5)
    T.eq(select("#", UnitPowerType("player", 1)), 0)
end, "returned []")

for _, client in ipairs(W.BOTH) do
    test(client[1] .. " incomplete equipment and numeric unit queries keep exact samples", function()
        W.withRealData()
        local build = H.measuredValues(client[1]).GetInventoryItemLink.player.build
        W.final(function(_, st)
            local calls = 0
            st.onMeasured = function(_, match, source)
                T.eq(match, "exact")
                T.eq(source, build)
                calls = calls + 1
            end
            if build ~= st.surface.build then
                T.eq(client[1], "forever")
                T.eq(build, "1.60.1.71427")
                T.eq(st.surface.build, "1.60.1.71619")
                T.eq(W.J(GetInventoryItemLink("player")), "nil")
                T.eq(W.J(GetInventoryItemLink("target")), "nil")
                T.eq(W.J(GetInventoryItemID("target")), "nil")
                T.eq(W.J(GetInventoryItemID("player")), "nil")
                T.eq(UnitIsUnit(1, 2), false)
                T.eq(calls, 0)
                -- Exercise the historical sample gate separately from the active pin.
                H.stub(st.surface, "build", build)
            end
            T.eq(select("#", GetInventoryItemLink("player")), 0)
            T.eq(select("#", GetInventoryItemLink("target")), 0)
            T.eq(select("#", GetInventoryItemID("target")), 0)
            T.eq(select("#", GetInventoryItemID("player", nil)), 1)
            if client[1] == "era" then
                T.eq(select("#", GetInventoryItemID("player")), 0)
                T.eq(UnitIsUnit(1, 2), false)
            else
                T.eq(GetInventoryItemID("player"), 0)
                T.eq(select("#", UnitIsUnit(1, 2)), 0)
            end
            T.eq(UnitIsUnit(1, 1), false)
            T.eq(calls, client[1] == "era" and 4 or 5)
        end, client[2])
    end)
    test(client[1] .. " measured absent atlas overrides only the generic placeholder", function()
        W.withRealData()
        local build = H.measuredValues(client[1])["C_Texture.GetAtlasInfo"].player.build
        W.final(function(ctx, st)
            local calls = 0
            st.onMeasured = function(path, match, source)
                if path == "C_Texture.GetAtlasInfo" then
                    T.eq(source, build)
                    T.eq(match, "exact")
                    calls = calls + 1
                end
            end
            if build ~= st.surface.build then
                T.eq(client[1], "forever")
                T.eq(build, "1.60.1.71427")
                T.eq(st.surface.build, "1.60.1.71619")
                T.eq(C_Texture.GetAtlasInfo("player").width, 16)
                T.eq(C_Texture.GetAtlasInfo("player", 1).width, 16)
                T.eq(calls, 0)
                H.stub(st.surface, "build", build)
            end
            T.eq(select("#", C_Texture.GetAtlasInfo("player")), 0)
            T.eq(select("#", C_Texture.GetAtlasInfo("player", 1)), 0)
            T.eq(C_Texture.GetAtlasInfo("1").width, 16)
            T.eq(calls, 2)
            ctx.state({ textures = { atlases = { player = { width = 24, height = 30 } } } })
            T.eq(C_Texture.GetAtlasInfo("player").width, 24)
            T.eq(calls, 2)
        end, client[2])
    end)
end
W.finish()
