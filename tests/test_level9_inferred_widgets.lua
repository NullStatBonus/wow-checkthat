local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({ "era", "forever" }) do
    local toc = client == "era" and W.ERA or W.FOREVER
    test(client .. " preview steps and center invalidation are local to the selected widget", function()
        W.withState(9, function(ctx, st)
            local model = CreateFrame("PlayerModel", "CTPreview", UIParent)
            local other = CreateFrame("Model", "CTOther", UIParent)
            local defaults, choices = {}, {}
            st.onChosen = function(name, kind) choices[name] = kind end
            st.onDefault = function(name) defaults[name] = (defaults[name] or 0) + 1 end
            local input = { stepSeconds = 0.25, centerX = -13, centerY = 8 }
            ctx.state({ widgetEffects = { CTPreview = input } })
            local now = GetTime()
            model:AdvanceTime()
            other:AdvanceTime()
            model:AdvanceTime(5)
            T.eq(select("#", model:AdvanceTime()), 0)
            T.eq(ctx.state().widgetEffects.CTPreview.elapsedSeconds, 0.5)
            T.eq(GetTime(), now)
            T.eq(defaults["widgetMethods.AdvanceTime"], 2)
            T.eq(choices["widgetMethods.AdvanceTime"], "inferred")
            T.eq(input.elapsedSeconds, nil)
            model:UseModelCenterToTransform(true)
            T.eq(select("#", model:ZeroCachedCenterXY()), 0)
            T.eq(ctx.state().widgetEffects.CTPreview.centerX, 0)
            T.eq(ctx.state().widgetEffects.CTPreview.centerY, 0)
            T.eq(choices["widgetMethods.ZeroCachedCenterXY"], "inferred")
            T.eq(model:IsUsingModelCenterToTransform(), true)
            T.eq(input.centerX, -13)
            for _, bad in ipairs({ { stepSeconds = -1 }, { centerY = 4 }, { takeActorIndex = 0 },
                    { resetComposition = 1 }, { stepSeconds = math.huge }, { elapsedSeconds = 1 } }) do
                T.raises(function() ctx.state({ widgetEffects = { CTPreview = bad } }) end, "widgetEffects")
            end
            ctx.state({ widgetEffects = false })
            model:ZeroCachedCenterXY()
            T.eq(defaults["widgetMethods.ZeroCachedCenterXY"], 1)
        end, toc)
    end)

    test(client .. " scene removes only a selected actor once and reset respects edit focus", function()
        W.withState(9, function(ctx, st)
            local scene = CreateFrame("ModelScene", "CTScene", UIParent)
            local a, b, c = scene:CreateActor(), scene:CreateActor(), scene:CreateActor()
            local box = CreateFrame("EditBox", "CTBox", UIParent)
            local other = CreateFrame("EditBox", "CTOtherBox", UIParent)
            local seen = {}
            st.onChosen = function(name, kind) seen[name] = kind end
            ctx.character({ input = { composing = true } })
            ctx.state({ widgetEffects = { CTScene = { takeActorIndex = 2 }, CTBox = { resetComposition = true } } })
            T.eq(select("#", scene:TakeActor()), 0)
            T.eq(seen["widgetMethods.TakeActor"], "inferred")
            scene:TakeActor()
            T.eq(scene:GetNumActors(), 2)
            T.eq(scene:GetActorAtIndex(1), a)
            T.eq(scene:GetActorAtIndex(2), c)
            other:SetFocus()
            box:ResetInputMode()
            T.eq(other:IsInIMECompositionMode(), true)
            box:SetFocus()
            T.eq(box:IsInIMECompositionMode(), true)
            T.eq(select("#", box:ResetInputMode()), 0)
            T.eq(box:IsInIMECompositionMode(), false)
            T.eq(box:HasFocus(), true)
            T.eq(seen["widgetMethods.ResetInputMode"], "inferred")
            box:ClearFocus()
        end, toc)
    end)
end
finish()
