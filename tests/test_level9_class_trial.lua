local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J = W.ok, W.J

test("class trial logout reads a fixed timestamp on the GetTime clock", function()
    for _, client in ipairs({ W.ERA, W.FOREVER }) do
        T.eq(ok(9, function(ctx)
            local logout = C_ClassTrial.GetClassTrialLogoutTimeSeconds
            local missing = logout() == nil
            local deadline = GetTime() + 10.5
            ctx.character({ player = { classTrial = true, classTrialLogoutAt = deadline } })
            local initial = logout() - GetTime()
            local bad = pcall(ctx.character, { player = { classTrialLogoutAt = math.huge } })
            ctx.advance(12)
            local elapsed = logout() - GetTime()
            local isTrial = C_ClassTrial.IsClassTrialCharacter()
            ctx.character({ player = { classTrial = true } })
            return J(missing, initial, bad, elapsed, isTrial, logout() == nil)
        end, client), "returned [true|10.5|false|-1.5|true|true]")
    end
end)

finish()
