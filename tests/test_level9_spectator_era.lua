local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era spectator read follows only the supplied PvP snapshot", function()
    W.ok(9, function(ctx)
        T.eq(C_SpectatingUI.IsSpectating(), nil)
        ctx.character({ pvp = { spectator = true } })
        T.eq(C_SpectatingUI.IsSpectating(), true)
        ctx.character({ pvp = { spectator = false } })
        T.eq(C_SpectatingUI.IsSpectating(), false)
        ctx.character({ pvp = {} })
        T.eq(C_SpectatingUI.IsSpectating(), nil)
    end, W.ERA)
end)

test("Era spectator target and requests remain explicit chosen observations", function()
    W.withState(9, function(ctx, st)
        local a, chosen, missed = C_SpectatingUI, {}, {}
        st.onChosen = function(path) chosen[path] = true end
        st.onEmpty = function(path) missed[#missed+1] = path end
        a.StartSpectating()
        ctx.character({pvp={spectator=false}})
        a.StartSpectating(nil)
        T.eq(ctx.character().pvp.spectateRequest, nil)
        T.eq(select("#", a.StartSpectating()), 0)
        T.eq(ctx.character().pvp.spectateRequest, "start")
        T.eq(a.IsSpectating(), false)
        local target = {targetName="Scout",qualityBySlot={[0]=0,[16]=3}}
        ctx.character({pvp={spectator=true,spectateTarget=target}})
        T.eq(ctx.character().pvp.spectateRequest, nil)
        target.targetName = "Changed"
        local info = a.GetSpectateTargetInfo()
        T.same(info, {targetName="Scout"})
        info.targetName = "Changed"
        T.eq(a.GetSpectatingPlayerSpellItemQuality(0), 0)
        T.eq(a.GetSpectatingPlayerSpellItemQuality(16), 3)
        T.eq(select("#", a.GetSpectatingPlayerSpellItemQuality(17)), 0)
        a.SpectateChange(true)
        T.eq(ctx.character().pvp.spectateRequest, "next")
        a.SpectateChange(false)
        a.SpectateChange(1)
        T.eq(ctx.character().pvp.spectateRequest, "previous")
        a.LeaveSpectateMode()
        T.eq(ctx.character().pvp.spectateRequest, "leave")
        T.eq(st.character.forReload().pvp.spectateRequest, nil)
        T.eq(a.IsSpectating(), true)
        T.raises(function()
            ctx.character({pvp={spectator=true,spectateTarget={targetName="Bad",qualityBySlot={[0]=99}}}})
        end, "spectateTarget")
        T.eq(a.GetSpectateTargetInfo().targetName, "Scout")
        ctx.character({pvp=false})
        T.eq(select("#", a.GetSpectateTargetInfo()), 0)
        T.same(missed, {"C_SpectatingUI.StartSpectating","C_SpectatingUI.StartSpectating",
            "C_SpectatingUI.GetSpectatingPlayerSpellItemQuality","C_SpectatingUI.SpectateChange",
            "C_SpectatingUI.GetSpectateTargetInfo"})
        T.same(chosen, {["C_SpectatingUI.StartSpectating"]=true, ["C_SpectatingUI.LeaveSpectateMode"]=true,
            ["C_SpectatingUI.SpectateChange"]=true, ["C_SpectatingUI.GetSpectateTargetInfo"]=true,
            ["C_SpectatingUI.GetSpectatingPlayerSpellItemQuality"]=true})
    end, W.ERA)
end)

finish()
