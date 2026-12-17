local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({W.ERA, W.FOREVER}) do
    test(client .. " reports completed profile loads once with the new profile visible", function()
        T.eq(W.ok(9, function(ctx)
            local calls = {}
            local frame = CreateFrame("Frame")
            frame:RegisterEvent("COMPACT_UNIT_FRAME_PROFILES_LOADED")
            frame:SetScript("OnEvent", function(_, _, ...)
                calls[#calls + 1] = W.J(select("#", ...), HasLoadedCUFProfiles(), GetRaidProfileName(1))
            end)
            ctx.character({ raidProfiles = { loaded = false } })
            local wasLoaded = HasLoadedCUFProfiles()
            CompactRaidFrameManager_SetSetting("IsShown", true)
            local afterSetting = #calls
            for _ = 1, 2 do
                ctx.character({ raidProfiles = { loaded = true, { name = "Group" } } })
            end
            return W.J(wasLoaded, afterSetting, #calls, calls[1])
        end, client), "returned [false|0|1|0|true|Group]")
    end)
end

finish()
