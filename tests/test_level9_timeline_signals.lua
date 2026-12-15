local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)
local ok, J = W.ok, W.J

test("Forever cooldown viewer hotfix refreshes listeners after replacing the catalog", function()
    T.eq(ok(9, function(ctx)
        local function row(spell) return { [13] = { spellID = spell, category = 1, isKnown = true } } end
        ctx.state({ cooldownViewer = row(51) })
        local seen = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("COOLDOWN_VIEWER_TABLE_HOTFIXED")
        f:SetScript("OnEvent", function(_, _, ...)
            seen[#seen + 1] = J(select("#", ...), C_CooldownViewer.GetCooldownViewerCooldownInfo(13).spellID)
        end)
        ctx.state({ cooldownViewer = row(52) })
        ctx.state({ cooldownViewerHotfix = row(53) })
        ctx.state({ cooldownViewerHotfix = row(53) })
        local valid = pcall(ctx.state, { cooldownViewerHotfix = { [13] = false } })
        return J(valid, C_CooldownViewer.GetCooldownViewerCooldownInfo(13).spellID, table.concat(seen, ","))
    end, W.FOREVER), "returned [false|53|0|53]")
end)

test("Forever achievement tracking snapshots refresh the legacy list once per membership change", function()
    T.eq(ok(9, function(ctx)
        local kinds = Enum.ContentTrackingType
        local seen = {}
        local f = CreateFrame("Frame")
        f:RegisterEvent("TRACKED_ACHIEVEMENT_LIST_CHANGED")
        f:SetScript("OnEvent", function(_, _, ...)
            seen[#seen + 1] = J(select("#", ...), table.concat(C_ContentTracking.GetTrackedIDs(kinds.Achievement), ","))
        end)
        local function set(achievements, mountID)
            ctx.state({ contentTracking = { tracked = {
                [kinds.Achievement] = achievements, [kinds.Mount] = { [mountID] = true },
            } } })
        end
        set(nil, 3)
        set({ [1] = true, [2] = true }, 3)
        set({ [1] = true, [2] = true }, 4)
        set({ [2] = true, [3] = true }, 4)
        ctx.state({ contentTracking = false })
        return table.concat(seen, ";")
    end, W.FOREVER), "returned [0|1,2;0|2,3;0|]")
end)

finish()
