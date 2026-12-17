local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever anima opens only for its configured interaction and can reopen after close", function()
    W.ok(9, function(ctx)
        local kind = Enum.PlayerInteractionType.AnimaDiversion
        local f, events = CreateFrame("Frame"), {}
        f:RegisterEvent("ANIMA_DIVERSION_OPEN")
        f:RegisterEvent("ANIMA_DIVERSION_CLOSE")
        f:SetScript("OnEvent", function(_, event, ...)
            if event == "ANIMA_DIVERSION_OPEN" then
                local info = ...
                assert(info.title == "Channel" and info.textureKit == "NightFae" and info.mapID == 15)
                info.title = "changed"
            else assert(select("#", ...) == 0) end
            events[#events+1] = event
        end)
        C_AnimaDiversion.OpenAnimaDiversionUI()
        ctx.character({interaction={type=kind, animaFrame={textureKit="NightFae", title="Channel", mapID=15}}})
        assert(#events == 1)
        assert(not pcall(ctx.character, { interaction={type=kind, animaFrame={title="bad"}} }))
        C_CovenantPreview.CloseFromUI()
        C_AnimaDiversion.OpenAnimaDiversionUI()
        C_AnimaDiversion.CloseUI()
        C_AnimaDiversion.CloseUI()
        C_AnimaDiversion.OpenAnimaDiversionUI()
        ctx.character({interaction=false})
        assert(table.concat(events,",") == "ANIMA_DIVERSION_OPEN,ANIMA_DIVERSION_CLOSE,ANIMA_DIVERSION_OPEN,ANIMA_DIVERSION_CLOSE")
    end, W.FOREVER)
end)

test("Forever covenant preview opens from the response catalog and closes once", function()
    W.ok(9, function(ctx)
        local kind = Enum.PlayerInteractionType.CovenantPreview
        local opened, closed = 0, 0
        local f = CreateFrame("Frame")
        f:RegisterEvent("COVENANT_PREVIEW_OPEN")
        f:RegisterEvent("COVENANT_PREVIEW_CLOSE")
        f:SetScript("OnEvent", function(_, event, info)
            if event == "COVENANT_PREVIEW_OPEN" then
                assert(info.covenantName == "Test")
                info.covenantName = "changed"
                opened = opened + 1
            else closed = closed + 1 end
        end)
        ctx.character({traits={covenantPreviews={[7]={covenantName="Test", fromPlayerChoice=true}}},
            interaction={type=kind, playerChoiceResponseID=7}})
        assert(C_CovenantPreview.GetCovenantInfoForPlayerChoiceResponseID(7).covenantName == "Test", "catalog changed")
        assert(opened == 1, "opened " .. opened)
        C_AnimaDiversion.CloseUI()
        C_CovenantSanctumUI.EndInteraction()
        assert(closed == 0)
        C_CovenantPreview.CloseFromUI()
        C_CovenantPreview.CloseFromUI()
        assert(closed == 1 and not C_PlayerInteractionManager.IsInteractingWithNpcOfType(kind))
    end, W.FOREVER)
end)

test("Forever sanctum deposit only records an eligible request and catch-up ignores stale replies", function()
    W.ok(9, function(ctx)
        local kind, api = Enum.PlayerInteractionType.CovenantSanctum, C_CovenantSanctumUI
        local events = W.watch("COVENANT_RENOWN_CATCH_UP_STATE_UPDATE")
        ctx.character({interaction={type=kind}, traits={covenantSanctum={renownCatchUp=true}}})
        api.DepositAnima()
        assert(not ctx.character().interaction.depositRequested)
        api.RequestCatchUpState()
        ctx.character({traits={covenantSanctum={canDepositAnima=true, renownCatchUp=false}}})
        ctx.advance(0)
        assert(#events == 0)
        api.RequestCatchUpState()
        api.DepositAnima()
        assert(ctx.character().interaction.depositRequested and api.CanDepositAnima())
        ctx.advance(0)
        assert(#events == 1 and not api.IsPlayerInRenownCatchUpMode())
        api.EndInteraction()
        assert(not C_PlayerInteractionManager.IsInteractingWithNpcOfType(kind))
        ctx.character({interaction={type=kind, valid=false}})
        api.DepositAnima()
        assert(not ctx.character().interaction.depositRequested)
    end, W.FOREVER)
end)

test("Forever driving permission is independent from flying", function()
    W.ok(9, function(ctx)
        ctx.character({location={drivable=true, flyable=false}})
        assert(IsDrivableArea() and not IsFlyableArea())
        ctx.character({location={flyable=true}})
        assert(not IsDrivableArea() and IsFlyableArea())
    end, W.FOREVER)
end)

W.finish()
