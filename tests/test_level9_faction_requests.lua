local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era records a faction request separately from the supplied result", function()
    T.eq(W.final(function(ctx, st)
        local chosen, missed = 0, 0
        st.onChosen = function(name) if name == "NeutralPlayerSelectFaction" then chosen = chosen + 1 end end
        st.onEmpty = function(name) if name == "NeutralPlayerSelectFaction" then missed = missed + 1 end end
        local events = W.watch("SHOW_FACTION_SELECT_UI", "NEUTRAL_FACTION_SELECT_RESULT")
        local function player(faction, eligible)
            ctx.character({player={guid="Player-1-1",faction=faction,canSelectFaction=eligible}})
        end
        player("Neutral", false)
        NeutralPlayerSelectFaction(1)
        player("Neutral", true)
        NeutralPlayerSelectFaction(3)
        NeutralPlayerSelectFaction(2, nil)
        T.eq(ctx.character().player.factionRequest, nil)
        local n = select("#", NeutralPlayerSelectFaction(1))
        T.eq(ctx.character().player.factionRequest, 1)
        T.eq(st.character.forReload().player.factionRequest, nil)
        NeutralPlayerSelectFaction(2)
        T.eq(ctx.character().player.factionRequest, 2)
        T.eq(IsPlayerNeutral(), true)
        T.same(events, {})
        player("Alliance", false)
        NeutralPlayerSelectFaction(1)
        return W.J(n, chosen, missed, ctx.character().player.factionRequest == nil, table.concat(events, ","))
    end, W.ERA), "returned [0|2|4|true|NEUTRAL_FACTION_SELECT_RESULT|true]")
end)

test("Forever distinguishes a simulated faction change from an unsupported request", function()
    T.eq(W.final(function(ctx, st)
        local chosen, missed = 0, 0
        st.onChosen = function(name) if name == "NeutralPlayerSelectFaction" then chosen = chosen + 1 end end
        st.onEmpty = function(name) if name == "NeutralPlayerSelectFaction" then missed = missed + 1 end end
        ctx.character({player={race="Pandaren", faction="Neutral",canSelectFaction=true}})
        NeutralPlayerSelectFaction(1)
        NeutralPlayerSelectFaction(2)
        return W.J(chosen, missed, ctx.character().player.factionRequest == nil, (UnitFactionGroup("player")))
    end, W.FOREVER), "returned [1|1|true|Horde]")
end)
W.finish()
