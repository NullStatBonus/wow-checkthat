-- Plays the whole CTProbeSession in the fake client: tests, a fight, /reload and logout. Run by tests/test_ctprobe_session.lua.
local ct = ...
local function names(load) local o = {}; for _, row in ipairs(load.log) do o[#o + 1] = row[1] end; return table.concat(o, ",") end
ct.test("the session runs by itself and records each part", function(ctx)
    ctx.advance(60)
    local version, number = GetBuildInfo()
    local build = version .. "." .. number
    local state, first = CTProbeSessionDB.state[build], CTProbeSessionDB.loads[build][1]
    ctx.eq(state.tests, true); ctx.eq(state.combat, nil)
    ctx.eq(#first.editBoxes.sizeFirst, 13); ctx.eq(#first.sounds, 10)
    ctx.eq(first.problems, nil); ctx.eq(first.editBoxes.afterSetSize.box, "A")
    ctx.eq(first.sounds[1].first.first, true)
    ctx.ok(first.fonts.GameFontNormal, "font shadows"); ctx.ok(first.texts, "anchored texts")
    ctx.ok(names(first):find("lod:before,lod:file,.*lod:after"), names(first))
    ctx.combat(true); ctx.advance(40); ctx.combat(false); ctx.advance(2)
    ctx.eq(state.combat, true); ctx.eq(state.reload, nil)
    ctx.ok(names(first):find("PLAYER_REGEN_DISABLED,.*ticker in combat,.*PLAYER_REGEN_ENABLED,.*ticker after lockdown"), names(first))
    ctx.ok(names(first):find("PLAYER_REGEN_DISABLED,PLAYER_IN_COMBAT_CHANGED,.*PLAYER_IN_COMBAT_CHANGED,PLAYER_REGEN_ENABLED"), names(first))
    ctx.reload(); ctx.advance(5)
    ctx.eq(CTProbeSessionDB.state[build].reload, true)
    ctx.eq(CTProbeSessionDB.status.reload, true, "the plan reads this")
    ctx.quit(); ctx.advance(5)
    local loads = CTProbeSessionDB.loads[build]
    ctx.eq(#loads, 3)
    ctx.ok(names(loads[2]):find("PLAYER_LEAVING_WORLD,ADDONS_UNLOADING,PLAYER_LOGOUT"), names(loads[2]))
    ctx.eq(loads[2].editBoxes, nil, "the tests run once")
    ctx.eq(CTProbeSessionDB.status.combat, nil, "a login after a complete session starts a new one")
    for _, load in ipairs(loads) do for _, row in ipairs(load.log) do ctx.ok(#row >= 6, "every row has a time and a frame") end end
end)
ct.test("a part that fails does not stop the session, and private text is not saved", {mocks = {PlaySound = {returns = {false}}}}, function(ctx)
    local real = CreateColor
    CreateColor = function() error("no colors") end
    for _ = 1, 100 do ctx.fire("SPELLS_CHANGED") end
    ctx.fire("LUA_WARNING", "Interface/AddOns/CheckThat/Model/Errors.lua:12: secret of Someone")
    ctx.advance(60)
    CreateColor = real
    local version, number = GetBuildInfo()
    local load = CTProbeSessionDB.loads[version .. "." .. number][1]
    ctx.eq(CTProbeSessionDB.state[version .. "." .. number].tests, true)
    ctx.ok(load.problems.picture:find("no colors", 1, true), "the problem is recorded")
    ctx.eq(load.sounds[1].first.first, false)
    ctx.ok(load.counts.SPELLS_CHANGED >= 100, "all are counted")
    local warning
    for _, row in ipairs(load.log) do if row[1] == "LUA_WARNING" then warning = row[7] end end
    ctx.eq(warning, "CheckThat/Model/Errors.lua:12")
end)
