-- Blizzard_FrameXML/{Classic,Mainline}/AlertFrameSystems.lua
local setup, forever, coalesce, globals = ...

local function reset(frame)
    if not frame.RewardFrames then return end
    for _, button in ipairs(frame.RewardFrames) do button:Hide() end
    frame.numUsedRewardFrames = 0
end

local function acquire(frame, template)
    local index = (frame.numUsedRewardFrames or 0) + 1
    frame.numUsedRewardFrames = index
    -- The XML template appends new buttons to its parent's RewardFrames.
    local button = frame.RewardFrames and frame.RewardFrames[index] or CreateFrame("Button", nil, frame, template)
    button.itemLink, button.money, button.xp, button.currencyIndex, button.rewardID = nil, nil, nil, nil, nil
    button:Show()
    return button
end

function globals.StandardRewardAlertFrame_AdjustRewardAnchors(frame)
    if not frame.RewardFrames then return end
    for i = 1, frame.numUsedRewardFrames do
        local button, prev = frame.RewardFrames[i], frame.RewardFrames[i - 1]
        if prev then button:SetPoint("CENTER", prev, "CENTER", 36, 0)
        else button:SetPoint("TOP", frame, "TOP", 41 - 18 * frame.numUsedRewardFrames, 8) end
    end
end

function globals.DungeonCompletionAlertFrameReward_SetRewardMoney(button, amount)
    button.texture:SetTexture("Interface\\Icons\\inv_misc_coin_02")
    button.rewardID = 0
    if amount then button.money = amount end
end

function globals.DungeonCompletionAlertFrameReward_SetRewardXP(button, amount)
    button.texture:SetTexture("Interface\\Icons\\xp_icon")
    button.rewardID = 0
    if amount then button.xp = amount end
end

function globals.DungeonCompletionAlertFrameReward_SetRewardItem(button, link, texture)
    button.texture:SetTexture(texture)
    button.rewardID, button.itemLink = nil, link
end

function globals.DungeonCompletionAlertFrameReward_SetReward(button, reward)
    button.texture:SetTexture(reward.texturePath)
    button.rewardID, button.reward = reward.rewardID, reward
end

local function dungeonRewards(frame, data)
    reset(frame)
    local template = "DungeonCompletionAlertFrameRewardTemplate"
    -- Scenario and dungeon toasts combine money and XP into a single coin.
    if data.moneyAmount > 0 or data.experienceGained > 0 then
        DungeonCompletionAlertFrameReward_SetRewardMoney(acquire(frame, template))
    end
    for i = 1, data.numRewards do
        DungeonCompletionAlertFrameReward_SetReward(acquire(frame, template), data.rewards[i])
    end
    StandardRewardAlertFrame_AdjustRewardAnchors(frame)
    frame.dungeonTexture:SetTexture(data.iconTextureFile)
    frame.rewardData = data
end

function setup.DungeonCompletion(frame, data)
    PlaySound(SOUNDKIT.LFG_REWARDS)
    local raid, heroic = data.subtypeID == LFG_SUBTYPEID_RAID, data.subtypeID == LFG_SUBTYPEID_HEROIC
    frame.raidArt:SetShown(raid)
    if forever then
        frame.dungeonArt:SetShown(not raid)
        frame.dungeonTexture:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", raid and 26 or 13, raid and 15 or 18)
        frame.completionText:SetPoint("TOP", 25, raid and -28 or -25)
        frame.glowFrame.glow:SetPoint("CENTER", 0, raid and -2 or 1)
        frame.shine:SetPoint("BOTTOMLEFT", 0, raid and 1 or 4)
    else
        for i = 1, 4 do frame["dungeonArt" .. i]:SetShown(not raid) end
        frame.dungeonTexture:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", raid and 26 or 13, raid and 18 or 13)
    end
    dungeonRewards(frame, data)
    frame.instanceName:SetText(data.name)
    frame.heroicIcon:SetShown(heroic)
    frame.instanceName:SetPoint("TOP", heroic and 33 or 25, forever and (raid and -43 or -39) or -44)
end

function setup.Scenario(frame, data)
    PlaySound(SOUNDKIT.UI_SCENARIO_ENDING)
    frame.BonusStar:SetShown(data.hasBonusStep and data.isBonusStepComplete)
    dungeonRewards(frame, data)
    frame.dungeonName:SetText(data.name)
end

local function questRewards(frame, template, money, xp, currencies)
    reset(frame)
    if money > 0 then DungeonCompletionAlertFrameReward_SetRewardMoney(acquire(frame, template), money) end
    local atMaxLevel = forever and GameRulesUtil.IsPlayerAtEffectiveMaxLevel or IsPlayerAtEffectiveMaxLevel
    if xp > 0 and not atMaxLevel() then DungeonCompletionAlertFrameReward_SetRewardXP(acquire(frame, template), xp) end
    for index, texture in ipairs(currencies or {}) do
        local button = acquire(frame, template)
        button.texture:SetTexture(texture)
        button.currencyIndex = index
    end
    StandardRewardAlertFrame_AdjustRewardAnchors(frame)
end

function setup.Invasion(frame, questID, name, bonus, xp, money)
    PlaySound(SOUNDKIT.UI_SCENARIO_ENDING)
    frame.questID = questID
    frame.ZoneName:SetText(name)
    frame.BonusStar:SetShown(bonus)
    questRewards(frame, "InvasionAlertFrameRewardTemplate", money, xp)
end

function setup.WorldQuestComplete(frame, data)
    PlaySound(SOUNDKIT.UI_WORLDQUEST_COMPLETE)
    frame.questID = data.questID
    frame.QuestName:SetText(data.taskName)
    frame.QuestTexture:SetTexture(data.icon)
    if forever then frame.ToastText:SetText(data.displayAsObjective and TOAST_OBJECTIVE_COMPLETE or WORLD_QUEST_COMPLETE) end
    questRewards(frame, "WorldQuestFrameRewardTemplate", data.money, data.xp, data.currencyRewards)
end

function coalesce.Invasion(frame, questID, link, texture)
    if frame.questID ~= questID then return ALERT_FRAME_COALESCE_CONTINUE end
    DungeonCompletionAlertFrameReward_SetRewardItem(acquire(frame, "WorldQuestFrameRewardTemplate"), link, texture)
    StandardRewardAlertFrame_AdjustRewardAnchors(frame)
    return ALERT_FRAME_COALESCE_SUCCESS
end

function coalesce.WorldQuestComplete(frame, questID, link, texture)
    if not link then return ALERT_FRAME_COALESCE_CONTINUE end
    return coalesce.Invasion(frame, questID, link, texture)
end

function setup.DigsiteComplete(frame, name, texture)
    frame.DigsiteType:SetText(name)
    frame.DigsiteTypeTexture:SetTexture(texture)
    PlaySound(SOUNDKIT.UI_DIG_SITE_COMPLETION_TOAST)
end
