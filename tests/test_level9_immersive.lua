local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J = W.ok, W.J

test("immersive interaction events expose the new state on both tracks", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(ok(9, function(ctx)
            local active = C_ImmersiveInteraction.HasImmersiveInteraction
            local initial = active()
            local seen = {}
            local listener = CreateFrame("Frame")
            listener:RegisterEvent("IMMERSIVE_INTERACTION_BEGIN")
            listener:RegisterEvent("IMMERSIVE_INTERACTION_END")
            listener:SetScript("OnEvent", function(_, name, ...)
                seen[#seen + 1] = J(name, select("#", ...), active())
            end)
            ctx.state({ immersiveInteraction = false })
            ctx.state({ immersiveInteraction = true })
            ctx.state({ immersiveInteraction = true })
            local accepted = pcall(ctx.state, { immersiveInteraction = "false" })
            local afterInvalid = active()
            ctx.state({ immersiveInteraction = false })
            ctx.state({ immersiveInteraction = false })
            return J(initial, accepted, afterInvalid, active(), table.concat(seen, ","))
        end, client), "returned [false|false|true|false|IMMERSIVE_INTERACTION_BEGIN|0|true,IMMERSIVE_INTERACTION_END|0|false]")
    end
end)

finish()
