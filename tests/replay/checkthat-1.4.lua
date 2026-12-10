-- What the game answers in plans/checkthat-1.4.yaml for the read-only card and CVar probes.
return {
    action = {
        ["ct1400.probes"] = function(R)
            R.env.CheckThatCard = { IsVisible = function() return true end, IsShown = function() return true end }
            R.env.FrameAlpha = function(name) return name == "CheckThatCard" and 1 or nil end
            R.env.FrameStrata = function(name) return name == "CheckThatCard" and "MEDIUM" or nil end
            R.env.CVarValue = function(name) return name == "scriptErrors" and "1" or nil end
            local a = R.App.AutoSettle()
            assert(a and a.verdict == "pass", "the 1.4.0 probes pass: " .. tostring(a and a.verdict))
        end,
    },
}
