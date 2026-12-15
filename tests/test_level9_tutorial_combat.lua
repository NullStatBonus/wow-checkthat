local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever restricts tutorial aura details to the current synchronous callback", function()
    T.eq(W.final(function(ctx, st)
        local chosen, defaults, calls = 0, 0, {}
        local path = "C_Tutorial.GetCombatEventInfo"
        st.onChosen = function(name) if name == path then chosen = chosen + 1 end end
        st.onDefault = function(name) if name == path then defaults = defaults + 1 end end
        local guid = "Creature-0-1-2-3-504-ABC"
        local function send(effect, spellID)
            ctx.state({tutorialCombat={effect=effect, destGUID=guid, spellID=spellID}})
        end
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("TUTORIAL_COMBAT_EVENT")
        frame:SetScript("OnEvent", function(_, _, ...)
            local data = { C_Tutorial.GetCombatEventInfo() }
            calls[#calls+1] = W.J(select("#",...),data[2],C_CreatureInfo.GetCreatureID(data[8]),data[12])
            if data[2] == "SPELL_AURA_APPLIED" then
                send("SPELL_AURA_REFRESH", 33)
                T.eq(select(12,C_Tutorial.GetCombatEventInfo()),22)
            end
        end)
        send("SPELL_AURA_REMOVED", 11)
        T.eq(#calls,0)
        ctx.character({player={npeRestricted=true}})
        T.eq(select("#",C_Tutorial.GetCombatEventInfo()),0)
        send("SPELL_AURA_APPLIED", 22)
        send("SPELL_AURA_REMOVED", 44)
        T.same(calls, {"0|SPELL_AURA_APPLIED|504|22","0|SPELL_AURA_REFRESH|504|33","0|SPELL_AURA_REMOVED|504|44"})
        T.raises(function() send("SWING_DAMAGE", 1) end,"tutorialCombat")
        T.raises(function() send("SPELL_AURA_APPLIED", 0) end,"tutorialCombat")
        T.eq(select("#",C_Tutorial.GetCombatEventInfo()),0)
        frame:UnregisterAllEvents()
        return W.J(chosen,defaults,#calls)
    end,W.FOREVER),"returned [4|2|3]")
end)

test("Era does not acquire the Forever tutorial API", function()
    T.eq(W.ok(9,function(ctx)
        T.raises(function() ctx.state({tutorialCombat={}}) end,"unknown area")
        return W.J(not C_Tutorial or C_Tutorial.GetCombatEventInfo == nil)
    end,W.ERA),"returned [true]")
end)
W.finish()
