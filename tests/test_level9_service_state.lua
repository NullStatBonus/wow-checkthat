local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("account save flags follow copied account state on both clients", function()
    for _, toc in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(W.ok(9, function(ctx)
            local api = C_AccountServices
            local enabled, locked, inProgress = api.IsAccountSaveEnabled, api.IsAccountLockedPostSave, api.IsAccountSaveInProgress
            local idle = W.J(enabled(), locked(), inProgress())
            local events = W.watch("ACCOUNT_SAVE_ENABLED_UPDATE", "ACCOUNT_LOCKED_POST_SAVE_UPDATE")
            local spec = { save = { enabled = true, locked = true, inProgress = true } }
            ctx.state({ account = spec })
            ctx.state({ account = spec })
            spec.save.enabled = false
            local active = W.J(enabled(), locked(), inProgress(), #events)
            ctx.state({ account = false })
            return W.J(idle, active, enabled(), locked(), inProgress(), table.concat(events, ","))
        end, toc), "returned [false|false|false|true|true|true|2|false|false|false|"
            .. "ACCOUNT_SAVE_ENABLED_UPDATE,ACCOUNT_LOCKED_POST_SAVE_UPDATE,ACCOUNT_SAVE_ENABLED_UPDATE,ACCOUNT_LOCKED_POST_SAVE_UPDATE]")
    end
end)

test("Forever tutorial leave prompt records return or abandon once", function()
    T.eq(W.ok(9, function(ctx)
        local events = W.watch("LEAVING_TUTORIAL_AREA")
        ctx.state({ tutorialArea = "leaving" })
        ctx.state({ tutorialArea = "leaving" })
        C_Tutorial.ReturnToTutorialArea()
        C_Tutorial.AbandonTutorialArea()
        local returned = ctx.state().tutorialArea
        ctx.state({ tutorialArea = "leaving" })
        C_Tutorial.AbandonTutorialArea()
        return W.J(returned, ctx.state().tutorialArea, table.concat(events, ","))
    end, W.FOREVER), "returned [returned|abandoned|LEAVING_TUTORIAL_AREA,LEAVING_TUTORIAL_AREA]")
end)

W.finish()
