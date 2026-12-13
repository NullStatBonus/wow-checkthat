-- Blizzard_UIPanels_Game/Camelot/ReputationFrame.lua, FrameXMLUtil/Mainline/ReputationUtil.lua
-- and FrameXMLUtil/RenownRewardUtil.lua.
local st,installed,era=...
if era then return end
local function bind(name,methods)
    local t=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            installed[#installed+1]=path
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_reprows.lua"
        end
    end
end
local row,rep,reward,api={},{},{},{}
function row:ShowFriendshipReputationTooltip(id,anchor,options)
    local data=C_GossipInfo.GetFriendshipReputation(id)
    if not data or data.friendshipFactionID<0 then return end
    local tip=GameTooltip
    tip:SetOwner(self,anchor)
    local rank=C_GossipInfo.GetFriendshipReputationRanks(data.friendshipFactionID)
    local title=data.name
    if rank and (rank.maxLevel or 0)>0 then title=title.." ("..rank.currentLevel.." / "..rank.maxLevel..")" end
    GameTooltip_SetTitle(tip,title,HIGHLIGHT_FONT_COLOR)
    ReputationUtil.TryAppendAccountReputationLineToTooltip(tip,id)
    GameTooltip_AddBlankLineToTooltip(tip)
    tip:AddLine(data.text,nil,nil,nil,true)
    local text=data.reaction
    if data.nextThreshold then
        text=text.." ("..(data.standing-data.reactionThreshold).." / "..(data.nextThreshold-data.reactionThreshold)..")"
    end
    GameTooltip_AddHighlightLine(tip,text,true)
    if options then
        GameTooltip_AddBlankLineToTooltip(tip)
        GameTooltip_AddInstructionLine(tip,REPUTATION_BUTTON_TOOLTIP_CLICK_INSTRUCTION)
    end
    tip:Show()
end
for _,name in ipairs({"ReputationEntryMixin","ReputationSubHeaderMixin"}) do
    bind(name,row)
end

function rep.TryAppendAccountReputationLineToTooltip(tip,id)
    if tip and id and C_Reputation.IsAccountWideReputation(id) then
        GameTooltip_AddColoredLine(tip,REPUTATION_TOOLTIP_ACCOUNT_WIDE_LABEL,ACCOUNT_WIDE_FONT_COLOR,false)
    end
end
function rep.AddParagonRewardsToTooltip(tip,id)
    if not C_Reputation.IsFactionParagonForCurrentPlayer(id) then return end
    local data=C_Reputation.GetFactionDataByID(id)
    local friend=C_GossipInfo.GetFriendshipReputation(id)
    local standing
    if friend and friend.friendshipFactionID>0 then standing=friend.reaction
    elseif C_Reputation.IsMajorFaction(id) then standing=MAJOR_FACTION_MAX_RENOWN_REACHED
    else standing=GetText("FACTION_STANDING_LABEL"..data.reaction,UnitSex("player")) end
    local current,threshold,quest,pending,low=C_Reputation.GetFactionParagonInfo(id)
    if low then GameTooltip_SetTitle(tip,PARAGON_REPUTATION_TOOLTIP_TEXT_LOW_LEVEL,NORMAL_FONT_COLOR); return end
    GameTooltip_SetTitle(tip,standing,HIGHLIGHT_FONT_COLOR)
    ReputationUtil.TryAppendAccountReputationLineToTooltip(tip,id)
    GameTooltip_AddBlankLineToTooltip(tip)
    local text=PARAGON_REPUTATION_TOOLTIP_TEXT:format(data.name)
    if pending then
        local index=C_QuestLog.GetLogIndexForQuestID(quest)
        local completion=GetQuestLogCompletionText(index)
        if completion and completion~="" then text=completion end
    end
    GameTooltip_AddNormalLine(tip,text)
    if not pending and current and threshold then
        local amount=current%threshold
        GameTooltip_ShowProgressBar(tip,0,threshold,amount,REPUTATION_PROGRESS_FORMAT:format(amount,threshold))
    end
    GameTooltip_AddQuestRewardsToTooltip(tip,quest)
end
bind("ReputationUtil",rep)

-- Blizzard_GameTooltip/Mainline/GameTooltip.lua.
function api.GameTooltip_ClearProgressBars(tip)
    if tip.progressBarPool then tip.progressBarPool:ReleaseAll() end
end
function api.GameTooltip_AddProgressBar(tip,min,max,value,text)
    local frame=tip.progressBarPool:Acquire()
    frame.Bar.Label:SetText(text)
    frame.Bar:SetMinMaxValues(min,max)
    frame.Bar:SetValue(value)
    frame:SetAlpha(1)
    GameTooltip_InsertFrame(tip,frame)
end
function api.GameTooltip_ShowProgressBar(tip,min,max,value,text)
    if not tip.progressBarPool then tip.progressBarPool=CreateFramePool("FRAME",tip,"TooltipProgressBarTemplate")
    else GameTooltip_ClearProgressBars(tip) end
    GameTooltip_AddProgressBar(tip,min,max,value,text)
end
function api.GameTooltip_SetTooltipWaitingForData(tip,waiting)
    if tip.waitingForData and not waiting then tip.updateTooltipTimer=0 end
    tip.waitingForData=waiting
end
function api.GameTooltip_AddQuestRewardsToTooltip(tip,id,style,context)
    style=style or TOOLTIP_QUEST_REWARDS_STYLE_DEFAULT
    if not (GetQuestLogRewardXP(id)>0 or C_QuestInfoSystem.HasQuestRewardCurrencies(id) or GetNumQuestLogRewards(id)>0
        or GetQuestLogRewardMoney(id)>0 or GetQuestLogRewardArtifactXP(id)>0 or GetQuestLogRewardHonor(id)>0
        or C_QuestInfoSystem.HasQuestRewardSpells(id) or C_QuestInfoSystem.GetQuestLogRewardFavor(id)>0) then return end
    if tip.ItemTooltip then tip.ItemTooltip:Hide() end
    GameTooltip_AddBlankLinesToTooltip(tip,style.prefixBlankLineCount)
    if style.headerText and style.headerColor then GameTooltip_AddColoredLine(tip,style.headerText,style.headerColor,style.wrapHeaderText) end
    GameTooltip_AddBlankLinesToTooltip(tip,style.postHeaderBlankLineCount)
    local single,waiting=QuestUtils_AddQuestRewardsToTooltip(tip,id,style,context)
    if single and tip.ItemTooltip and tip.ItemTooltip:IsShown() then
        GameTooltip_AddBlankLinesToTooltip(tip,1)
        if waiting then GameTooltip_AddColoredLine(tip,RETRIEVING_DATA,RED_FONT_COLOR) end
    end
    GameTooltip_SetTooltipWaitingForData(tip,waiting)
end
bind(nil,api)

-- Blizzard_FrameXMLUtil/TitleUtil.lua and Blizzard_TransmogShared.lua.
bind("TitleUtil",{GetNameFromTitleMaskID=function(id)
    local name=GetTitleName(id)
    if name then return strtrim(name) end
end})
bind("TransmogUtil",{GetSetIcon=function(id)
    local best,first=nil,100
    for _,appearance in pairs(C_TransmogSets.GetSetPrimaryAppearances(id) or {}) do
        local source=C_TransmogCollection.GetSourceInfo(appearance.appearanceID)
        if source then
            local order=EJ_GetInvTypeSortOrder(source.invType)
            if order<first then best,first=source.itemID,order end
        end
    end
    if best then return select(5,C_Item.GetItemInfoInstant(best)) end
    return QUESTION_MARK_ICON
end})
local function itemData(id,callback,format,description)
    local item=Item:CreateFromItemID(id)
    if item:IsItemDataCached() then return item:GetItemIcon(),item:GetItemName(),format,description end
    item:ContinueOnItemLoad(callback)
    return nil,nil,format,description
end
function reward.GetRenownRewardDisplayData(r,callback)
    if not r then return end
    if r.itemID then return itemData(r.itemID,callback,RENOWN_REWARD_ITEM_NAME_FORMAT,RENOWN_REWARD_ITEM_DESCRIPTION)
    elseif r.mountID then
        local name,_,icon=C_MountJournal.GetMountInfoByID(r.mountID)
        return icon,name,RENOWN_REWARD_MOUNT_NAME_FORMAT,RENOWN_REWARD_MOUNT_DESCRIPTION
    elseif r.spellID then
        local spell=C_Spell.GetSpellInfo(r.spellID)
        return spell.iconID,spell.name,RENOWN_REWARD_SPELL_NAME_FORMAT,RENOWN_REWARD_SPELL_DESCRIPTION
    elseif r.titleMaskID then
        return nil,TitleUtil.GetNameFromTitleMaskID(r.titleMaskID),RENOWN_REWARD_TITLE_NAME_FORMAT,RENOWN_REWARD_TITLE_DESCRIPTION
    elseif r.transmogID then
        return itemData(C_Transmog.GetItemIDForSource(r.transmogID),callback,RENOWN_REWARD_TRANSMOG_NAME_FORMAT,RENOWN_REWARD_TRANSMOG_DESCRIPTION)
    elseif r.transmogSetID then
        local icon=TransmogUtil.GetSetIcon(r.transmogSetID)
        local set=C_TransmogSets.GetSetInfo(r.transmogSetID)
        if set then return icon,set.name,RENOWN_REWARD_TRANSMOGSET_NAME_FORMAT,RENOWN_REWARD_TRANSMOGSET_DESCRIPTION end
    elseif r.garrFollowerID then
        local follower=C_Garrison.GetFollowerInfo(r.garrFollowerID)
        return follower.portraitIconID,follower.name,RENOWN_REWARD_FOLLOWER_NAME_FORMAT,RENOWN_REWARD_FOLLOWER_DESCRIPTION
    elseif r.transmogIllusionSourceID then
        local info=C_TransmogCollection.GetIllusionInfo(r.transmogIllusionSourceID)
        if info then return info.icon,C_TransmogCollection.GetIllusionStrings(r.transmogIllusionSourceID),RENOWN_REWARD_ILLUSION_NAME_FORMAT,RENOWN_REWARD_ILLUSION_DESCRIPTION end
    end
end
function reward.GetUnformattedRenownRewardInfo(r,callback)
    if not r then return end
    local icon,name,format,description=RenownRewardUtil.GetRenownRewardDisplayData(r,callback)
    return r.icon or icon,r.name or name,format,r.description or description
end
function reward.GetRenownRewardInfo(r,callback)
    if not r then return end
    local icon,name,format,description=RenownRewardUtil.GetUnformattedRenownRewardInfo(r,callback)
    return icon,name and format and format:format(name) or name,description
end
function reward.AddRenownRewardsToTooltip(tip,rewards,callback)
    GameTooltip_AddHighlightLine(GameTooltip,MAJOR_FACTION_BUTTON_TOOLTIP_NEXT_REWARDS)
    for _,r in ipairs(rewards) do
        local icon,name=RenownRewardUtil.GetRenownRewardInfo(r,callback)
        local line
        if icon then line=CreateSimpleTextureMarkup(icon,16,16).." "..name end
        GameTooltip_AddNormalLine(tip,line,false)
    end
end
local function nextRewards(tip,id,callback,blank)
    local rewards=C_MajorFactions.GetRenownRewardsForLevel(id,C_MajorFactions.GetCurrentRenownLevel(id)+1)
    if #rewards>0 then
        RenownRewardUtil.AddRenownRewardsToTooltip(tip,rewards,callback or nop)
        if blank then GameTooltip_AddBlankLineToTooltip(tip) end
    end
end
function reward.AddMajorFactionLandingPageSummaryToTooltip(tip,id,callback)
    local data=C_MajorFactions.GetMajorFactionData(id)
    if not data then return end
    GameTooltip_SetTitle(tip,data.name,HIGHLIGHT_FONT_COLOR)
    ReputationUtil.TryAppendAccountReputationLineToTooltip(GameTooltip,id)
    if not C_MajorFactions.HasMaximumRenown(id) then
        GameTooltip_AddNormalLine(tip,MAJOR_FACTION_RENOWN_CURRENT_PROGRESS:format(data.renownReputationEarned,data.renownLevelThreshold))
        GameTooltip_AddBlankLineToTooltip(tip)
        nextRewards(tip,id,callback,true)
    end
end
function reward.AddMajorFactionToTooltip(tip,id,callback)
    local data=C_MajorFactions.GetMajorFactionData(id)
    if not data then return end
    GameTooltip_SetTitle(tip,data.name,HIGHLIGHT_FONT_COLOR)
    ReputationUtil.TryAppendAccountReputationLineToTooltip(tip,data.factionID)
    GameTooltip_AddHighlightLine(tip,RENOWN_LEVEL_LABEL:format(data.renownLevel))
    GameTooltip_AddBlankLineToTooltip(tip)
    GameTooltip_AddNormalLine(tip,MAJOR_FACTION_RENOWN_TOOLTIP_PROGRESS:format(data.name))
    GameTooltip_AddBlankLineToTooltip(tip)
    nextRewards(tip,data.factionID,callback)
end
bind("RenownRewardUtil",reward)
