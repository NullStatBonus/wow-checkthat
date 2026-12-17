local st,installed,era=...
if not rawget(_G,"CommunitiesGuildNewsButtonMixin") then return end
local function bind(name,methods)
    local target=name and _G[name] or _G
    for k,fn in pairs(methods) do
        local path=name and name.."."..k or k
        if st.generated[path] and target[k]==st.generated[path] then
            target[k]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_guildnews.lua"
            installed[#installed+1]=path
        end
    end
end

-- Blizzard_Communities/GuildInfo.lua and GuildNews.lua.
local api={}
local function sizeLink(button)
    local label=button:GetFontString()
    button:SetHeight(label:GetHeight()+4)
    button:SetWidth(label:GetWidth()+4)
end
function api.CommunitiesGuildInfoFrame_OnLoad(f)
    sizeLink(f.EditMOTDButton)
    sizeLink(f.EditDetailsButton)
    for _,event in ipairs({"GUILD_MOTD","GUILD_ROSTER_UPDATE","GUILD_RANKS_UPDATE","PLAYER_GUILD_UPDATE","GUILD_CHALLENGE_UPDATED"}) do
        f:RegisterEvent(event)
    end
    RequestGuildChallengeInfo()
end
function api.CommunitiesGuildInfoFrame_OnEvent(f,event,text)
    if event=="GUILD_MOTD" then f.MOTDScrollFrame.MOTD:SetText(text,true)
    elseif event=="GUILD_ROSTER_UPDATE" then
        CommunitiesGuildInfoFrame_UpdatePermissions(f)
        CommunitiesGuildInfoFrame_UpdateText(f)
    elseif event=="GUILD_RANKS_UPDATE" or event=="PLAYER_GUILD_UPDATE" then
        CommunitiesGuildInfoFrame_UpdatePermissions(f)
    elseif event=="GUILD_CHALLENGE_UPDATED" then CommunitiesGuildInfoFrame_UpdateChallenges(f) end
end
function api.CommunitiesGuildInfoFrame_OnShow(f)
    C_GuildInfo.GuildRoster()
    CommunitiesGuildInfoFrame_UpdatePermissions(f)
    CommunitiesGuildInfoFrame_UpdateText(f)
    RequestGuildChallengeInfo()
end
function api.CommunitiesGuildInfoFrame_UpdatePermissions(f)
    f.EditMOTDButton:SetShown(CanEditMOTD())
    f.EditDetailsButton:SetShown(CanEditGuildInfo())
end
function api.CommunitiesGuildInfoFrame_UpdateText(f,text)
    f.MOTDScrollFrame.MOTD:SetText(C_GuildInfo.GetMOTD(),true)
    f.DetailsFrame:GetScrollChild().Details:SetText(text or C_GuildInfo.GetInfoText())
    f.DetailsFrame:SetVerticalScroll(0)
end
function api.CommunitiesGuildInfoFrame_HideChallenges(f)
    f.BG:Hide()
    f.Header1Label:SetText(GUILD_MOTD_LABEL)
    f.Header2Label:Hide()
    f.Bar1Left:Hide()
    f.HorizontalBar:Hide()
    f.Header2:Hide()
    f.EditMOTDButton:SetPoint("RIGHT",f.Header1,"RIGHT",-8,0)
    f.MOTDScrollFrame:SetPoint("TOPLEFT",f.Header1,"BOTTOMLEFT",14,-1)
end
function api.CommunitiesGuildInfoFrame_UpdateChallenges(f)
    if GetNumGuildChallenges()==0 then CommunitiesGuildInfoFrame_HideChallenges(f) return end
    for i,row in ipairs(f.Challenges) do
        local index=GUILD_CHALLENGE_ORDER[i]
        if not index then row:Hide()
        else
            local id,current,maximum=GetGuildChallengeInfo(index)
            if id then
                row.orderIndex=index
                row.label:SetText(_G["GUILD_CHALLENGE_TYPE"..id])
                row.count:SetShown(current~=maximum)
                row.check:SetShown(current==maximum)
                if current==maximum then row.label:SetTextColor(.1,1,.1)
                else
                    row.count:SetFormattedText(GUILD_CHALLENGE_PROGRESS_FORMAT,current,maximum)
                    row.label:SetTextColor(1,1,1)
                end
            end
        end
    end
end
function api.CommunitiesGuildLogFrame_OnLoad(f)
    f.Container.ScrollFrame.Child.HTMLFrame:SetSpacing("P",2)
    f:RegisterEvent("GUILD_EVENT_LOG_UPDATE")
end
function api.CommunitiesGuildLogFrame_Update(f)
    local parts={}
    local recent=era and RecentTimeDate or TimeUtil.GetRecentTimeDate
    local text
    for i=GetNumGuildEvents(),1,-1 do
        local kind,a,b,rank,year,month,day,hour=GetGuildEventInfo(i)
        a,b=a or UNKNOWN,b or UNKNOWN
        if kind=="invite" then text=format(GUILDEVENT_TYPE_INVITE,a,b)
        elseif kind=="join" then text=format(GUILDEVENT_TYPE_JOIN,a)
        elseif kind=="promote" then text=format(GUILDEVENT_TYPE_PROMOTE,a,b,rank)
        elseif kind=="demote" then text=format(GUILDEVENT_TYPE_DEMOTE,a,b,rank)
        elseif kind=="remove" then text=format(GUILDEVENT_TYPE_REMOVE,a,b)
        elseif kind=="quit" then text=format(GUILDEVENT_TYPE_QUIT,a) end
        if text then parts[#parts+1]=text..GUILD_BANK_LOG_TIME:format(recent(year,month,day,hour)).."|n" end
    end
    f.Container.ScrollFrame.Child.HTMLFrame:SetText(table.concat(parts))
end

local function loot(kind)
    return kind==NEWS_ITEM_LOOTED or kind==NEWS_ITEM_CRAFTED or kind==NEWS_ITEM_PURCHASED or kind==NEWS_LEGENDARY_LOOTED
end
bind("CommunitiesGuildNewsButtonMixin",{Init=function(self,data)
    self.newsInfo=nil
    self.icon:Hide()
    self.dash:Hide()
    self.header:Hide()
    self:Enable()
    if data.motd then GuildNewsButton_SetMOTD(self,data.motd)
    elseif data.event then CommunitiesGuildNewsButton_SetEvent(self,data.index)
    elseif data.news then GuildNewsButton_SetNews(self,data.index) end
end})
local newsEvents={"GUILD_NEWS_UPDATE","GUILD_MOTD","GUILD_ROSTER_UPDATE","CALENDAR_UPDATE_GUILD_EVENTS"}
-- GuildNews.xml declares inline scripts on CommunitiesGuildNewsButtonTemplate.
local function enterRow(b)
    if not b.isEvent then CommunitiesGuildNewsButton_OnEnter(b) end
end
local function clickRow(b,button)
    if b.isEvent then CommunitiesGuildEventButton_OnClick(b,button)
    else CommunitiesGuildNewsButton_OnClick(b,button) end
end
local function leaveRow(b)
    if not b.isEvent then CommunitiesGuildNewsButton_OnLeave(b) end
end
local function initRow(b,data)
    if not b:GetScript("OnClick") then
        b:RegisterForClicks("LeftButtonUp","RightButtonUp")
        b:SetScript("OnEnter",enterRow)
        b:SetScript("OnClick",clickRow)
        b:SetScript("OnLeave",leaveRow)
    end
    b:Init(data)
end
function api.CommunitiesGuildNewsFrame_OnLoad(f)
    sizeLink(f.SetFiltersButton)
    local view=CreateScrollBoxListLinearView()
    view:SetElementInitializer("CommunitiesGuildNewsButtonTemplate",initRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(f.ScrollBox,f.ScrollBar,view)
    GUILD_EVENT_TEXTURES[Enum.CalendarEventType.PvP]="Interface\\Calendar\\UI-Calendar-Event-PVP0"..(GetGuildFactionGroup()==0 and "1" or "2")
end
function api.CommunitiesGuildNewsFrame_OnShow(f)
    for _,event in ipairs(newsEvents) do f:RegisterEvent(event) end
    C_Calendar.OpenCalendar()
    QueryGuildNews()
    GuildNewsSort(0)
end
function api.CommunitiesGuildNewsFrame_OnHide(f)
    for _,event in ipairs(newsEvents) do f:UnregisterEvent(event) end
end
function api.CommunitiesGuildNewsFrame_OnEvent(f) CommunitiesGuildNews_Update(f) end
function api.CommunitiesGuildNews_Update(f)
    local replace=CanReplaceGuildMaster()
    f.GMImpeachButton:SetShown(replace)
    f.ScrollBox:SetPoint("TOPLEFT",replace and f.GMImpeachButton or f.Header,"BOTTOMLEFT",0,0)
    f.ScrollBox:SetHeight(replace and 290 or 306)
    local data=CreateDataProvider()
    local motd=C_GuildInfo.GetMOTD()
    if motd~="" then data:Insert({motd=motd}) end
    for i=1,math.min(7,C_Calendar.GetNumGuildEvents()) do data:Insert({index=i,event=true}) end
    for i=1,GetNumGuildNews() do data:Insert({index=i,news=true}) end
    f.ScrollBox:SetDataProvider(data,ScrollBoxConstants.RetainScrollPosition)
    if f.activeButton then CommunitiesGuildNewsButton_OnEnter(f.activeButton) end
    -- Both client sources test these globals rather than the provider size.
    f.NoNews:SetShown(numNews==0 and haveMOTD==0 and numEvents==0)
end
function api.CommunitiesGuildNewsButton_SetEvent(b,index)
    local today=date("*t")
    local event=C_Calendar.GetGuildEventInfo(index)
    local day,month=event.monthDay,event.month
    local clock=GameTime_GetFormattedTime(event.hour,event.minute,true)
    local label
    if day==today.day and month==today.month then
        label=NORMAL_FONT_COLOR_CODE..GUILD_EVENT_TODAY..FONT_COLOR_CODE_CLOSE
    else
        local year=today.year+(month<today.month and 1 or 0)
        local eventTime=time{year=year,month=month,day=day}
        local weekday=CALENDAR_WEEKDAY_NAMES[event.weekday]
        label=eventTime-time()<6*24*60*60 and weekday or string.format(GUILD_NEWS_DATE,weekday,day,month)
    end
    GuildNewsButton_SetText(b,HIGHLIGHT_FONT_COLOR,GUILD_EVENT_FORMAT,label,clock,event.title)
    b.text:SetPoint("LEFT",24,0)
    GuildNewsButton_SetIcon(b,event.texture)
    b.index,b.newsType,b.isEvent=index,NEWS_GUILD_EVENT,true
end
local function achievementTooltip(b)
    local _,name,_,_,_,_,_,description=GetAchievementInfo(b.id)
    CommunitiesGuildNewsButton_AnchorTooltip(b)
    GameTooltip:SetText(ACHIEVEMENT_COLOR_CODE..name..FONT_COLOR_CODE_CLOSE)
    GameTooltip:AddLine(description,1,1,1,true)
    local first,left=true,nil
    for i=1,GetAchievementNumCriteria(b.id) do
        local text,_,_,_,_,_,flags=GetAchievementCriteriaInfo(b.id,i)
        if bit.band(flags,EVALUATION_TREE_FLAG_PROGRESS_BAR)~=EVALUATION_TREE_FLAG_PROGRESS_BAR then
            if left then
                if first then GameTooltip:AddLine(" ") first=false end
                GameTooltip:AddDoubleLine(left,text,.8,.8,.8,.8,.8,.8)
                left=nil
            else left=text end
        end
    end
    if left then
        if first then GameTooltip:AddLine(" ") end
        GameTooltip:AddLine(left,.8,.8,.8)
    end
    GameTooltip:Show()
end
function api.CommunitiesGuildNewsButton_OnEnter(b)
    local info=b.newsInfo
    if not info then return end
    local model=b:GetParent():GetParent():GetParent().BossModel
    b.activeButton=b
    model:Hide()
    GameTooltip:Hide()
    b.UpdateTooltip=nil
    local kind=b.newsType
    if loot(kind) then
        CommunitiesGuildNewsButton_AnchorTooltip(b)
        GameTooltip:SetHyperlink(info.whatText)
        b.UpdateTooltip=CommunitiesGuildNewsButton_OnEnter
    elseif kind==NEWS_PLAYER_ACHIEVEMENT or kind==NEWS_GUILD_ACHIEVEMENT then achievementTooltip(b)
    elseif kind==NEWS_DUNGEON_ENCOUNTER then
        local zone=GetRealZoneText(info.data[1])
        if info.data[2] and info.data[2]>0 then
            model:Show()
            model:SetDisplayInfo(info.data[2])
            model.BossName:SetText(info.whatText)
            model.TextFrame.BossLocationText:SetText(zone)
        else
            CommunitiesGuildNewsButton_AnchorTooltip(b)
            GameTooltip:SetText(info.whatText)
            GameTooltip:AddLine(zone,1,1,1)
            GameTooltip:Show()
        end
    elseif kind==NEWS_MOTD and b.text:IsTruncated() then
        CommunitiesGuildNewsButton_AnchorTooltip(b)
        GameTooltip:SetText(GUILD_MOTD_LABEL)
        GameTooltip:AddLine(C_GuildInfo.GetMOTD(),1,1,1,true)
        GameTooltip:Show()
    end
end
function api.CommunitiesGuildNewsButton_AnchorTooltip(b) GameTooltip:SetOwner(b,"ANCHOR_RIGHT") end
function api.CommunitiesGuildNewsButton_OnLeave(b)
    b.activeButton=nil
    GameTooltip:Hide()
    b:GetParent():GetParent():GetParent().BossModel:Hide()
end
function api.CommunitiesGuildEventButton_OnClick(b,button)
    if button~="LeftButton" or not era and (Kiosk.IsEnabled() or DISALLOW_FRAME_TOGGLING) then return end
    if not CalendarFrame then ToggleCalendar() end
    CalendarFrame_OpenToGuildEventIndex(b.index)
end
function api.CommunitiesGuildNewsButton_OnClick(b,button)
    if button~="RightButton" or not b.newsInfo then return end
    local kind=b.newsInfo.newsType
    if kind==NEWS_DUNGEON_ENCOUNTER or kind==NEWS_GUILD_LEVEL or kind==NEWS_GUILD_CREATE and not CanEditMOTD() then return end
    MenuUtil.CreateContextMenu(b,function(_,root)
        root:SetTag("MENU_GUILD_NEWS")
        root:CreateTitle(kind==NEWS_GUILD_CREATE and GUILD_CREATION or b.newsInfo.whatText)
        if kind==NEWS_PLAYER_ACHIEVEMENT or kind==NEWS_GUILD_ACHIEVEMENT then
            root:CreateButton(GUILD_NEWS_VIEW_ACHIEVEMENT,function()
                if era then OpenAchievementFrameToAchievement(b.newsInfo.newsDataID)
                else ShowAchievementFrameForAchievement(b.newsInfo.newsDataID) end
            end)
        elseif loot(kind) then
            root:CreateButton(GUILD_NEWS_VIEW_ACHIEVEMENT,function() ChatFrameUtil.LinkItem(b.newsInfo.newsDataID,b.newsInfo.whatText) end)
        end
        if CanEditMOTD() then
            local sticky=b.newsInfo.isSticky
            root:CreateButton(sticky and GUILD_NEWS_REMOVE_STICKY or GUILD_NEWS_MAKE_STICKY,function()
                GuildNewsSetSticky(b.index,sticky and 0 or 1)
            end)
        end
    end)
end
function api.CommunitiesGuildNewsFiltersFrame_OnLoad(f)
    for _,b in ipairs(f.GuildNewsFilterButtons) do b.Text:SetText(_G["GUILD_NEWS_FILTER"..b:GetID()]) end
end
function api.CommunitiesGuildNewsFiltersFrame_OnShow(f)
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    local filters={GetGuildNewsFilters()}
    for _,b in ipairs(f.GuildNewsFilterButtons) do b:SetChecked(not not filters[b:GetID()]) end
    CommunitiesGuildNewsFiltersFrame_HideInvalidFilters(f)
end
function api.CommunitiesGuildNewsFilter_OnClick(b)
    local on=b:GetChecked()
    PlaySound(on and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
    SetGuildNewsFilter(b:GetID(),on and 1 or 0)
end
function api.CommunitiesGuildNewsFiltersFrame_HideInvalidFilters(f)
    if era then
        if not C_AchievementInfo.AreGuildAchievementsEnabled() then f.GuildAchievement:Hide() end
        if not CanShowAchievementUI() then f.Achievement:Hide() end
        if not C_GuildInfo.IsEncounterGuildNewsEnabled() then f.DungeonEncounter:Hide() end
        return
    end
    local visible=0
    for _,b in ipairs(f.GuildNewsFilterButtons) do
        local show=true
        if b==f.GuildAchievement then show=C_AchievementInfo.AreGuildAchievementsEnabled()
        elseif b==f.Achievement then show=CanShowAchievementUI()
        elseif b==f.DungeonEncounter then show=C_GuildInfo.IsEncounterGuildNewsEnabled() end
        b:SetShown(show)
        if b:IsShown() then visible=visible+1 end
    end
    f:SetHeight(62+visible*f.GuildNewsFilterButtons[1]:GetHeight())
end
bind(nil,api)

-- GuildInfo.xml and GuildNews.xml. ScrollChild definitions and the named
-- filter and log panels are absent from the template snapshot.
local function setupInfo(info)
    local motd=CreateFrame("SimpleHTML",nil,info.MOTDScrollFrame)
    motd:SetSize(246,46)
    motd:SetScript("OnHyperlinkClick",function(self,link,text,button) SetItemRef(link,text,button,self) end)
    info.MOTDScrollFrame.MOTD=motd
    info.MOTDScrollFrame:SetScrollChild(motd)
    local child=CreateFrame("Frame",nil,info.DetailsFrame)
    child:SetSize(246,60)
    child.Details=child:CreateFontString(nil,"ARTWORK","GameFontNormalSmall")
    child.Details:SetWidth(246)
    child.Details:SetPoint("TOPLEFT",0,-4)
    info.DetailsFrame:SetScrollChild(child)
end
local function setupFilters(f)
    f:Hide()
    f:SetSize(264,230)
    f.GuildNewsFilterButtons={}
    for i,key in ipairs({"GuildAchievement","Achievement","DungeonEncounter","EpicItemLooted",
        "EpicItemPurchased","EpicItemCrafted","LegendaryItemLooted"}) do
        local checkbox=CreateFrame("CheckButton",nil,f,"CommunitiesGuildNewsCheckButtonTemplate")
        checkbox:SetID(i==7 and 9 or i)
        checkbox:SetScript("OnClick",CommunitiesGuildNewsFilter_OnClick)
        f[key],f.GuildNewsFilterButtons[i]=checkbox,checkbox
    end
    CommunitiesGuildNewsFiltersFrame_OnLoad(f)
    f:SetScript("OnShow",CommunitiesGuildNewsFiltersFrame_OnShow)
    f:SetScript("OnHide",function() PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF) end)
end
local function setupLog(f)
    f:Hide()
    local scroll=CreateFrame("ScrollFrame",nil,f.Container,"ScrollFrameTemplate")
    f.Container.ScrollFrame=scroll
    local child=CreateFrame("Frame",nil,scroll)
    child:SetSize(10,10)
    child.HTMLFrame=CreateFrame("SimpleHTML",nil,child)
    child.HTMLFrame:SetSize(304,10)
    child.HTMLFrame:SetPoint("TOPLEFT",0,-4)
    scroll.Child=child
    scroll:SetScrollChild(child)
    CommunitiesGuildLogFrame_OnLoad(f)
    f:SetScript("OnEvent",CommunitiesGuildLogFrame_Update)
    f:SetScript("OnShow",function()
        QueryGuildEventLog()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    end)
    f:SetScript("OnHide",function() PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF) end)
end
function st.setupGuildNews(parent)
    local details=parent.GuildDetailsFrame
    details:Hide()
    st.applyTemplate(details,"GuildDetailsFrameTemplate")
    details:SetPoint("TOPLEFT",parent.CommunitiesList,"TOPRIGHT",24,-40)
    details:SetPoint("BOTTOMRIGHT",parent,"BOTTOMRIGHT",-12,30)
    setupInfo(details.Info)
    if CommunitiesGuildNewsFrame_OnLoad~=api.CommunitiesGuildNewsFrame_OnLoad then
        details.News.ScrollBox:GetView():SetElementInitializer("CommunitiesGuildNewsButtonTemplate",initRow)
    end
    setupFilters(CommunitiesGuildNewsFiltersFrame)
    setupLog(CommunitiesGuildLogFrame)
    parent.GuildLogButton:SetScript("OnClick",function() parent:ToggleSubPanel(CommunitiesGuildLogFrame) end)
    details.News.SetFiltersButton:SetScript("OnClick",function() parent:ToggleSubPanel(CommunitiesGuildNewsFiltersFrame) end)
    -- The harness does not propagate a parent's visibility to its children.
    local function show()
        if not details.News:IsEventRegistered("GUILD_NEWS_UPDATE") then
            CommunitiesGuildInfoFrame_OnShow(details.Info)
            CommunitiesGuildNewsFrame_OnShow(details.News)
        end
    end
    local function hide()
        if details.News:IsEventRegistered("GUILD_NEWS_UPDATE") then CommunitiesGuildNewsFrame_OnHide(details.News) end
    end
    details:SetScript("OnShow",show)
    details:SetScript("OnHide",hide)
    parent:HookScript("OnShow",function() if details:IsShown() then show() end end)
    parent:HookScript("OnHide",hide)
end
