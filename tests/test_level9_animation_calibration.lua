local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()

local callbacks = { "OnPlay", "OnLoop", "OnFinished", "OnStop", "OnPause" }

for _, client in ipairs(W.BOTH) do
    test("level 9 W9 " .. client[1] .. ": animation callback order and clock gaps", function()
        W.final(function(ctx, st)
            local observed = sample(st, "W9")
            local recorded = {}
            for i, event in ipairs(observed.events) do
                recorded[i] = event.phase .. ":" .. event.ev
            end

            local frame = CreateFrame("Frame", nil, UIParent)
            frame:SetSize(10, 10)
            frame:SetPoint("CENTER")
            local group = frame:CreateAnimationGroup()
            local alpha = group:CreateAnimation("Alpha")
            alpha:SetFromAlpha(1)
            alpha:SetToAlpha(0)
            alpha:SetDuration(0.5)
            T.eq(group:GetDuration(), observed.duration)

            local phase, loops = 1, 0
            local replayed = {}
            for _, event in ipairs(callbacks) do
                group:SetScript(event, function()
                    replayed[#replayed + 1] = phase .. ":" .. event
                    if event == "OnFinished" and phase == 1 then
                        phase = 2
                        group:SetLooping("REPEAT")
                        group:Play()
                    elseif event == "OnLoop" and phase == 2 then
                        loops = loops + 1
                        if loops == 2 then group:Stop() end
                    end
                end)
            end

            group:Play()
            -- The sample contains frame timestamps, including a first finish
            -- at t=0 on both clients. Compare order on the simulated clock.
            ctx.advance(observed.duration * 4)
            T.same(replayed, recorded)
            T.eq(group:GetLooping(), observed.looping)
        end, client[2])
    end)
end

W.both("animation deadlines follow the current playback after pause, stop and restart", function(ctx)
    local group = CreateFrame("Frame"):CreateAnimationGroup()
    group:CreateAnimation("Alpha"):SetDuration(0.5)
    local finishes = {}
    group:SetScript("OnFinished", function(_, requested)
        finishes[#finishes + 1] = tostring(requested)
    end)
    group:Play()
    ctx.advance(0.25)
    group:Pause()
    ctx.advance(0.5)
    assert(#finishes == 0 and group:IsPaused())
    group:Resume()
    ctx.advance(0.125)
    group:Restart()
    ctx.advance(0.25)
    assert(#finishes == 0 and group:IsPlaying())
    group:Stop()
    ctx.advance(0.5)
    assert(#finishes == 1 and not group:IsDone())
    group:Play()
    ctx.advance(0.5)
    return W.J(table.concat(finishes, ","), group:IsDone())
end, "returned [true,false|true]")

W.both("a finish callback cannot finish another animation in the same simulated frame", function(ctx)
    local frame = CreateFrame("Frame")
    local first, nextGroup = frame:CreateAnimationGroup(), frame:CreateAnimationGroup()
    first:CreateAnimation("Alpha"):SetDuration(0.5)
    nextGroup:CreateAnimation("Alpha"):SetDuration(0.5)
    -- An offset at the end makes the new deadline due immediately.
    first:SetScript("OnFinished", function() nextGroup:Play(false, 0.5) end)
    first:Play()
    ctx.advance(0.5)
    assert(first:IsDone() and nextGroup:IsPlaying() and nextGroup:GetProgress() == 1)
    ctx.advance(0)
    return nextGroup:IsDone()
end, "returned [true]")

W.finish()
