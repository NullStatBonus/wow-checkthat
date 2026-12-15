local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("resetting test CVars restores only marked existing values on both clients", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            local api = C_CVar
            api.RegisterCVar("CTSampleFlag", "0")
            api.RegisterCVar("CTNormalPreference", "1")
            api.SetCVar("CTSampleFlag", "1")
            api.SetCVar("CTNormalPreference", "2")
            ctx.state({ testCVars = { "CTSampleFlag", "CTMissingFlag", "ctsampleflag" } })
            local events = W.watch("CVAR_UPDATE")
            api.ResetTestCVars()
            api.ResetTestCVars()
            return W.J(api.GetCVar("CTSampleFlag"), api.GetCVar("CTNormalPreference"),
                api.GetCVar("CTMissingFlag") == nil, table.concat(events, ","))
        end, toc), "returned [0|2|true|CVAR_UPDATE|CTSampleFlag|0]")
    end
end)

test("Forever resetting a saved test CVar keeps its temporary override", function()
    T.eq(W.ok(9, function(ctx)
        local api = C_CVar
        api.RegisterCVar("CTSampleFlag", "0")
        api.SetCVar("CTSampleFlag", "1")
        api.SetTempCVar("CTSampleFlag", "2")
        ctx.state({ testCVars = { "CTSampleFlag" } })
        api.ResetTestCVars()
        local temporary = api.GetCVar("CTSampleFlag")
        api.RemoveTempCVar("CTSampleFlag")
        return W.J(temporary, api.GetCVar("CTSampleFlag"))
    end, W.FOREVER), "returned [2|0]")
end)

W.finish()
