-- Sims for the unit scene readers (U6, U8, U10): set the fake state, fire the events the player causes, restore the globals.
local function with(stubs, fn)
    local old = {}
    for k, v in pairs(stubs) do old[k] = _G[k]; _G[k] = v end
    local ok, err = pcall(fn)
    for k in pairs(stubs) do _G[k] = old[k] end
    if not ok then error(err, 0) end
end

local function target(kind)
    local s = { UnitExists = function() return true end, UnitIsUnit = function() return kind == "player" end,
        UnitIsPlayer = function() return kind == "player" or kind == "party" end,
        UnitInParty = function() return kind == "party" end, UnitInRaid = function() return false end,
        UnitIsDead = function() return kind == "dead" end, UnitIsTapDenied = function() return kind == "tapped" end,
        UnitCanAttack = function() return kind == "hostile" or kind == "dead" or kind == "tapped" end,
        UnitIsFriend = function() return kind == "friendly" or kind == "party" end,
        UnitSelectionColor = function() return 1, 0, 0, 1 end, UnitSelectionType = function() return 0 end,
        UnitReaction = function() return 2 end }
    return s
end

return {
    U6 = function(st, fire, G)
        for _, kind in ipairs({ "friendly", "hostile", "dead", "tapped", "player", "party" }) do
            with(target(kind), function() fire("PLAYER_TARGET_CHANGED"); st.advance(0.1) end)
            assert(G.has("U6", kind), "U6 reads the " .. kind .. " target")
        end
    end,
    U8 = function(st, fire, G)
        with({ UnitCastingInfo = function() return "Foo Bolt", "Foo Bolt", 135807, 1000, 3000, false, "Cast-3-1234-5678-9012-133-0000ABCDEF", false, 133 end,
            UnitChannelInfo = function() return "Foo Beam", "Foo Beam", 135807, 1000, 3000, false, false, 5143 end }, function()
            fire("UNIT_SPELLCAST_START", "player", "Cast-3-1234-5678-9012-133-0000ABCDEF", 133); st.advance(0.1)
            fire("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-3-1234-5678-9012-5143-0000ABCDEF", 5143); st.advance(0.1)
            fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3-1234-5678-9012-133-0000ABCDEF", 133); st.advance(0.1)
            for _, v in ipairs({ "start", "channel", "succeeded" }) do assert(G.has("U8", v), "U8 reads " .. v) end
        end)
    end,
    U10 = function(st, fire, G)
        local aura = { name = "Foo Buff", icon = 135932, applications = 0, duration = 600, expirationTime = 1000, sourceUnit = "player", spellId = 21562, auraInstanceID = 7 }
        with({ C_UnitAuras = { GetAuraDataByIndex = function(_, i) if i == 1 then return aura end end },
            UnitAura = function(_, i) if i == 1 then return "Foo Buff", 135932, 0, nil, 600, 1000, "player", false, false, 21562 end end }, function()
            fire("UNIT_AURA", "player", { addedAuras = { aura }, isFullUpdate = false }); st.advance(0.1)
            assert(G.has("U10", "buff"), "U10 reads the buff")
        end)
    end,
    -- U9 on Era: the fake Era client at level 9 has no ItemLocation table (the real one has it, Blizzard_ObjectAPI/Classic/ItemLocation.lua),
    -- so the idle read wrote {missing = true}; this gives it the plain bag location the fake's C_Item.GetItemGUID reads and reads again.
    U9 = function(st, fire, G)
        if rawget(_G, "ItemLocation") then return end
        with({ ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) return { bagID = bag, slotIndex = slot } end } }, function()
            G.put("U9", G.readers.U9.fn())
        end)
    end,
}
