local _, test, T, finish, H = dofile("tests/harness.lua")()
local W = dofile("tests/level9_helpers.lua")(test, T, H, finish)

W.both("gossip code prompts carry the option ID and clear when withdrawn", function(ctx)
    local seen = W.watch("GOSSIP_ENTER_CODE", "GOSSIP_CONFIRM_CANCEL")
    local gossip = { options = { { name = "Unlock", gossipOptionID = 42 } }, codePromptID = 42 }
    ctx.character({ gossip = gossip })
    ctx.character({ gossip = gossip })
    C_GossipInfo.SelectOption(42, "answer")
    T.eq(ctx.character().gossip.selected.text, "answer")
    gossip.codePromptID = nil
    ctx.character({ gossip = gossip })
    gossip.codePromptID = "42"
    T.raises(function() ctx.character({ gossip = gossip }) end, "gossip.codePromptID")
    return table.concat(seen, ",")
end, "returned [GOSSIP_ENTER_CODE|42,GOSSIP_CONFIRM_CANCEL]")

W.both("gossip map pins notify once per patch after all map records change", function(ctx)
    local prior = ctx.character().location
    local seen = W.watch("DYNAMIC_GOSSIP_POI_UPDATED")
    local pin = { id = 8, name = "Post", position = { x = 0.25, y = 0.5 } }
    ctx.character({ location = { maps = { [17] = { gossipPoi = pin }, [18] = { gossipPoi = pin } } } })
    T.eq(C_GossipInfo.GetPoiForUiMapID(17), 8)
    ctx.character({ location = { maps = { [17] = { gossipPoi = pin }, [18] = { gossipPoi = pin } } } })
    pin.name = "New post"
    ctx.character({ location = { maps = { [17] = { gossipPoi = pin } } } })
    T.eq(C_GossipInfo.GetPoiInfo(17, 8).name, "New post")
    ctx.character({ location = prior or {} })
    T.eq(C_GossipInfo.GetPoiForUiMapID(17), nil)
    return table.concat(seen, ",")
end, "returned [DYNAMIC_GOSSIP_POI_UPDATED,DYNAMIC_GOSSIP_POI_UPDATED,DYNAMIC_GOSSIP_POI_UPDATED]")

W.both("item changes refresh the current quest offer without returning to the greeting", function(ctx)
    local quest = { id = 77, title = "Supplies", rewards = { { id = 312, name = "Old reward" } } }
    ctx.character({ questgiver = { available = { quest } } })
    SelectAvailableQuest(1)
    local seen = W.watch("QUEST_ITEM_UPDATE", "QUEST_GREETING")
    local names = {}
    local listener = CreateFrame("Frame")
    listener:RegisterEvent("QUEST_ITEM_UPDATE")
    listener:SetScript("OnEvent", function()
        names[#names + 1] = GetQuestItemInfo("reward", 1)
    end)
    quest.rewards[1].name = "New reward"
    local giver = { available = { quest }, current = quest }
    ctx.character({ questgiver = giver })
    T.eq(names[1], "New reward")
    return table.concat(seen, ",")
end, "returned [QUEST_ITEM_UPDATE]")

W.finish()
