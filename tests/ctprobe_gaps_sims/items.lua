-- Sims of the item scenes of tools/ctprobe/CTProbe/GapsItems.lua for tests/test_ctprobe_gaps.lua: each fires what the player causes.
local function with(globals, fn)
    local old = {}
    for k, v in pairs(globals) do old[k] = rawget(_G, k); rawset(_G, k, v) end
    local ok, err = pcall(fn)
    for k in pairs(globals) do rawset(_G, k, old[k]) end
    if not ok then error(err, 0) end
end
return {
    I3 = function(st, fire)
        fire("MERCHANT_SHOW")
        with({ CanMerchantRepair = function() return true end, GetRepairAllCost = function() return 120, true end,
            GetInventoryItemDurability = function(slot) if slot == 1 then return 20, 40 end end }, function() fire("MERCHANT_SHOW") end)
    end,
    I6 = function(st, fire, G)
        CTProbeDB.harvest = CTProbeDB.harvest or {}
        CTProbeDB.harvest.items = CTProbeDB.harvest.items or {}
        CTProbeDB.harvest.items[6948] = "{}"
        CTProbeDB.harvest.items[25] = "{}"
        local ended, parts = false, 0
        local cstate = {}
        G.itemFieldsStage[2](cstate, function() ended = true end, function() parts = parts + 1 end)
        for _ = 1, 32 * 4 do if ended then break end st.advance(1 / 32) end
        assert(ended, "the item fields stage ends")
    end,
    I7 = function(st, fire)
        fire("BANKFRAME_OPENED")
        fire("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", 8)
    end,
    I9 = function(st, fire)
        fire("LOOT_READY", false)
        fire("LOOT_OPENED", false, false)
        fire("LOOT_SLOT_CLEARED", 1)
        fire("LOOT_CLOSED")
    end,
    I10 = function(st, fire)
        fire("ITEM_LOCK_CHANGED", 0, 1)
        st.advance(0.1)
        fire("CURSOR_CHANGED", false, 1, 0)
        st.advance(0.1)
        fire("CURSOR_UPDATE")
        fire("ITEM_LOCK_CHANGED", 0, 1)
    end,
    I13 = function(st, fire) fire("GOSSIP_SHOW") end,
    I18 = function(st, fire) fire("MIRROR_TIMER_START", "BREATH", 180000, 180000, -1, 0, "Breath") end,
}
