local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ W.ERA, W.FOREVER }) do
    test("clearing the battlemaster keeps the catalog and queues " .. client, function()
        W.ok(9, function(ctx)
            ctx.character({ pvp = { battlemasterIndex = 2, battlegrounds = {
                { name = "First" },
                { name = "Second", groupsAllowed = true, instances = { 23 } },
            }, queues = { { status = "queued" } } } })
            assert(CanJoinBattlefieldAsGroup())
            if client == W.ERA then assert(GetBattlefieldInstanceInfo(1) == 23) end
            ClearBattlemaster()
            ClearBattlemaster()
            assert(not CanJoinBattlefieldAsGroup())
            if client == W.ERA then
                assert(GetNumBattlefields() == 0 and GetBattlegroundInfo(2) == "Second")
            else
                assert(C_PvP.GetBattlegroundInfo(2).name == "Second")
            end
            assert(GetBattlefieldStatus(1) == "queued")
        end, client)
    end)
end

test("Forever world Escape can read explicit spectating state", function()
    W.ok(9, function(ctx)
        assert(C_SpectatingUI.IsSpectating() == false)
        ctx.character({ pvp = { spectator = true } })
        assert(C_SpectatingUI.IsSpectating() == true)
        ctx.character({ pvp = false })
        assert(C_SpectatingUI.IsSpectating() == false)
    end, W.FOREVER)
end)

test("Forever PvP lists see new fixture data when notified", function()
    W.ok(9, function(ctx)
        local f = CreateFrame("Frame")
        local changes = {}
        f:RegisterEvent("PVP_BRAWL_INFO_UPDATED")
        f:RegisterEvent("PVPQUEUE_ANYWHERE_UPDATE_AVAILABLE")
        f:SetScript("OnEvent", function(_, event, ...)
            assert(select("#", ...) == 0)
            local row
            if event == "PVP_BRAWL_INFO_UPDATED" then
                row = C_PvP.GetAvailableBrawlInfo()
            else
                row = C_PvP.GetBattlegroundInfo(1)
            end
            changes[#changes + 1] = row and row.name or false
        end)
        local pvp = { battlegrounds = { { name = "Warsong Gulch" } }, brawl = { name = "Gravity Lapse" } }
        ctx.character({ pvp = pvp })
        ctx.character({ pvp = pvp })
        assert(#changes == 2 and changes[1] == "Warsong Gulch" and changes[2] == "Gravity Lapse")
        ctx.character({ pvp = false })
        assert(#changes == 4 and changes[3] == false and changes[4] == false)
    end, W.FOREVER)
end)

test("Forever spectator requests leave responses to the next snapshot", function()
    W.withState(9, function(ctx, st)
        local api = C_SpectatingUI
        local mode = C_GameRules.IsPlunderstorm()
        ctx.character({ pvp = { spectator = false } })
        T.eq(select("#", api.StartSpectating()), 0)
        T.eq(ctx.character().pvp.spectateRequest, "start")
        T.eq(api.IsSpectating(), false)
        local target = { targetName = "Scout", qualityBySlot = { [0] = 0, [16] = 3 } }
        ctx.character({ pvp = { spectator = true, spectateTarget = target } })
        T.eq(ctx.character().pvp.spectateRequest, nil)
        target.targetName = "Changed"
        local info = api.GetSpectateTargetInfo()
        T.same(info, { targetName = "Scout" })
        info.targetName = "Changed"
        T.eq(api.GetSpectatingPlayerSpellItemQuality(0), 0)
        T.eq(api.GetSpectatingPlayerSpellItemQuality(16), 3)
        api.SpectateChange(true)
        T.eq(ctx.character().pvp.spectateRequest, "next")
        api.SpectateChange(false)
        T.eq(ctx.character().pvp.spectateRequest, "previous")
        api.SpectateChange(1)
        T.eq(ctx.character().pvp.spectateRequest, "previous")
        T.eq(api.GetSpectateTargetInfo().targetName, "Scout")
        api.LeaveSpectateMode()
        T.eq(ctx.character().pvp.spectateRequest, "leave")
        T.eq(st.character.forReload().pvp.spectateRequest, nil)
        T.eq(api.IsSpectating(), true)
        ctx.character({ pvp = { spectator = false } })
        T.eq(api.IsSpectating(), false)
        T.eq(select("#", api.GetSpectateTargetInfo()), 0)
        T.eq(C_GameRules.IsPlunderstorm(), mode)
    end, W.FOREVER)
end)

test("Forever spectate target validation preserves the prior response", function()
    W.withState(9, function(ctx, st)
        local function set(target) ctx.character({ pvp = { spectator = true, spectateTarget = target } }) end
        set({ targetName = "First" })
        for _, value in ipairs({ false, {}, { targetName = 1 }, { targetName = "Bad", qualityBySlot = { [1] = 99 } },
            { targetName = "Bad", qualityBySlot = { [-1] = 1 } } }) do
            T.raises(function() set(value) end, "spectateTarget")
        end
        T.eq(C_SpectatingUI.GetSpectateTargetInfo().targetName, "First")
        local seen, original = {}, st.onDefault
        st.onDefault = function(path) seen[#seen + 1] = path end
        C_SpectatingUI.GetSpectatingPlayerSpellItemQuality(16)
        ctx.character({ pvp = false })
        C_SpectatingUI.StartSpectating()
        st.onDefault = original
        T.same(seen, { "C_SpectatingUI.GetSpectatingPlayerSpellItemQuality", "C_SpectatingUI.StartSpectating" })
    end, W.FOREVER)
end)

W.finish()
