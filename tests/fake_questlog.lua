-- Forever Mainline QuestMapFrame.lua and QuestUtils.lua with Camelot overrides.
local st,installed,era = ...
local g = _G
local function bind(path,fn,force)
    local owner,key = path:match("^([^.]+)%.(.+)$")
    local t = owner and g[owner] or g
    key = key or path
    if (st.generated[path] and t[key]==st.generated[path]) or (force and st.installedFrom[path]=="blizzard-ui") then
        t[key] = fn
        installed[#installed+1] = path
        st.generated[path],st.installedFrom[path] = nil,"fake_questlog.lua"
    end
    return t[key]
end

-- Blizzard_SharedXMLBase/TextureUtil.lua
bind("SetupTextureKitOnFrame",function(kit,frame,fmt,visibility,size)
    if not frame then return end
    local success=false
    if kit then
        if frame:GetObjectType()=="StatusBar" then
            success=frame:SetStatusBarTexture(g.GetFinalNameFromTextureKit(fmt,kit))
        elseif frame.SetAtlas then
            success=frame:SetAtlas(g.GetFinalNameFromTextureKit(fmt,kit),size)
        end
    end
    if visibility then frame:SetShown(success) end
end)
bind("SetupTextureKitOnFrames",function(kit,frames,visibility,size)
    if not kit and not visibility then return end
    for frame,fmt in pairs(frames) do g.SetupTextureKitOnFrame(kit,frame,fmt,visibility,size) end
end)
bind("SetupTextureKitOnRegions",function(kit,frame,regions,visibility,size)
    if not kit and not visibility then return end
    local frames={}
    for key,fmt in pairs(regions) do
        if frame[key] then frames[frame[key]]=fmt end
    end
    return g.SetupTextureKitOnFrames(kit,frames,visibility,size)
end)
if era then return end

bind("QuestUtil.IsQuestTagIconHidden",function() return g.QuestUtilsOverrides.questTagIconHidden end)
bind("QuestUtil.GetQuestTypeDetails",function(id)
    local info = g.C_QuestLog.GetQuestTagInfo(id)
    if info then return info.tagID,info.tagName,g.QUEST_TAG_ATLAS[info.tagID] end
    return nil,nil,nil
end)
bind("QuestUtils_GetQuestTagAtlas",function(tag,world)
    if world~=nil then return g.WORLD_QUEST_TYPE_ATLAS[world] end
    return tag and g.QUEST_TAG_ATLAS[tag]
end)
local function dungeon(info)
    if info.worldQuestType~=nil then return g.WORLD_QUEST_TYPE_DUNGEON_TYPES[info.worldQuestType] end
    return g.QUEST_TAG_DUNGEON_TYPES[info.tagID]
end
bind("QuestUtils_IsQuestDungeonQuest",function(id)
    local info = g.C_QuestLog.GetQuestTagInfo(id)
    return info and dungeon(info)
end)
local function tagLine(tag,world,text,w,h)
    local atlas = g.QuestUtils_GetQuestTagAtlas(tag,world)
    if not atlas then return end
    if g.QuestUtil.IsQuestTagIconHidden() then return text end
    return g.CreateAtlasMarkup(atlas,w or 20,h or 20).." "..text
end
bind("QuestUtils_GetQuestTypeIconMarkupString",function(id,w,h)
    local info = g.C_QuestLog.GetQuestTagInfo(id)
    if info then return tagLine(info.tagID,info.worldQuestType,info.tagName,w,h) end
end)
local function addLine(tip,text,tag,world,color,w,h)
    local line = tagLine(tag,world,text,w,h)
    if line then tip:AddLine(line,color:GetRGB()) end
end
bind("QuestUtils_AddQuestTagLineToTooltip",addLine)
bind("QuestUtils_AddQuestTypeToTooltip",function(tip,id,color,w,h)
    local info = g.C_QuestLog.GetQuestTagInfo(id)
    if info and dungeon(info) then addLine(tip,info.tagName,info.tagID,info.worldQuestType,color,w,h) end
end)
bind("QuestUtilsOverrides.GetQuestTitlePrefix",function(info)
    return "["..info.difficultyLevel..(g.C_QuestLog.IsEliteQuest(info.questID) and "+" or "").."] "
end)
bind("QuestUtilsOverrides.GetQuestTagText",function(id)
    local info = g.C_QuestLog.GetQuestTagInfo(id)
    if not info then return end
    local tag,c = info.tagID,g.Constants.QuestConsts
    local text = tag==c.QUEST_INFO_ELITE_ID and g.ELITE or tag==c.QUEST_INFO_DUNGEON_ID and g.CALENDAR_TYPE_DUNGEON
        or tag==c.QUEST_INFO_PVP_ID and g.CALENDAR_TYPE_PVP or tag==c.QUEST_INFO_RAID_ID and g.RAID
    if text then return g.PARENS_TEMPLATE:format(text) end
end)
bind("QuestUtils_GetNumPartyMembersOnQuest",function(id)
    local n=0
    for i=1,g.GetNumSubgroupMembers() do
        if g.C_QuestLog.IsUnitOnQuest("party"..i,id) then n=n+1 end
    end
    return n
end)
bind("QuestUtil.CanRemoveQuestWatch",function() return not g.C_PlayerInfo.IsPlayerNPERestricted() end)
bind("QuestMapQuestOptions_TrackQuest",function(id)
    local q = g.C_QuestLog
    if g.QuestUtils_IsQuestWatched(id) then
        if g.QuestUtil.CanRemoveQuestWatch() then q.RemoveQuestWatch(id) end
    elseif q.GetNumQuestWatches() >= g.Constants.QuestWatchConsts.MAX_QUEST_WATCHES then
        g.UIErrorsFrame:AddMessage(g.OBJECTIVES_WATCH_TOO_MANY,1,0.1,0.1,1)
    else q.AddQuestWatch(id) end
end)
bind("QuestMapQuestOptions_ShareQuest",function(id)
    g.QuestLogPushQuest(g.C_QuestLog.GetLogIndexForQuestID(id))
    g.PlaySound(g.SOUNDKIT.IG_QUEST_LOG_OPEN)
end)
bind("QuestMapQuestOptions_AbandonQuest",function(id)
    local q = g.C_QuestLog
    local old = q.GetSelectedQuest()
    q.SetSelectedQuest(id)
    q.SetAbandonQuest()
    local items,names = q.GetAbandonQuestItems(),{}
    if items then
        local item = g.Item:CreateFromItemID(0)
        for _,itemID in ipairs(items) do
            item:SetItemID(itemID)
            local name = item:GetItemName()
            if name then names[#names+1] = name end
        end
    end
    local title = g.QuestUtils_GetQuestName(q.GetAbandonQuest())
    if #names>0 then
        g.StaticPopup_Hide("ABANDON_QUEST")
        g.StaticPopup_Show("ABANDON_QUEST_WITH_ITEMS",title,table.concat(names,", "))
    else
        g.StaticPopup_Hide("ABANDON_QUEST_WITH_ITEMS")
        g.StaticPopup_Show("ABANDON_QUEST",title)
    end
    q.SetSelectedQuest(old)
end)

bind("QuestMapLog_GetCampaignTooltip",function() return g.QuestScrollFrame.CampaignTooltip end)
bind("QuestMapLog_GetStoryTooltip",function() return g.QuestScrollFrame.StoryTooltip end)
bind("QuestLogQuests_GetQuestButton",function(id)
    for b in g.QuestScrollFrame.titleFramePool:EnumerateActive() do
        if b.questID==id then return b end
    end
end)
local function shift(b,delta)
    local point,_,_,x,y = b.Text:GetPoint(1)
    b.Text:SetPoint(point,x+delta,y-delta)
end
bind("QuestMapLogTitleButton_OnMouseDown",function(b) shift(b,1) end)
bind("QuestMapLogTitleButton_OnMouseUp",function(b) shift(b,-1) end)
bind("QuestLogQuests_ShowQuestCount",function()
    g.QuestLogCount:Show()
    g.QuestScrollFrame.SearchBox:SetSize(g.InputUtil.IsMKBUIEnabled() and 200 or 190,20)
    local _,count = g.C_QuestLog.GetNumQuestLogEntries()
    local max = g.Constants.QuestLogConsts.MAXIMUM_NUM_QUESTS_LOG_CAN_ACCEPT
    g.QuestLogQuestCount:SetFormattedText(g.QUEST_LOG_COUNT_TEMPLATE,count>max and g.RED_FONT_COLOR_CODE or "|cffffffff",count,max)
end)

-- The captured scroll frame has pools but no XML parent links or title resetter.
local map,s = g.QuestMapFrame,g.QuestScrollFrame
local setIndex = bind("QuestLogMixin.SetFrameLayoutIndex",function(self,frame)
    frame.layoutIndex = self.layoutIndex or 1
    self.layoutIndex = frame.layoutIndex+1
end)
local reset = bind("QuestLogMixin.ResetLayoutIndex",function(self) self.layoutIndex=1 end)
local last = bind("QuestLogMixin.GetLastLayoutIndex",function(self) return (self.layoutIndex or 1)-1 end)
if not (map and s and s.titleFramePool) then return end
map.SetFrameLayoutIndex,map.ResetLayoutIndex,map.GetLastLayoutIndex = setIndex,reset,last
s.titleFramePool = g.CreateFramePool("BUTTON",s.Contents,"QuestLogTitleTemplate",function(_,frame)
    frame:Hide()
    frame:ClearAllPoints()
    frame.info=nil
end)

-- Blizzard_FrameXMLUtil/CampaignUtil.lua and WarCampaignTemplates.lua.
local function methods(name,t)
    for key,fn in pairs(t) do bind(name.."."..key,fn) end
end
methods("CampaignUtil",{
    BuildChapterProgressText=function(c,fmt,canHide,percentFmt)
        local total,done = c:GetChapterCount(),c:GetCompletedChapterCount()
        if canHide and c.hideFutureChapters then
            local percent = total>0 and math.floor(done/total*100) or 0
            return (percentFmt or fmt or g.CAMPAIGN_PROGRESS_CHAPTERS_PERCENT):format(percent)
        end
        return (fmt or g.CAMPAIGN_PROGRESS_CHAPTERS):format(done,total)
    end,
    GetSingleChapterText=function(id,spacing,hide)
        local chapter = g.CampaignChapterCache:Get(id)
        if chapter:IsComplete() then
            local check = g.CreateTextureMarkup("Interface/Scenarios/ScenarioIcon-Check",16,16,16,16,0,1,0,1,0,-spacing)
            return check.." "..g.GREEN_FONT_COLOR:WrapTextInColorCode(chapter.name)
        end
        local active = chapter:IsInProgress()
        if active or not hide then
            return (active and g.HIGHLIGHT_FONT_COLOR or g.LIGHTGRAY_FONT_COLOR):WrapTextInColorCode(chapter.name)
        end
    end,
    BuildAllChaptersText=function(c,spacing,canHide)
        local lines,hide = {},canHide and c.hideFutureChapters
        for _,id in ipairs(c.chapterIDs) do
            lines[#lines+1] = g.CampaignUtil.GetSingleChapterText(id,spacing,hide)
        end
        if #lines==0 and hide and c:GetChapterCount()>0 then
            lines[1] = g.CampaignUtil.GetSingleChapterText(c.chapterIDs[1],spacing)
        end
        return table.concat(lines,"\n")
    end,
})

local function position(tip,header,parent)
    tip:ClearAllPoints()
    local right = g.UIParent:GetRight()
    if tip:GetWidth()>right-(parent:GetRight() or right) then
        tip:SetPoint("TOPRIGHT",header,"TOPLEFT",-5,0)
    else
        tip:SetPoint("TOPLEFT",header,"TOPRIGHT",27,0)
    end
    tip:Show()
end
local function setText(field,text,color)
    field:SetText(text or "")
    field:SetTextColor((color or g.NORMAL_FONT_COLOR):GetRGB())
end
local function warReward(tip,id)
    if g.GetNumQuestLogRewards(id)>0 then
        if not g.EmbeddedItemTooltip_SetItemByQuestReward(tip,1,id) then tip:Hide() end
    elseif g.C_QuestInfoSystem.HasQuestRewardSpells(id) then
        if not g.EmbeddedItemTooltip_SetSpellByFirstQuestReward(tip,id) then tip:Hide() end
    else
        if g.QuestUtils_AddQuestCurrencyRewardsToTooltip(id,nil,tip)==0 then tip:Hide() end
        g.EmbeddedItemTooltip_UpdateSize(tip)
    end
end
methods("CampaignTooltipMixin",{
    OnShow=function(self)
        self.ticker = g.C_Timer.NewTicker(0.25,function() self:SetCampaign(self.campaign) end)
    end,
    OnHide=function(self)
        if self.ticker then self.ticker:Cancel(); self.ticker=nil end
    end,
    SetCampaign=function(self,c)
        self.campaign=c
        if c.isWarCampaign then self:SetWarCampaign(c) else self:SetJourneyCampaign(c) end
    end,
    SetJourneyCampaign=function(self,c)
        self.ItemTooltip:Hide()
        self.CompleteRewardText:Hide()
        self.ChapterTitle:SetSpacing(4)
        self.Description:SetSpacing(4)
        self.Title:SetText(c.name)
        self.ChapterTitle:SetText(g.CampaignUtil.BuildChapterProgressText(c,g.CAMPAIGN_PROGRESS_CHAPTERS_TOOLTIP,true,g.CAMPAIGN_PROGRESS_CHAPTERS_PERCENT_TOOLTIP))
        self.Description:SetText(g.CampaignUtil.BuildAllChaptersText(c,4,true))
        self:Layout()
        self:Show()
    end,
    SetWarCampaign=function(self,c)
        self.ChapterTitle:SetSpacing(0)
        self.Description:SetSpacing(0)
        self.Title:SetText(c.name)
        local id = c:GetCurrentChapterID()
        local chapter = id and g.C_CampaignInfo.GetCampaignChapterInfo(id)
        if chapter then
            self.ChapterTitle:SetText(chapter.name)
            setText(self.Description,chapter.description,g.HIGHLIGHT_FONT_COLOR)
            warReward(self.ItemTooltip,chapter.rewardQuestID)
        else
            self.ChapterTitle:SetText(id and c.name or nil)
            local reason = c:GetFailureReason()
            setText(self.Description,not id and c:IsComplete() and g.WAR_CAMPAIGN_DONE_DESCRIPTION or reason and reason.text)
            self.ItemTooltip:Hide()
        end
        self.CompleteRewardText:SetShown(self.ItemTooltip:IsShown())
        self:Layout()
        self:Show()
    end,
})
local tooltip=s.CampaignTooltip
tooltip:Hide()
if not rawget(tooltip,"ItemTooltip") then
    tooltip.ItemTooltip=g.CreateFrame("Frame",nil,tooltip,"InternalEmbeddedItemTooltipTemplate")
end
tooltip.ItemTooltip:Hide()
g.Mixin(tooltip,g.CampaignTooltipMixin)
tooltip:SetScript("OnShow",tooltip.OnShow)
tooltip:SetScript("OnHide",tooltip.OnHide)
-- VerticalLayoutFrame XML supplies 250px text columns and 10/4px vertical padding.
tooltip.Layout=function(self)
    local height=14
    for _,field in ipairs({self.Title,self.ChapterTitle,self.Description,self.CompleteRewardText}) do
        field:SetWidth(250)
        if field:IsShown() then height=height+field:GetStringHeight() end
    end
    if self.ItemTooltip:IsShown() then height=height+self.ItemTooltip:GetHeight() end
    self:SetSize(270,height)
end
bind("CampaignHeaderTooltipableMixin.ShowTooltip",function(self)
    local c=self:GetCampaign()
    if c:IsContainerCampaign() then return end
    local tip=g.QuestMapLog_GetCampaignTooltip()
    tip:SetCampaign(c)
    position(tip,self,g.WorldMapFrame)
end,true)
methods("CampaignNextObjectiveMixin",{
    Set=function(self,reason)
        self.mapID,self.questID=reason.mapID,reason.questID
        if reason.text then self.Text:SetText(reason.text) end
        self:Show()
        self:MarkDirty()
    end,
    Clear=function(self)
        self.Text:SetText("")
        self.mapID=nil
        self:Hide()
        self:GetParent():MarkDirty()
    end,
})
methods("CampaignHeaderCollapsibleMixin",{
    SetCollapsed=function(self,collapsed)
        if collapsed then g.CollapseQuestHeader(self.questLogIndex) else g.ExpandQuestHeader(self.questLogIndex) end
        return collapsed
    end,
    ToggleCollapsed=function(self) return self:SetCollapsed(not self:IsCollapsed()) end,
    OnClick=function(self,button)
        if not self:GetCampaign():IsContainerCampaign() and button=="LeftButton" then
            g.PlaySound(self:ToggleCollapsed() and g.SOUNDKIT.UI_JOURNEYS_COLLAPSE_HEADER or g.SOUNDKIT.UI_JOURNEYS_EXPAND_HEADER)
        end
    end,
    UpdateCollapsedState=function(self)
        local collapsed=self:IsCollapsed()
        self.CollapseButton:UpdateCollapsedState(collapsed)
        if self.SelectedHighlight then self.SelectedHighlight:SetShown(not collapsed) end
        return collapsed
    end,
})
local function updateProgress(self)
    local c=self:GetCampaign()
    local text=c:IsContainerCampaign() and g.CONTAINER_CAMPAIGN_PROGRESS or g.CampaignUtil.BuildChapterProgressText(c)
    self:SetProgressText(text,g.HIGHLIGHT_FONT_COLOR)
end
local function title(self,highlight)
    local color=self.titleColors and self.titleColors[highlight] or (highlight and g.HIGHLIGHT_FONT_COLOR or g.DISABLED_FONT_COLOR)
    setText(self.Text,self:GetCampaign().name,color)
end
local display={
    GetCampaign=function(self) return self.campaign end,
    GetQuestLogIndex=function(self) return self.questLogIndex end,
    IsCollapsed=function(self) return self.isCollapsed end,
    SetCampaignFromQuestHeader=function(self,info)
        self.questLogIndex,self.isCollapsed=info.questLogIndex,info.isCollapsed
        self:SetCampaign(info.campaignID)
    end,
    SetProgressText=function(self,text,color) setText(self.Progress,text,color) end,
    UpdateJourneyProgressText=updateProgress,
    UpdateNextObjective=function(self,state)
        if state==g.Enum.CampaignState.Stalled and not self.suppressNextText then
            local reason=self:GetCampaign():GetFailureReason()
            if reason and reason.text and not self:IsCollapsed() then
                self.NextObjective:Set(reason)
                self:SetHitRectInsets(0,0,0,self.NextObjective.Text:GetStringHeight()+6)
                self.bottomPadding=10
                return
            end
        end
        self.NextObjective:Clear()
        self:SetHitRectInsets(0,0,0,0)
        self.bottomPadding=0
    end,
}
methods("CampaignHeaderMinimalMixin",display)
display.UpdateProgress=function(self,state) self:UpdateJourneyProgressText(state) end
display.UpdateTitle=function(self,complete)
    self.Text:SetWidth(214)
    title(self,not complete)
    self.Text:SetWidth(self.Text:GetStringWidth()+1)
end
display.UpdateComplete=function(self,complete) self.Background:SetDesaturated(complete) end
display.UpdateTextureKit=function(self)
    g.SetupTextureKitOnRegions(self:GetCampaign().uiTextureKit,self,{Background="Campaign_%s",HighlightTexture="Campaign_%s"})
end
methods("CampaignHeaderMixin",display)
display.SetCampaign=function(self,id)
    local c=g.CampaignCache:Get(id)
    self.campaign=c
    self:UpdateTextureKit()
    if self.CollapseButton then self.CollapseButton:SetShown(not c:IsContainerCampaign()) end
    local state=c:GetState()
    local complete=state==g.Enum.CampaignState.Complete
    self:UpdateComplete(complete)
    self:UpdateTitle(complete)
    self:UpdateProgress(state)
    self:UpdateNextObjective(state)
    self:MarkDirty()
    self:Show()
end
methods("CampaignHeaderDisplayMixin",display)
local function setCampaign(self,id)
    g.CampaignHeaderDisplayMixin.SetCampaign(self,id)
    self:UpdateCollapsedState()
end
methods("CampaignHeaderMinimalMixin",{
    SetCampaign=setCampaign,
    UpdateTitle=function(self) title(self,false) end,
    GetButtonType=function() return g.QuestLogButtonTypes.HeaderCampaignMinimal end,
})
-- WarCampaignTemplates.lua deliberately leaves these hooks empty.
local function hook() end
st.clientHooks=st.clientHooks or {}
for _,path in ipairs({"CampaignHeaderMinimalMixin.UpdateTextureKit","CampaignHeaderMinimalMixin.UpdateComplete",
                      "CampaignHeaderMinimalMixin.UpdateProgress","CampaignHeaderMixin.CheckOnLeave"}) do
    st.clientHooks[path]=true
    bind(path,hook)
end
bind("CampaignLoreButtonMixin.SetMode",function(self,mode)
    if self.mode==mode then return end
    if mode=="overview" then
        self:SetHighlightAtlas("Campaign-QuestLog-LoreBook-Highlight","ADD")
        self:SetNormalAtlas("Campaign-QuestLog-LoreBook")
    elseif mode=="questlog" then
        self:SetHighlightAtlas("Campaign-QuestLog-LoreBook-Back-Glow","ADD")
        self:SetNormalAtlas("Campaign-QuestLog-LoreBook-Back")
    end
    self.mode=mode
end)
methods("CampaignHeaderMixin",{
    GetButtonType=function() return g.QuestLogButtonTypes.HeaderCampaign end,
    SetCampaign=function(self,id)
        setCampaign(self,id)
        self:RequestLore()
    end,
    RequestLore=function(self)
        self.LoreButton:SetMode("overview")
        self:RegisterEvent("LORE_TEXT_UPDATED_CAMPAIGN")
        self.hasLoreEntries=false
        g.C_LoreText.RequestLoreTextForCampaignID(self:GetCampaign():GetID())
    end,
    HasLoreEntries=function(self) return self.hasLoreEntries end,
    OnEnter=function(self)
        self:ShowTooltip()
        self.HighlightTexture:Show()
        if not self:HasLoreEntries() then g.C_LoreText.RequestLoreTextForCampaignID(self:GetCampaign():GetID()) end
    end,
    OnLeave=function(self)
        g.QuestMapLog_GetCampaignTooltip():Hide()
        self.HighlightTexture:Hide()
    end,
})
-- Blizzard_SharedXML/ListTemplates.lua, CollapseButtonTemplate.
bind("CollapseButtonMixin.UpdateCollapsedState",function(self,collapsed)
    self.collapsed=collapsed
    local atlas=collapsed and "common-button-list-plus" or "common-button-list-minus"
    self.Icon:SetAtlas(atlas,true)
    self:SetHighlightAtlas(atlas)
end)
local function preparePool(pool,minimal)
    local acquire=pool.Acquire
    pool.Acquire=function(self,...)
        local b,new=acquire(self,...)
        if not new then return b,new end
        b:SetParent(s.Contents)
        g.Mixin(b,minimal and g.CampaignHeaderMinimalMixin or g.CampaignHeaderMixin,g.CampaignHeaderCollapsibleMixin)
        if not minimal then
            g.Mixin(b,g.CampaignHeaderTooltipableMixin)
            b.LoreButton.SetMode=g.CampaignLoreButtonMixin.SetMode
        end
        g.Mixin(b.NextObjective,g.CampaignNextObjectiveMixin)
        b.NextObjective:SetParent(b)
        b.MarkDirty=g.BaseLayoutMixin.MarkDirty
        b.NextObjective.MarkDirty=b.MarkDirty
        b.CollapseButton.UpdateCollapsedState=g.CollapseButtonMixin.UpdateCollapsedState
        return b,new
    end
end
preparePool(s.campaignHeaderFramePool,false)
preparePool(s.campaignHeaderMinimalFramePool,true)
local function campaignHeader(info)
    local pool=info.useMinimalHeader and s.campaignHeaderMinimalFramePool or s.campaignHeaderFramePool
    local b=pool:Acquire()
    b:SetCampaignFromQuestHeader(info)
    b.sortKey=info.headerSortKey
    map:SetFrameLayoutIndex(b)
    b:Show()
end
-- Story progress uses achievement criteria for the active map, independent of campaigns.
local function story()
    local id,zone=g.C_QuestLog.GetZoneStoryInfo(map:GetParent():GetMapID())
    if not id then return end
    local info=g.C_Map.GetMapInfo(zone)
    return id,info and info.name,g.GetAchievementNumCriteria(id) or 0
end
local function progress(id,count,visit)
    local done=0
    for i=1,count do
        local text,_,complete=g.GetAchievementCriteriaInfo(id,i)
        if complete then done=done+1 end
        if visit then visit(i,text,complete) end
    end
    return done
end
local function showStory()
    local header=s.Contents.StoryHeader
    local id,name,count=story()
    header:SetShown(id~=nil)
    if not id then return end
    map:SetFrameLayoutIndex(header)
    header.Text:SetText(name)
    header.Progress:SetFormattedText(g.QUEST_STORY_STATUS,progress(id,count),count)
end
methods("StoryHeaderMixin",{
    GetButtonType=function() return g.QuestLogButtonTypes.StoryHeader end,
    OnEnter=function(self)
        self:ShowTooltip()
        self.HighlightTexture:Show()
    end,
    OnLeave=function(self)
        s.StoryTooltip:Hide()
        self.HighlightTexture:Hide()
    end,
})
bind("StoryHeaderMixin.ShowTooltip",function(self)
    local t=g.QuestMapLog_GetStoryTooltip()
    local id,name,count=story()
    if not id then t:Hide(); return end
    t.Title:SetText(name)
    local w,h=t.Title:GetWidth(),t.Title:GetHeight()
    for _,line in ipairs(t.Lines) do line:Hide() end
    for _,mark in pairs(t.CheckMarks) do mark:Hide() end
    local done=progress(id,count,function(i,text,complete)
        local line=t.Lines[i]
        if not line then
            line=t:CreateFontString(nil,"ARTWORK","GameFontHighlight")
            line:SetPoint("TOP",t.Lines[i-1],"BOTTOM",0,-6)
            t.Lines[i]=line
        end
        line:SetText(complete and g.GREEN_FONT_COLOR_CODE..text..g.FONT_COLOR_CODE_CLOSE or text)
        line:SetPoint("LEFT",complete and 30 or 10,0)
        line:Show()
        if complete then
            if not t.CheckMarks[i] then
                local mark=t:CreateTexture(nil,"ARTWORK","GreenCheckMarkTemplate")
                mark:ClearAllPoints()
                mark:SetPoint("RIGHT",line,"LEFT",-4,-1)
                t.CheckMarks[i]=mark
            end
            t.CheckMarks[i]:Show()
        end
        w=math.max(w,line:GetWidth()+(complete and 20 or 0))
        h=h+line:GetHeight()+6
    end)
    t.ProgressCount:SetFormattedText(g.STORY_CHAPTERS,done,count)
    w=math.max(w,t.ProgressLabel:GetWidth(),t.ProgressCount:GetWidth())
    t:SetSize(math.max(240,w+20),h+t.ProgressLabel:GetHeight()+t.ProgressCount:GetHeight()+42)
    position(t,self,map:GetParent())
end,true)
g.Mixin(s.Contents.StoryHeader,g.StoryHeaderMixin)
s.StoryTooltip:Hide()
local story=s.StoryTooltip
for key,font in pairs({Title="GameFontHighlightMedium",ProgressLabel="GameFontNormal",
        ProgressCount="GameFontHighlightSmall",Line1="GameFontHighlight"}) do
    if not rawget(story,key) then story[key]=story:CreateFontString(nil,"ARTWORK",font) end
end
s.StoryTooltip.ProgressLabel:SetText(g.STORY_PROGRESS)
s.StoryTooltip.Lines={s.StoryTooltip.Line1}
s.StoryTooltip.CheckMarks={}

local function matches(info,query)
    local function contains(text) return text and text:lower():find(query,1,true) end
    if query=="" or contains(info.title) then return true end
    local _,logText = g.GetQuestLogQuestText(info.questLogIndex)
    if contains(logText) then return true end
    for i=1,g.GetNumQuestLeaderBoards(info.questLogIndex) do
        if contains(g.GetQuestLogLeaderBoard(i,info.questLogIndex)) then return true end
    end
end

local function objectives(b)
    if not g.GetCVarBool("showQuestObjectivesInLog") then return 4 end
    local id,index = b.questID,b.questLogIndex
    local previous,height = nil,0
    local function add(text)
        local row = s.objectiveFramePool:Acquire()
        row.questID = id
        row:SetParent(s.Contents)
        row.Text:SetText(text)
        row:SetHeight(row.Text:GetStringHeight())
        local gap = previous and 2 or 3
        row:SetPoint("TOPLEFT",previous or b.Text,"BOTTOMLEFT",0,-gap)
        row:Show()
        previous,height = row,height+row:GetHeight()+gap
    end
    if g.C_QuestLog.IsComplete(id) then
        add(g.GetQuestLogCompletionText(index) or g.QUEST_WATCH_QUEST_READY)
    else
        for i=1,g.GetNumQuestLeaderBoards(index) do
            local text,_,done = g.GetQuestLogLeaderBoard(i,index)
            if text and not done then add(text) end
        end
        local required = g.C_QuestLog.GetRequiredMoney(id)
        if required>g.GetMoney() then add(g.GetMoneyString(g.GetMoney()).." / "..g.GetMoneyString(required)) end
    end
    return height
end

local function showRow(info)
    local pool = info.isHeader and s.headerFramePool or s.titleFramePool
    local b = pool:Acquire()
    b:SetParent(s.Contents)
    b.questLogIndex = info.questLogIndex
    map:SetFrameLayoutIndex(b)
    if info.isHeader then
        b:SetText(info.title)
        b.sortKey = info.headerSortKey
    else
        local id = info.questID
        b.info,b.questID = info,id
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT")
        local title = (g.QuestUtilsOverrides.GetQuestTitlePrefix(info) or "")..info.title
        local n = g.QuestUtils_GetNumPartyMembersOnQuest(id)
        if n>0 then title="["..n.."] "..title end
        b.Text:SetText(title)
        local tag = g.QuestUtilsOverrides.GetQuestTagText(id)
        b.TagText:SetShown(tag~=nil)
        if tag then b.TagText:SetText(tag) end
        b.Text:SetPoint("RIGHT",tag and b.TagText or b.StorylineTexture,"LEFT",-4,0)
        b.Checkbox.CheckMark:SetShown(g.C_QuestLog.GetQuestWatchType(id)~=nil)
        b.TagTexture:Hide()
        b.StorylineTexture:SetShown(g.C_QuestInfoSystem.GetQuestClassification(id)==g.Enum.QuestClassification.Questline)
        b.HighlightTexture:SetShown(s.calloutQuestID==id)
        b:SetHeight(14+b.Text:GetHeight()+objectives(b))
    end
    b:Show()
end

-- QuestMapFrame.xml binds the scroll methods and edit box text changes.
map.QuestsFrame.ScrollFrame=s
local function empty(state)
    return not state.hasShownAnyHeader and s.titleFramePool:GetNumActive()==0
end
methods("QuestLogScrollFrameMixin",{
    ResizeBackground=function(self)
        local height=self.Background:GetHeight()
        local target=math.min(self:GetHeight(),height)
        self.Background:SetHeight(target)
        self.Background:SetTexCoord(0,1,0,height>0 and target/height or 1)
    end,
    UpdateBackground=function(self,state)
        local blank=empty(state)
        local searching=self.SearchBox:GetText()~=""
        self.EmptyText:SetShown(blank and not searching)
        self.NoSearchResultsText:SetShown(blank and searching)
        self.Background:SetAtlas(blank and not searching and "QuestLog-empty-quest-background" or "QuestLog-main-background",true)
        self:ResizeBackground()
    end,
})
methods("QuestLogSearchBoxMixin",{
    UpdateState=function(self,state)
        if empty(state) and self:GetText()=="" then self:Disable() else self:Enable() end
    end,
    OnTextChanged=function(self)
        g.SearchBoxTemplate_OnTextChanged(self)
        g.QuestLogQuests_Update()
    end,
    Clear=function(self) self:SetText("") end,
})
s.UpdateBackground=g.QuestLogScrollFrameMixin.UpdateBackground
s.ResizeBackground=g.QuestLogScrollFrameMixin.ResizeBackground
g.Mixin(s.SearchBox,g.QuestLogSearchBoxMixin)
-- The simulated log removes folded rows synchronously. Walk backwards when
-- changing folds so the stock search controller never loses the next index.
local folds
local function setFolds(save)
    map.ignoreQuestLogUpdate=true
    for i=g.C_QuestLog.GetNumQuestLogEntries(),1,-1 do
        local info=g.C_QuestLog.GetInfo(i)
        if info and info.isHeader then
            if save and info.isCollapsed then
                folds[info.headerSortKey]=true
                g.ExpandQuestHeader(i)
            elseif not save and folds[info.headerSortKey] then
                g.CollapseQuestHeader(i)
            end
        end
    end
    map.ignoreQuestLogUpdate=false
end
local setSearchText=s.SearchBox.SetText
s.SearchBox.SetText=function(self,text)
    setSearchText(self,text)
    local active=self:GetText()~=""
    if active and not folds then folds={}; setFolds(true) end
    self:OnTextChanged()
    if not active and folds then
        setFolds(false)
        folds=nil
        g.QuestLogQuests_Update()
    end
end
bind("QuestLogQuests_Update",function()
    for _,kind in ipairs({"title","objective","header","campaignHeader","campaignHeaderMinimal","covenantCallingsHeader"}) do
        s[kind.."FramePool"]:ReleaseAll()
    end
    map:ResetLayoutIndex()
    local query = (s.SearchBox:GetText() or ""):lower()
    local rows,header,state={},nil,{}
    local campaign=g.Enum.QuestClassification.Campaign
    for i=1,g.C_QuestLog.GetNumQuestLogEntries() do
        local info = g.C_QuestLog.GetInfo(i)
        if info then rows[#rows+1]=info end
        if not info or info.isHeader then
            header = info
            if header then header.shouldDisplay=header.questClassification==campaign and query=="" end
        elseif info.title and not info.isTask and not info.isHidden
            and (not info.isBounty or g.C_QuestLog.IsComplete(info.questID)) and matches(info,query) then
            if header then header.shouldDisplay=true end
            info.header = header
            info.shouldDisplay=not header or not header.isCollapsed
        end
    end
    local function display(campaignSection)
        for _,info in ipairs(rows) do
            if info.shouldDisplay and info.title then
                local isCampaign=info.questClassification==campaign or (info.header~=nil and info.header.questClassification==campaign)
                if campaignSection==isCampaign then
                    if info.isHeader then state.hasShownAnyHeader=true end
                    if info.isHeader and isCampaign then campaignHeader(info) else showRow(info) end
                end
            end
        end
    end
    display(true)
    showStory()
    local separator=s.Contents.Separator
    map:SetFrameLayoutIndex(separator)
    display(false)
    separator:SetShown(separator.layoutIndex>1 and map:GetLastLayoutIndex()~=separator.layoutIndex)
    s.SearchBox:UpdateState(state)
    s:UpdateBackground(state)
    g.QuestLogQuests_ShowQuestCount()
end)
