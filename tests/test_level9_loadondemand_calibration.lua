local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local sample = W.calibration()
local probeReaders = W.probeReaders("System")

for _, client in ipairs(W.BOTH) do
    local name, toc = client[1], client[2]
    test("level 9: " .. name .. " CTProbe H4 demand-load return tuples", function()
        W.final(function(ctx, st)
            local actual, loaded = nil, {}
            local listener = CreateFrame("Frame")
            listener:RegisterEvent("ADDON_LOADED")
            listener:SetScript("OnEvent", function(_, _, addon)
                loaded[addon] = (loaded[addon] or 0) + 1
            end)
            probeReaders()("H4", function(result) actual = result end)
            ctx.advance(3)
            T.ok(actual, "H4 reader completed")
            sample(st, "H4", function(expected)
                T.same(actual.invented, expected.invented, "invented addon")
                T.same(actual.skipped, expected.skipped, "skipped addons")
                T.same(actual.absent, expected.absent, "unavailable stock addons")
                for addon in pairs(actual.addons) do
                    T.ok(expected.addons[addon], addon .. " missing from capture")
                end
                for addon, observed in pairs(expected.addons) do
                    local replayed = assert(actual.addons[addon], addon .. " missing from replay")
                    local firstLoad = observed.load.v[1] and not observed.loadedBefore.v[1]
                    T.eq(loaded[addon], firstLoad and 1 or nil, addon)
                    if observed.load.v[2] == "WRONG_GAME_TYPE" then
                        local ok, reason = C_AddOns.IsAddOnLoadable(addon:lower())
                        T.eq(ok, false)
                        T.eq(reason, "WRONG_GAME_TYPE")
                    end
                    for _, field in ipairs({ "lod", "loadedBefore", "load", "loadedAfter" }) do
                        T.same(replayed[field], observed[field], addon .. " " .. field)
                    end
                end
            end)
        end, toc)
    end)
end

W.finish()
