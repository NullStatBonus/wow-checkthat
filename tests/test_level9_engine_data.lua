-- Offline level 9 engine queries backed by explicit client fixtures.
local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, watch, J = W.ok, W.watch, W.J

for _, client in ipairs({W.ERA, W.FOREVER}) do
    test("system visibility reports only changes", function()
        T.eq(ok(9, function(ctx)
            local system = Enum.UISystemType.InGameNavigation
            local visible = C_SystemVisibilityManager.IsSystemVisible
            local events = watch("SYSTEM_VISIBILITY_CHANGED")
            ctx.state({systemVisibility = {[system] = true}})
            local shown = visible(system)
            ctx.state({systemVisibility = {[system] = true}})
            ctx.state({systemVisibility = {[system] = false}})
            local hidden = visible(system)
            ctx.state({systemVisibility = false})
            return J(shown, hidden, visible(system), table.concat(events, ","))
        end, client), "returned [true|false|false|SYSTEM_VISIBILITY_CHANGED,SYSTEM_VISIBILITY_CHANGED]")
    end)

    test("limited input fixture returns the configured decision by input type", function()
        T.eq(ok(9, function(ctx)
            local kind = Enum.LimitedInputType
            local allowed = C_LimitedInput.LimitedInputAllowed
            ctx.state({limitedInput = {[kind.MouseMove] = true, [kind.MouseDown] = false, [kind.MouseWheel] = true}})
            local selected = J(allowed(kind.MouseMove), allowed(kind.MouseDown), allowed(kind.MouseUp), allowed(kind.MouseWheel))
            ctx.state({limitedInput = false})
            return J(selected, allowed(kind.MouseMove))
        end, client), "returned [true|false|false|true|false]")
    end)

    test("interface art calls return detached ordered manifest lists", function()
        T.eq(ok(9, function(ctx)
            local paths = {"Interface/Icons/A", "Interface/Icons/B"}
            ctx.state({interfaceArtFiles = paths})
            paths[1] = "changed input"
            C_InterfaceFileManifest.GetInterfaceArtFiles()[2] = "changed output"
            local manifest = table.concat(C_InterfaceFileManifest.GetInterfaceArtFiles(), ",")
            ctx.state({interfaceArtFiles = false})
            return J(manifest, #C_InterfaceFileManifest.GetInterfaceArtFiles())
        end, client), "returned [Interface/Icons/A,Interface/Icons/B|0]")
    end)

    test("game curve evaluation returns exact fixture samples", function()
        T.eq(ok(9, function(ctx)
            local samples = {[12] = {[0.5] = 12.5, [1] = -8}, [13] = {[0.5] = 18}}
            ctx.state({gameCurves = samples})
            samples[12][0.5] = 99
            local evaluate = C_CurveUtil.EvaluateGameCurve
            local evaluated = J(evaluate(12, 0.5), evaluate(12, 1), evaluate(13, 0.5), evaluate(12, 0.75))
            ctx.state({gameCurves = false})
            return J(evaluated, evaluate(12, 0.5))
        end, client), "returned [12.5|-8|18|0|0]")
    end)

    test("invalid engine fixtures preserve the last valid values", function()
        T.eq(ok(9, function(ctx)
            ctx.state({systemVisibility = {[0] = true}, limitedInput = {[1] = true},
                interfaceArtFiles = {"Interface/Icons/A"}, gameCurves = {[12] = {[1] = 42}}})
            local visibility = pcall(ctx.state, {systemVisibility = {[0] = "yes"}})
            local input = pcall(ctx.state, {limitedInput = {[4] = true}})
            local manifest = pcall(ctx.state, {interfaceArtFiles = {[2] = "Interface/Icons/B"}})
            local curve = pcall(ctx.state, {gameCurves = {[12] = {[1] = "invalid"}}})
            return J(visibility, input, manifest, curve, C_SystemVisibilityManager.IsSystemVisible(0),
                C_LimitedInput.LimitedInputAllowed(1), C_InterfaceFileManifest.GetInterfaceArtFiles()[1],
                C_CurveUtil.EvaluateGameCurve(12, 1))
        end, client), "returned [false|false|false|false|true|true|Interface/Icons/A|42]")
    end)
end

W.finish()
