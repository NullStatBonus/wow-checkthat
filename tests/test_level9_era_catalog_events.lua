local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Era cooldown catalog reports load, changed overrides and hotfix", function()
    T.eq(W.ok(9, function(ctx)
        local seen = {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("COOLDOWN_VIEWER_DATA_LOADED")
        frame:RegisterEvent("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED")
        frame:RegisterEvent("COOLDOWN_VIEWER_TABLE_HOTFIXED")
        frame:SetScript("OnEvent", function(_, event, ...)
            local row = C_CooldownViewer.GetCooldownViewerCooldownInfo(203)
            seen[#seen + 1] = W.J(event, select("#", ...), row.overrideSpellID, ...)
        end)
        local function catalog(override, isKnown)
            return { [203] = { spellID = 55, overrideSpellID = override, category = 1, isKnown = isKnown } }
        end
        ctx.state({ cooldownViewer = catalog(56, true) })
        ctx.state({ cooldownViewer = catalog(57, true) })
        ctx.state({ cooldownViewer = catalog(nil, true) })
        ctx.state({ cooldownViewerHotfix = catalog(nil, false) })
        ctx.state({ cooldownViewerHotfix = catalog(nil, false) })
        return table.concat(seen, ";")
    end, W.ERA), "returned [COOLDOWN_VIEWER_DATA_LOADED|0|56;COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED|2|57|55|57;"
        .. "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED|2|nil|55|nil;COOLDOWN_VIEWER_TABLE_HOTFIXED|0|nil]")
end)

test("Era transmog source collection tracks added and removed modified appearances", function()
    T.eq(W.ok(9, function(ctx)
        local seen = {}
        local frame = CreateFrame("Frame")
        frame:RegisterEvent("TRANSMOG_COLLECTION_SOURCE_ADDED")
        frame:RegisterEvent("TRANSMOG_COLLECTION_SOURCE_REMOVED")
        frame:SetScript("OnEvent", function(_, event, source, ...)
            local info = C_TransmogCollection.GetSourceInfo(source)
            seen[#seen + 1] = W.J(event, source, select("#", ...), info and info.isCollected)
        end)
        local function snapshot(first, second)
            ctx.state({ transmog = { sources = {
                [23] = { isCollected = first, visualID = 7 }, [24] = { isCollected = second, visualID = 7 },
            } } })
        end
        snapshot(false, false)
        snapshot(true, false)
        snapshot(false, true)
        snapshot(false, true)
        return table.concat(seen, ";")
    end, W.ERA), "returned [TRANSMOG_COLLECTION_SOURCE_ADDED|23|0|true;"
        .. "TRANSMOG_COLLECTION_SOURCE_REMOVED|23|0|false;TRANSMOG_COLLECTION_SOURCE_ADDED|24|0|true]")
end)

finish()
