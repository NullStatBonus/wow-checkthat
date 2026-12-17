local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

for _, client in ipairs({W.ERA, W.FOREVER}) do
    test("expansion changes publish committed levels and trial upgrades on " .. client, function()
        W.ok(9, function(ctx)
            local seen, f = {}, CreateFrame("Frame")
            f:RegisterEvent("UPDATE_EXPANSION_LEVEL")
            f:SetScript("OnEvent", function(_, _, ...)
                seen[#seen + 1] = { GetExpansionLevel(), GetAccountExpansionLevel(), select("#", ...), ... }
            end)
            local function set(current, account, trial)
                ctx.character({ player = { expansion = current, accountExpansion = account, expansionTrial = trial } })
            end
            set(0, 1)
            set(0, 1)
            set(1, 1)
            set(1, 2)
            set(2, 2, true)
            set(2, 3, false)
            ctx.character({ player = {} })
            T.same(seen, {
                { 1, 1, 4, 1, 1, 0, 1 },
                { 1, 2, 4, 1, 2, 1, 1 },
                { 2, 2, 4, 2, 2, 1, 2 },
                { 2, 3, 5, 2, 3, 2, 2, true },
            })
        end, client)
    end)
end

W.finish()
