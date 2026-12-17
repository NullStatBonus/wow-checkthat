local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

test("Forever transmog source events reflect changes to individual collected sources", function()
    T.eq(W.ok(9, function(ctx)
        local sources = { [8] = { visualID = 3, isCollected = true }, [9] = { visualID = 3, isCollected = false } }
        ctx.state({ transmog = { sources = sources } })
        local events = W.watch("TRANSMOG_COLLECTION_SOURCE_ADDED", "TRANSMOG_COLLECTION_SOURCE_REMOVED")
        sources[8].isCollected = false
        sources[9].isCollected = true
        sources[10] = { visualID = 3, isCollected = true }
        ctx.state({ transmog = { sources = sources } })
        ctx.state({ transmog = { sources = sources } })
        sources[10] = nil
        ctx.state({ transmog = { sources = sources } })
        return W.J(C_TransmogCollection.PlayerHasTransmogItemModifiedAppearance(9), table.concat(events, ","))
    end, W.FOREVER), "returned [true|TRANSMOG_COLLECTION_SOURCE_REMOVED|8,TRANSMOG_COLLECTION_SOURCE_ADDED|9,"
        .. "TRANSMOG_COLLECTION_SOURCE_ADDED|10,TRANSMOG_COLLECTION_SOURCE_REMOVED|10]")
end)

test("Forever content tracking announces changed availability and metadata", function()
    T.eq(W.ok(9, function(ctx)
        local kind, target = Enum.ContentTrackingType.Appearance, Enum.ContentTrackingTargetType.Achievement
        local fixture = { entries = { [kind] = { [7] = { title = "Old" } } }, targets = { [target] = { [9] = { text = "Near" } } } }
        ctx.state({ contentTracking = fixture })
        local events = W.watch("CONTENT_TRACKING_IS_ENABLED_UPDATE", "TRACKABLE_INFO_UPDATE", "TRACKING_TARGET_INFO_UPDATE")
        fixture.enabled = false
        fixture.entries[kind][7].title = "New"
        fixture.targets[target][9].text = "Far"
        ctx.state({ contentTracking = fixture })
        ctx.state({ contentTracking = fixture })
        return W.J(C_ContentTracking.GetTitle(kind, 7), C_ContentTracking.GetObjectiveText(target, 9, false), table.concat(events, ","))
    end, W.FOREVER), "returned [New|Far|CONTENT_TRACKING_IS_ENABLED_UPDATE|false,TRACKABLE_INFO_UPDATE|0|7,"
        .. "TRACKING_TARGET_INFO_UPDATE|2|9]")
end)

test("Forever trait tree changes announce only the affected trees", function()
    T.eq(W.ok(9, function(ctx)
        local traits = { trees = { [10] = { nodes = { 1 } }, [20] = { nodes = { 2 } } } }
        ctx.character({ traits = traits })
        local events = W.watch("TRAIT_TREE_CHANGED")
        traits.trees[10].nodes[2] = 3
        ctx.character({ traits = traits })
        ctx.character({ traits = traits })
        traits.trees[20] = nil
        ctx.character({ traits = traits })
        return W.J(#C_Traits.GetTreeNodes(10), table.concat(events, ","))
    end, W.FOREVER), "returned [2|TRAIT_TREE_CHANGED|10,TRAIT_TREE_CHANGED|20]")
end)

test("Forever creating and deleting saved trait loadouts announce their configuration", function()
    T.eq(W.ok(9, function(ctx)
        ctx.character({ traits = { activeConfigID = 1, configs = { [1] = { specID = 71 } } } })
        local frame = CreateFrame("Frame")
        local created, deleted
        frame:RegisterEvent("TRAIT_CONFIG_CREATED")
        frame:RegisterEvent("TRAIT_CONFIG_DELETED")
        frame:SetScript("OnEvent", function(_, event, payload)
            if event == "TRAIT_CONFIG_CREATED" then created = W.J(payload.ID, payload.name)
            else deleted = payload end
        end)
        C_ClassTalents.RequestNewConfig("Example")
        local id = C_ClassTalents.GetConfigIDsBySpecID(71)[1]
        C_ClassTalents.DeleteConfig(id)
        ctx.advance(0)
        return W.J(created, deleted)
    end, W.FOREVER), "returned [2|Example|2]")
end)

test("Forever scene ownership announces new IDs after the initial snapshot", function()
    T.eq(W.ok(9, function(ctx)
        local seen = W.watch("NEW_WARBAND_SCENE_ADDED")
        local entries = { [9] = { owned = false }, [5] = { owned = true } }
        local state = { account = { warbandScenes = { entries = entries } } }
        ctx.state(state)
        entries[9].owned = true
        entries[7] = { owned = true }
        entries[5].isFavorite = true
        ctx.state(state)
        ctx.state(state)
        entries[9].owned = false
        ctx.state(state)
        return W.J(C_WarbandScene.HasWarbandScene(7), table.concat(seen, ","))
    end, W.FOREVER), "returned [true|NEW_WARBAND_SCENE_ADDED|7,NEW_WARBAND_SCENE_ADDED|9]")
end)

test("Forever Runeforge metadata refresh does not imply learning a power", function()
    T.eq(W.ok(9, function(ctx)
        local seen = W.watch("RUNEFORGE_POWER_INFO_UPDATED", "NEW_RUNEFORGE_POWER_ADDED")
        local powers = { [5] = { name = "First" } }
        local spec = { powers = powers }
        ctx.state({ runeforge = spec })
        powers[5].name = "Updated"
        ctx.state({ runeforge = spec })
        powers[7], spec.newPowerID = { name = "Second" }, 7
        ctx.state({ runeforge = spec })
        ctx.state({ runeforge = spec })
        T.raises(function() ctx.state({ runeforge = { newPowerID = 8, powers = powers } }) end, "newPowerID")
        local name = C_LegendaryCrafting.GetRuneforgePowerInfo(7).name
        return W.J(name, table.concat(seen, ","))
    end, W.FOREVER), "returned [Second|RUNEFORGE_POWER_INFO_UPDATED|5,RUNEFORGE_POWER_INFO_UPDATED|7,NEW_RUNEFORGE_POWER_ADDED|7]")
end)

W.finish()
