local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

local function seed(ctx)
    ctx.character({ auras = { player = {
        { name = "A", instanceID = 11, points = { 42 } },
        { name = "B", instanceID = 12, harmful = true },
        { name = "C", instanceID = 13 },
        { name = "D", instanceID = 14 },
        { name = "E", instanceID = 15 },
        { name = "F", instanceID = 16, harmful = true },
    } } })
end

for client, toc in pairs({ era = W.ERA, forever = W.FOREVER }) do
    local source = H.uiSourceDir(client)
    test(client .. " aura slots resume filtered pages and stop at the last match", function()
        W.withState(9, function(ctx)
            seed(ctx)
            local slots = C_UnitAuras.GetAuraSlots
            local token, a, c, extra = slots("player", "HELPFUL", 2)
            T.eq(type(token), "number")
            T.eq(extra, nil)
            local last, d, e = slots("player", "HELPFUL", 2, token)
            T.eq(last, nil)
            local function name(slot) return C_UnitAuras.GetAuraDataBySlot("player", slot).name end
            T.eq(name(a) .. name(c) .. name(d) .. name(e), "ACDE")
            T.eq(select("#", slots("player", "HELPFUL", 0)), 1)
            T.eq(select("#", slots("player", "HELPFUL", 2, -1)), 1)
            T.same(C_UnitAuras.GetUnitAuraInstanceIDs("player", "HELPFUL", 2), { 11, 13 })
            T.eq(#C_UnitAuras.GetUnitAuras("player", "HELPFUL", 2), 2)
            T.eq(select("#", slots("player", "HELPFUL", 4)), 5)
            T.eq(select("#", slots("player", "HELPFUL|PLAYER", 2)), 1)
        end, toc, nil, source)
    end)
    test(client .. " AuraUtil walks all pages and stops on a matching aura", function()
        W.withState(9, function(ctx, st)
            seed(ctx)
            if source then T.eq(st.installedFrom["AuraUtil.ForEachAura"], "blizzard-ui") end
            local seen = ""
            AuraUtil.ForEachAura("player", "HELPFUL", 1, function(a)
                seen = seen .. a.name
                return a.name == "D"
            end, true)
            T.eq(seen, "ACD")
            seen = ""
            AuraUtil.ForEachAura("player", "HELPFUL", 3, function(name) seen = seen .. name end)
            T.eq(seen, "ACDE")
        end, toc, nil, source)
    end)
    test(client .. " changing returned points leaves the next aura query intact", function()
        W.withState(9, function(ctx)
            seed(ctx)
            local a = C_UnitAuras.GetAuraDataByIndex("player", 1, "HELPFUL")
            T.eq(a.points[1], 42)
            a.points[1] = 99
            T.eq(C_UnitAuras.GetAuraDataByAuraInstanceID("player", 11).points[1], 42)
        end, toc, nil, source)
    end)
end
W.finish()
