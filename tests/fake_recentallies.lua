-- Forever Blizzard_RecentAlliesUtil.lua and Blizzard_RecentAlliesTemplates.lua.
local st,installed,era=...
if era or not rawget(_G,"RecentAlliesUtil") then return end
local function bind(name,methods)
    local target=rawget(_G,name)
    if not target then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_recentallies.lua"
            installed[#installed+1]=path
        end
    end
end

-- Blizzard_SocialUIShared/SocialUISystemMixin.lua
local system={}
function system:GetSocialUI() return SocialUIFrame end
function system:TriggerSocialUIEvent(event,...)
    local ui=self:GetSocialUI()
    if ui then ui:TriggerEvent(event,...) end
end
function system:SocialUIRequestToggleSideWindow(id)
    local ui=self:GetSocialUI()
    if not ui then return end
    local event=SocialUIFrameMixin.Event
    ui:TriggerEvent(ui:GetActiveSideWindowType()==id and event.SideWindowHideRequested or event.SideWindowShowRequested,id)
end
function system:SocialUIRequestHideSideWindow(id)
    self:TriggerSocialUIEvent(SocialUIFrameMixin.Event.SideWindowHideRequested,id)
end
bind("SocialUISystemMixin",system)
bind("RecentAlliesSocialViewMixin",system)

local util={}
local categories={"Professions","PvP","Raiding","Dungeons","Delves","Questing"}
local filters=Enum.RecentAlliesInteractionCategoryFilter
function util.GetLabelForInteractionCategoryFilter(id)
    for _,name in ipairs(categories) do
        if filters[name]==id then
            return _G["SOCIAL_UI_BATTLE_NET_FRIEND_TAG_LABEL_"..(name=="Delves" and "DELVE" or name:upper())] or ""
        end
    end
    return ""
end
function util.GetSupportedInteractionCategoryFiltersForCurrentGameType()
    local result={}
    for _,name in ipairs(categories) do
        local id=filters[name]
        if C_RecentAllies.IsInteractionCategoryFilterSupportedForCurrentGameType(id) then result[#result+1]=id end
    end
    return result
end
function util.GetBestDisplayNameForCharacter(c) return RegionalUniqueNamesEnabled() and c.fullName or c.name end
local formatter
function util.GetFormattedTime(time)
    if not time then return "" end
    if not formatter then
        formatter=CreateFromMixins(SecondsFormatterMixin)
        formatter:Init(SECONDS_PER_HOUR,SecondsFormatter.Abbreviation.None)
    end
    formatter:SetMinInterval(time<SECONDS_PER_DAY and SecondsFormatter.Interval.Hours or SecondsFormatter.Interval.Days)
    return formatter:Format(time)
end
local function itemLabel(id)
    local item=Item:CreateFromItemID(id)
    if not item or not item:GetItemName() then return "" end
    local quality=item:GetItemQualityColor()
    return (quality and quality.color or HIGHLIGHT_FONT_COLOR):WrapTextInColorCode(item:GetItemName())
end
local types=Enum.RolodexType
local interactions={}
for name,id in pairs(types) do interactions[id]=name end
function util.GenerateContextStringForInteraction(event)
    local kind,context=interactions[event.type],event.contextData
    if not kind then return "" end
    local label=context.locationName
    if kind:find("OrderFilled",1,true) then
        label=context.itemID and itemLabel(context.itemID)
    elseif event.type==types.KillRaidBoss or event.type==types.KillLfrBoss then
        if not label or not context.activityDifficultyID then return event.description end
        local difficulty=DifficultyUtil.GetDifficultyName(context.activityDifficultyID)
        if difficulty then label=RECENT_ALLY_RAID_NAME_STRING_FORMAT:format(label,difficulty) end
    elseif event.type==types.CompleteDelve or event.type==types.CompleteDungeon then
        local level=context.activityDifficultyLevel
        if not label or not level then return event.description end
        if event.type==types.CompleteDelve then
            label=RECENT_ALLY_DELVE_NAME_STRING_FORMAT:format(label,RECENT_ALLY_DELVE_TIER_LABEL:format(level))
        else
            label=RECENT_ALLY_MYTHIC_PLUS_DUNGEON_NAME_STRING_FORMAT:format(label,CHALLENGE_MODE_ITEM_POWER_LEVEL:format(level))
        end
    end
    return label and RECENT_ALLY_TOOLTIP_INTERACTION_WITH_CONTEXT_FORMAT:format(event.description,label) or event.description
end
function util.GetBestSocialUIPresenceTypeForStateData(state)
    local p=Enum.SocialUIPresenceType
    if not state.isOnline then return p.Offline end
    if state.isAFK then return p.Away end
    return state.isDND and p.Busy or p.Online
end
bind("RecentAlliesUtil",util)

local list,view={},{}
local events={"RECENT_ALLIES_CACHE_UPDATE"}
local function connect(self,scroll,...)
    ScrollUtil.InitScrollBoxListWithScrollBar(self.ScrollBox,self.ScrollBar,scroll)
    self.selectionBehavior=ScrollUtil.AddSelectionBehavior(self.ScrollBox,...)
    self.selectionBehavior:RegisterCallback(SelectionBehaviorMixin.Event.OnSelectionChanged,function(_,data,selected)
        local button=self.ScrollBox:FindFrame(data)
        if button then button:SetSelected(selected) end
    end,self)
end
local function entryInitializer(self,card)
    return function(button,data)
        button:Initialize(data)
        button:SetScript("OnClick",function(clicked,key)
            if card or key=="LeftButton" then PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) end
            if key=="LeftButton" then self.selectionBehavior:ToggleSelect(clicked)
            elseif key=="RightButton" then clicked:OpenMenu() end
        end)
    end
end
function list:OnLoad() self:InitializeScrollBox() end
function list:InitializeScrollBox()
    local scroll=CreateScrollBoxListLinearView(0,0,0,0,1)
    local initialize=entryInitializer(self,false)
    scroll:SetElementFactory(function(factory,data)
        if data.isDivider then factory("RecentAlliesDividerTemplate")
        else factory("RecentAlliesEntryTemplate",initialize) end
    end)
    connect(self,scroll,SelectionBehaviorFlags.Intrusive)
end
function list:OnShow()
    FrameUtil.RegisterFrameForEvents(self,events)
    C_RecentAllies.TryRequestRecentAlliesData()
    self:Refresh(ScrollBoxConstants.DiscardScrollPosition)
end
function list:OnHide() FrameUtil.UnregisterFrameForEvents(self,events) end
function list:SelectFirstRecentAlly() self.selectionBehavior:SelectFirstElementData() end
function list:OnEvent(event)
    if event=="RECENT_ALLIES_CACHE_UPDATE" then self:Refresh(ScrollBoxConstants.RetainScrollPosition) end
end
function list:Refresh(retain)
    local ready=C_RecentAllies.IsRecentAllyDataReady()
    self:SetLoadingSpinnerShown(not ready)
    if not ready then return end
    self.ScrollBox:SetDataProvider(self:BuildRecentAlliesDataProvider(),retain)
    if not retain then self:SelectFirstRecentAlly() end
end
function list:BuildRecentAlliesDataProvider()
    local data=CreateDataProvider(C_RecentAllies.GetRecentAllies())
    local first=data:FindIndexByPredicate(function(row) return not row.stateData.pinExpirationDate end)
    if first and first>1 then data:InsertAtIndex({isDivider=true},first) end
    return data
end
function list:SetLoadingSpinnerShown(shown)
    self.LoadingSpinner:SetShown(shown)
    self.ScrollBox:SetShown(not shown)
    self.ScrollBar:SetShown(not shown)
end
bind("RecentAlliesListMixin",list)

for _,method in ipairs({"RegisterTemplateForExtentPreview","CalculateTemplateExtent","ClearTemplateExtentCache",
        "GetTemplateExtent","RegisterScrollableTemplatesForExtentPreview"}) do
    view[method]=function(...) return SocialUIScrollableElementExtentPreviewerMixin[method](...) end
end
function view:OnLoad()
    self:RegisterEvent("RECENT_ALLIES_SYSTEM_STATUS_UPDATED")
    SocialUIScrollableElementExtentPreviewerMixin.OnLoad(self)
    self:InitializeActionButton()
    self:InitializeScrollBox()
    self:InitializeFilterBar()
end
function view:InitializeActionButton()
    Mixin(self.ActionButton,SocialUIAddFriendButtonMixin)
    self.ActionButton:SetText(SOCIAL_UI_RECENT_ALLIES_ADD_FRIEND_BUTTON_LABEL)
end
function view:InitializeFilterBar()
    self.FilterBar.SearchBar.OnSearchTextChanged=function() self:RefreshSearchResults() end
    self.FilterBar.SearchFilterDropdown.GenerateFilterMenu=function(_,root) self:GenerateSearchFilterMenu(root) end
end
local statusOptions={
    {label=SOCIAL_UI_PRESENCE_TYPE_LABEL_ONLINE,searchInfo={isOnline=true}},
    {label=SOCIAL_UI_PRESENCE_TYPE_LABEL_AWAY,searchInfo={isAFK=true}},
    {label=SOCIAL_UI_PRESENCE_TYPE_LABEL_BUSY,searchInfo={isDND=true}},
    {label=SOCIAL_UI_PRESENCE_TYPE_LABEL_OFFLINE,searchInfo={isOffline=true}},
}
local categoryOptions={}
for _,id in ipairs(RecentAlliesUtil.GetSupportedInteractionCategoryFiltersForCurrentGameType() or {}) do
    categoryOptions[#categoryOptions+1]={label=RecentAlliesUtil.GetLabelForInteractionCategoryFilter(id),searchInfo={interactionCategoryFilters={id}}}
end
function view:GenerateSearchFilterMenu(root)
    self.selectedSearchFilterOptions=self.selectedSearchFilterOptions or {}
    local options=self.selectedSearchFilterOptions
    local function selected(option) return options[option]==true end
    local function toggle(option) options[option]=not options[option]; self:RefreshSearchResults() end
    local function submenu(title,items)
        local menu=root:CreateButton(title)
        menu:AddInitializer(SocialUIUtil.InitializeUserScaledDropdownButton)
        for _,item in ipairs(items) do
            menu:CreateCheckbox(item.label,selected,toggle,item):AddInitializer(SocialUIUtil.InitializeUserScaledDropdownButton)
        end
    end
    submenu(SOCIAL_FILTER_DROPDOWN_STATUS,statusOptions)
    if #categoryOptions>0 then submenu(RECENT_ALLIES_CATEGORIES_FILTER_LABEL,categoryOptions) end
end
function view:BuildActiveSearchInfo()
    local info={searchText=self.FilterBar.SearchBar:GetText() or "",isOnline=false,isAFK=false,isDND=false,isOffline=false,interactionCategoryFilters={}}
    for option,checked in pairs(self.selectedSearchFilterOptions or {}) do
        if checked then
            local search=option.searchInfo
            if search.interactionCategoryFilters then
                for _,id in ipairs(search.interactionCategoryFilters) do table.insert(info.interactionCategoryFilters,id) end
            else
                for key,v in pairs(search) do info[key]=info[key] or v end
            end
        end
    end
    return info
end
function view:RefreshSearchResults()
    self.ScrollBox:SetDataProvider(self:GenerateDataProvider(),ScrollBoxConstants.RetainScrollPosition)
end
function view:InitializeScrollBox()
    local header,card,space="SocialUIScrollableHeaderTemplate","RecentAlliesSocialCardTemplate","SocialUIScrollableSpacerTemplate"
    self:RegisterScrollableTemplatesForExtentPreview({header,{template=card,baseHeightCalculator=RecentAlliesSocialCardMixin.GetActiveBaseHeight},space})
    local scroll=CreateScrollBoxListTreeListView(0,10,10,10,7,3)
    local initCard=entryInitializer(self,true)
    local function initHeader(button,node)
        button:Initialize(node)
        button:SetScript("OnClick",function(clicked)
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            node:ToggleCollapsed()
            clicked:UpdateCollapsedState(node:IsCollapsed())
        end)
    end
    local function template(node)
        local data=node:GetData()
        if data.isSpacer then return space,nil end
        if data.headerText~=nil then return header,initHeader end
        return card,initCard
    end
    scroll:SetElementFactory(function(factory,node) factory(template(node)) end)
    scroll:SetElementExtentCalculator(function(_,node) return self:GetTemplateExtent((template(node))) end)
    connect(self,scroll,SelectionBehaviorFlags.Deselectable,SelectionBehaviorFlags.Intrusive)
end
function view:OnShow()
    FrameUtil.RegisterFrameForEvents(self,events)
    EventRegistry:RegisterCallback("TextSizeManager.OnTextScaleUpdated",self.OnRecentAlliesTextScaleUpdated,self)
    self:ClearTemplateExtentCache()
    C_RecentAllies.TryRequestRecentAlliesData()
    self:Refresh(ScrollBoxConstants.DiscardScrollPosition)
end
function view:OnHide()
    FrameUtil.UnregisterFrameForEvents(self,events)
    EventRegistry:UnregisterCallback("TextSizeManager.OnTextScaleUpdated",self)
end
function view:OnEvent(event)
    if event=="RECENT_ALLIES_SYSTEM_STATUS_UPDATED" then self:TriggerSocialUIEvent(SocialUIFrameMixin.Event.FeatureAvailabilityChanged)
    else list.OnEvent(self,event) end
end
function view:OnRecentAlliesTextScaleUpdated() self:Refresh(ScrollBoxConstants.RetainScrollPosition) end
function view:Refresh(retain)
    self:RefreshActionButtonEnabledState()
    local ready=C_RecentAllies.IsRecentAllyDataReady()
    self:SetLoadingSpinnerShown(not ready)
    if ready then
        self:ClearTemplateExtentCache()
        self.ScrollBox:SetDataProvider(self:GenerateDataProvider(),retain)
    end
end
function view:GenerateDataProvider()
    local tree=CreateTreeDataProvider()
    local groups={{},{},{}}
    for _,ally in ipairs(C_RecentAllies.SearchRecentAllies(self:BuildActiveSearchInfo())) do
        local state=ally.stateData
        local group=state.pinExpirationDate~=nil and (state.isConvertedLegacyFriend and 1 or 2) or 3
        table.insert(groups[group],ally)
    end
    local first=true
    local headers={SOCIAL_UI_RECENT_ALLIES_VIEW_HEADER_LEGACY_FRIENDS,SOCIAL_UI_RECENT_ALLIES_VIEW_HEADER_PINNED,SOCIAL_UI_RECENT_ALLIES_VIEW_HEADER_UNPINNED}
    for i,allies in ipairs(groups) do
        if #allies>0 then
            if not first then tree:Insert({isSpacer=true}) end
            first=false
            local parent=tree:Insert({})
            parent:Insert({isSpacer=true})
            local online=0
            for _,ally in ipairs(allies) do
                if ally.stateData.isOnline then online=online+1 end
                parent:Insert(ally)
            end
            parent:GetData().headerText=headers[i]:format(online,#allies)
        end
    end
    return tree
end
bind("RecentAlliesSocialViewMixin",view)

local function enter(self) self:ShowTooltip() end
local function leave(self) self:HideTooltip() end
local function hide() GetAppropriateTooltip():Hide() end
local function hideEntry() GameTooltip:Hide() end
local function partyTooltip(self,tip)
    tip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip_AddHighlightLine(tip,RECENT_ALLIES_PARTY_BUTTON_TOOLTIP)
    if not self:IsEnabled() then GameTooltip_AddErrorLine(tip,self:GetBestDisabledTooltip()) end
    tip:Show()
end
local function disabled() return RECENT_ALLIES_PARTY_BUTTON_OFFLINE_TOOLTIP end
bind("RecentAlliesEntryPartyButtonMixin",{OnEnter=enter,OnLeave=hideEntry,GetBestDisabledTooltip=disabled,
    ShowTooltip=function(self) partyTooltip(self,GameTooltip) end})
bind("RecentAlliesSocialCardPartyButtonMixin",{GetBestDisabledTooltip=disabled,
    ShowTooltip=function(self) partyTooltip(self,GetAppropriateTooltip()) end,
    RefreshIcon=function(self)
        self.ActionIcon:SetAtlas(self:IsEnabled() and "friends-icon-friendsAvailable" or "friends-icon-friendsAvailable-dis",TextureKitConstants.UseAtlasSize)
    end})

local function expiring(date)
    return date and (date-GetServerTime())/SECONDS_PER_DAY<=Constants.RecentAlliesConsts.PIN_EXPIRATION_WARNING_DAYS
end
local function pinTooltip(self,tip,card)
    tip:SetOwner(self,"ANCHOR_RIGHT")
    if expiring(self.pinExpirationDate) then
        local time=RecentAlliesUtil.GetFormattedTime(math.max(self.pinExpirationDate-GetServerTime(),1))
        if card then GameTooltip_AddHighlightLine(tip,RECENT_ALLY_PIN_EXPIRING_TOOLTIP:format(time),false)
        else GameTooltip_AddHighlightLine(tip,RECENT_ALLY_PIN_EXPIRING_TOOLTIP:format(time,false)) end
    else GameTooltip_AddHighlightLine(tip,RECENT_ALLY_PIN_TOOLTIP,false) end
    tip:Show()
end
bind("RecentAlliesEntryPinDisplayMixin",{
    Init=function(self,state) self.pinExpirationDate=state.pinExpirationDate; self:RefreshPinExpirationIcon() end,
    RefreshPinExpirationIcon=function(self)
        self.Icon:SetAtlas(expiring(self.pinExpirationDate) and "friendslist-recentallies-pin" or "friendslist-recentallies-pin-yellow",TextureKitConstants.IgnoreAtlasSize)
    end,
    OnEnter=function(self) pinTooltip(self,GameTooltip,false) end,OnLeave=hideEntry,
})
bind("RecentAlliesSocialCardPinDisplayMixin",{
    Initialize=function(self,state)
        self.pinExpirationDate,self.isOnline=state.pinExpirationDate,state.isOnline
        self:RefreshIconAndVisibility()
    end,
    RefreshIconAndVisibility=function(self)
        local icon=self.isOnline and (expiring(self.pinExpirationDate) and "friendslist-recentallies-pin" or "friends-icon-pinned") or "friends-icon-pinned-dis"
        self.Icon:SetAtlas(icon,TextureKitConstants.IgnoreAtlasSize)
        self:SetShown(self.pinExpirationDate~=nil)
    end,
    OnEnter=enter,OnLeave=leave,HideTooltip=hide,ShowTooltip=function(self) pinTooltip(self,GetAppropriateTooltip(),true) end,
})
bind("RecentAlliesSocialCardFriendRequestSentDisplayMixin",{
    Initialize=function(self,state) self:SetShown(state.friendRequestSentThisSession) end,
    OnEnter=enter,OnLeave=leave,HideTooltip=hide,
    ShowTooltip=function(self)
        local tip=GetAppropriateTooltip()
        tip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip_AddHighlightLine(tip,SOCIAL_UI_RECENT_ALLIES_FRIEND_REQUEST_SENT_TOOLTIP)
        tip:Show()
    end,
})
local stateDisplay={}
function stateDisplay:Initialize(state)
    self.PinDisplay:Initialize(state)
    self.FriendRequestSentDisplay:Initialize(state)
    self:LayoutContent()
end
function stateDisplay:LayoutContent()
    local pin,sent=self.PinDisplay,self.FriendRequestSentDisplay
    local p,s=pin:IsShown(),sent:IsShown()
    self:SetShown(p or s)
    if not (p or s) then self:SetDesiredWidth(0); return end
    pin:ClearAllPoints()
    sent:ClearAllPoints()
    if p then pin:SetPoint("LEFT") end
    if s then
        if p then sent:SetPoint("LEFT",pin,"RIGHT",3,0) else sent:SetPoint("LEFT") end
    end
    self:SetDesiredWidth((p and pin.baseWidth or 0)+(s and sent.baseWidth or 0)+(p and s and 3 or 0))
end
bind("RecentAlliesCardStateDisplayMixin",stateDisplay)

-- Entry rows and social cards share interaction and invite dispatch.
local shared={OnEnter=enter}
function shared:OnLoad()
    self.PartyButton:SetScript("OnClick",function()
        local character=self.elementData and self.elementData.characterData
        if character and character.fullName then C_PartyInfo.InviteUnit(character.fullName) end
    end)
end
function shared:SetSelected(selected) self:SetHighlightLocked(selected) end
function shared:HasInteractions() return #self.elementData.interactionData.interactions>0 end
function shared:GetMostRecentInteraction()
    if self:HasInteractions() then return self.elementData.interactionData.interactions[1] end
end
local function convert(self,event,card)
    if not card and not event then return "" end
    if event.contextData and event.contextData.itemID then
        local item=Item:CreateFromItemID(event.contextData.itemID)
        if item and not item:IsItemDataCached() then
            item:ContinueOnItemLoad(function() self:ShowTooltip() end)
            if card then return "" end
            return
        end
    end
    return RecentAlliesUtil.GenerateContextStringForInteraction(event)
end
local function openMenu(self,card)
    local data=self.elementData
    local info={recentAllyData=data,name=data.characterData.fullName,guid=data.characterData.guid,
        isOffline=not data.stateData.isOnline,ownerFrame=self}
    if card then
        info.menuMainTitlePreInitializer=SocialUIUtil.InitializeUserScaledDropdownMainTitle
        info.menuSubtitlePreInitializer=SocialUIUtil.InitializeUserScaledDropdownTitle
        info.menuElementPreInitializer=SocialUIUtil.InitializeUserScaledDropdownButton
        info.hasMainTitleDivider=true
    end
    UnitPopup_OpenMenu(info.isOffline and "RECENT_ALLY_OFFLINE" or "RECENT_ALLY",info)
end
local function buildTooltip(self,tip)
    self:AddCharacterDataToTooltip(tip)
    self:AddStateDataToTooltip(tip)
    self:AddInteractionDataToTooltip(tip)
end
local function interactions(self,tip,card)
    local event=self:GetMostRecentInteraction()
    if not event then return end
    local online=not card or self.elementData.stateData.isOnline
    local l=online and NORMAL_FONT_COLOR or FRIENDS_GRAY_COLOR
    local r=online and DISABLED_FONT_COLOR or FRIENDS_GRAY_COLOR
    local elapsed=RecentAlliesUtil.GetFormattedTime(GetServerTime()-event.timestamp)
    tip:AddDoubleLine(RECENT_ALLY_RECENT_ACTIVITIES_LABEL,RECENT_ALLY_INTERACTION_TIME_FORMAT:format(elapsed),l.r,l.g,l.b,r.r,r.g,r.b)
    if card then GameTooltip_AddColoredLine(tip,self:ConvertInteractionToTooltipString(event),online and HIGHLIGHT_FONT_COLOR or FRIENDS_GRAY_COLOR)
    else GameTooltip_AddHighlightLine(tip,self:ConvertInteractionToTooltipString(event)) end
end
local function classText(c,state,gray)
    local info=C_CreatureInfo.GetClassInfo(c.classID)
    if not info then return "" end
    return (state.isOnline and GetClassColorObj(info.classFile) or gray):WrapTextInColorCode(info.className)
end

local entry={OnLeave=hideEntry,BuildRecentAllyTooltip=buildTooltip}
function entry:Initialize(data)
    self.elementData=data
    self:InitializeCharacterData()
    self:InitializeStateDisplay()
    self:SetMostRecentInteraction()
    self:SetSelected(SelectionBehaviorMixin.IsElementDataIntrusiveSelected(data))
end
function entry:ShowTooltip()
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    self:BuildRecentAllyTooltip(GameTooltip)
    GameTooltip:Show()
end
function entry:AddCharacterDataToTooltip(tip)
    local c=self.elementData.characterData
    GameTooltip_AddNormalLine(tip,c.fullName)
    local race=C_CreatureInfo.GetRaceInfo(c.raceID)
    local divider=CreateAtlasMarkup("charactercreate-customize-dropdown-linemouseover-middle",1,10)
    GameTooltip_AddHighlightLine(tip,RECENT_ALLY_TOOLTIP_LEVEL_RACE_FORMAT:format(c.level,divider,race and race.raceName or ""))
    local class=C_CreatureInfo.GetClassInfo(c.classID)
    GameTooltip_AddHighlightLine(tip,RECENT_ALLY_TOOLTIP_CLASS_FORMAT:format(class and class.className or ""))
    local faction=C_CreatureInfo.GetFactionInfo(c.raceID)
    GameTooltip_AddHighlightLine(tip,faction and faction.name or "")
end
function entry:AddStateDataToTooltip(tip)
    local location=self.elementData.stateData.currentLocation
    if location then GameTooltip_AddHighlightLine(tip,location) end
end
function entry:AddInteractionDataToTooltip(tip)
    local note=self.elementData.interactionData.note
    if note and note~="" then GameTooltip_AddNormalLine(tip,RECENT_ALLY_NOTE_FORMAT:format(note)) end
    if self:HasInteractions() then GameTooltip_AddBlankLineToTooltip(tip); self:AddInteractionsToTooltip(tip) end
end
function entry:AddInteractionsToTooltip(tip) interactions(self,tip,false) end
function entry:ConvertInteractionToTooltipString(event) return convert(self,event,false) end
function entry:OpenMenu() openMenu(self,false) end
function entry:InitializeStateDisplay()
    local state,icons=self.elementData.stateData,self.StateIconContainer
    self:UpdateOnlineStatusIcon()
    self:UpdateBackgroundForOnlineStatus(state.isOnline)
    icons.PinDisplay:Init(state)
    icons.FriendRequestPendingDisplay:SetShown(state.friendRequestSentThisSession)
    icons.PinDisplay:SetShown(state.pinExpirationDate~=nil)
    self.PartyButton:SetEnabled(state.isOnline)
    self:SetCharacterLocation(state.currentLocation)
end
function entry:GetBestIconForOnlineStatus()
    local state=self.elementData.stateData
    return "Interface\\FriendsFrame\\StatusIcon-"..(not state.isOnline and "Offline" or state.isAFK and "Away" or state.isDND and "DnD" or "Online")
end
function entry:UpdateOnlineStatusIcon() self.OnlineStatusIcon:SetTexture(self:GetBestIconForOnlineStatus()) end
function entry:UpdateBackgroundForOnlineStatus(online)
    self.NormalTexture:SetColorTexture((online and FRIENDS_WOW_BACKGROUND_COLOR or FRIENDS_OFFLINE_BACKGROUND_COLOR):GetRGBA())
end
function entry:SetMostRecentInteraction()
    local event=self:GetMostRecentInteraction()
    self.CharacterData.MostRecentInteraction:SetText(event and event.description or "")
end
function entry:InitializeCharacterData()
    self:SetCharacterName()
    self:SetCharacterLevel()
    self:SetCharacterClass()
    self:RefreshCharacterDataDividerColor()
end
local function entryColor(self)
    local state=self.elementData.stateData
    return state and state.isOnline and NORMAL_FONT_COLOR or FRIENDS_GRAY_COLOR
end
function entry:SetCharacterName()
    local name=self.CharacterData.Name
    name:SetText(entryColor(self):WrapTextInColorCode(RecentAlliesUtil.GetBestDisplayNameForCharacter(self.elementData.characterData)))
    name:SetWidth(math.min(name:GetUnboundedStringWidth(),name.maxWidth))
end
function entry:SetCharacterLevel()
    local level=self.CharacterData.Level
    level:SetText(entryColor(self):WrapTextInColorCode(self.elementData.characterData.level))
    level:SetWidth(level:GetUnboundedStringWidth())
end
function entry:SetCharacterClass()
    self.CharacterData.Class:SetText(classText(self.elementData.characterData,self.elementData.stateData,FRIENDS_GRAY_COLOR))
end
function entry:SetCharacterLocation(location) self.CharacterData.Location:SetText(location or "") end
function entry:RefreshCharacterDataDividerColor()
    for _,divider in ipairs(self.CharacterData.Dividers) do divider:SetVertexColor(entryColor(self):GetRGB()) end
end
bind("RecentAlliesEntryMixin",shared)
bind("RecentAlliesEntryMixin",entry)

local card={OnLeave=leave,HideTooltip=hide,BuildTooltip=buildTooltip}
function card:Initialize(node)
    self.elementData=node:GetData()
    self:InitializeDisplay()
    self:SetSelected(SelectionBehaviorMixin.IsElementDataIntrusiveSelected(node))
end
function card:InitializeDisplay()
    self:InitializeBackground()
    self:InitializePresenceDisplay()
    self:InitializePartyButton()
    self:InitializeCardDisplayText()
end
function card:InitializeBackground()
    self.Background:SetAtlas(self.elementData.stateData.isOnline and "friends-card-default" or "friends-card-disabled")
end
function card:InitializePresenceDisplay()
    self.PresenceHolder:SetPresence(RecentAlliesUtil.GetBestSocialUIPresenceTypeForStateData(self.elementData.stateData))
end
function card:InitializePartyButton() self.PartyButton:SetEnabledState(self.elementData.stateData.isOnline) end
function card:InitializeCardDisplayText()
    self:RefreshCharacterDataDisplayText()
    self:RefreshMostRecentInteractionDisplayText()
    self:RefreshLocationDisplayText()
    self:InitializeStateDisplay()
    self:LayoutScaledContent()
end
function card:InitializeStateDisplay() self.StateDisplay:Initialize(self.elementData.stateData) end
function card:RefreshCharacterDataDisplayText()
    local c,state=self.elementData.characterData,self.elementData.stateData
    self.Name:SetText((state.isOnline and NORMAL_FONT_COLOR or DARKGRAY_COLOR):WrapTextInColorCode(RecentAlliesUtil.GetBestDisplayNameForCharacter(c)))
    self.Level:SetText((state.isOnline and HIGHLIGHT_FONT_COLOR or DARKGRAY_COLOR):WrapTextInColorCode(SOCIAL_UI_RECENT_ALLIES_CARD_LEVEL_DISPLAY_FORMAT:format(c.level)))
    self.Class:SetText(classText(c,state,DARKGRAY_COLOR))
end
function card:RefreshMostRecentInteractionDisplayText()
    local event=self.elementData.interactionData.interactions[1]
    local color=self.elementData.stateData.isOnline and FRIENDS_GRAY_COLOR or DARKGRAY_COLOR
    self.MostRecentInteraction:SetText(event and color:WrapTextInColorCode(event.description) or "")
end
function card:RefreshLocationDisplayText()
    local state=self.elementData.stateData
    self.Location:SetText((state.isOnline and FRIENDS_GRAY_COLOR or DARKGRAY_COLOR):WrapTextInColorCode(state.currentLocation or ""))
end
function card:ConvertInteractionToTooltipString(event) return convert(self,event,true) end
function card:OpenMenu() openMenu(self,true) end
function card:ShowTooltip()
    local tip=GetAppropriateTooltip()
    tip:SetOwner(self,"ANCHOR_RIGHT")
    tip:SetMinimumWidth(250)
    self:BuildTooltip(tip)
    tip:Show()
end
function card:AddCharacterDataToTooltip(tip)
    local c,state=self.elementData.characterData,self.elementData.stateData
    local color=state.isOnline and NORMAL_FONT_COLOR or FRIENDS_GRAY_COLOR
    if state.pinExpirationDate then
        local atlas=CreateAtlasMarkup(state.isOnline and "friends-icon-pinned" or "friends-icon-pinned-dis",18,18)
        GameTooltip_AddColoredDoubleLine(tip,c.fullName,atlas,color,HIGHLIGHT_FONT_COLOR,false)
    else GameTooltip_AddColoredLine(tip,c.fullName,color,false) end
    SocialUIUtil.AddSeparatorToTooltip(tip)
    color=state.isOnline and HIGHLIGHT_FONT_COLOR or FRIENDS_GRAY_COLOR
    local class=C_CreatureInfo.GetClassInfo(c.classID)
    GameTooltip_AddColoredLine(tip,SOCIAL_UI_RECENT_ALLIES_TOOLTIP_LEVEL_CLASS_FORMAT:format(c.level,class and class.className or ""),color)
    local race=C_CreatureInfo.GetRaceInfo(c.raceID)
    GameTooltip_AddColoredLine(tip,race and race.raceName or "",color)
    local faction=C_CreatureInfo.GetFactionInfo(c.raceID)
    GameTooltip_AddColoredLine(tip,faction and faction.name or "",color)
end
function card:AddStateDataToTooltip(tip)
    local state=self.elementData.stateData
    if state.currentLocation then GameTooltip_AddColoredLine(tip,state.currentLocation,state.isOnline and HIGHLIGHT_FONT_COLOR or FRIENDS_GRAY_COLOR) end
end
function card:AddInteractionsToTooltip(tip) interactions(self,tip,true) end
function card:AddInteractionDataToTooltip(tip)
    local note=self.elementData.interactionData.note
    if note and note~="" then
        local online=self.elementData.stateData.isOnline
        local format=online and SOCIAL_UI_RECENT_ALLIES_NOTE_FORMAT or SOCIAL_UI_RECENT_ALLIES_NOTE_OFFLINE_FORMAT
        GameTooltip_AddColoredLine(tip,format:format(note),online and NORMAL_FONT_COLOR or FRIENDS_GRAY_COLOR)
    end
    if self:HasInteractions() then SocialUIUtil.AddSeparatorToTooltip(tip); self:AddInteractionsToTooltip(tip) end
end
bind("RecentAlliesSocialCardMixin",shared)

function card.ShouldUseExpandedLayout()
    return TextSizeManager:GetSettingValue()>TextSizeManager:GetSettingDefaultValue()
end
function card.GetActiveBaseHeight() return RecentAlliesSocialCardMixin.ShouldUseExpandedLayout() and 87 or 70 end
function card:LayoutScaledContent()
    self:LayoutScaledPresenceHolderAnchors()
    self:LayoutScaledTextHolderAnchors()
    if self:ShouldUseExpandedLayout() then self:LayoutCardDisplayTextExpanded()
    else self:LayoutCardDisplayTextCompact() end
end
function card:LayoutScaledPresenceHolderAnchors()
    local holder=self.PresenceHolder
    holder:ClearAllPoints()
    holder:SetPoint("CENTER",self,"TOPLEFT",TextSizeManager:GetScaledValueWeighted(self.presenceHolderXOffset,holder),
        TextSizeManager:GetScaledValueWeighted(self.presenceHolderYOffset,holder))
end
function card:LayoutScaledTextHolderAnchors()
    local holder,presence=self.TextHolder,self.PresenceHolder
    holder:ClearAllPoints()
    holder:SetPoint("TOPLEFT",presence,"BOTTOMRIGHT",TextSizeManager:GetScaledValueWeighted(self.textHolderTopLeftXOffset,presence),
        TextSizeManager:GetScaledValueWeighted(self.textHolderTopLeftYOffset,presence))
    holder:SetPoint("RIGHT",self.PartyButton,"LEFT",self.textHolderRightXOffset,0)
    holder:SetPoint("BOTTOM",self,"BOTTOM",0,self.textHolderBottomYOffset)
end
function card:LayoutSecondaryTextLines(anchor)
    local dy=-TextSizeManager:GetScaledValue(self.lineSpacing)
    local text=self.MostRecentInteraction
    text:ClearAllPoints()
    text:SetPoint("TOPLEFT",anchor,"BOTTOMLEFT",self.secondaryTextIndent,dy)
    text:SetPoint("RIGHT",self.TextHolder)
    self.Location:ClearAllPoints()
    self.Location:SetPoint("TOPLEFT",text,"BOTTOMLEFT",0,dy)
    self.Location:SetPoint("RIGHT",self.TextHolder)
end
local function available(self)
    local width=self.StateDisplay:GetWidth()
    local offset=width>0 and TextSizeManager:GetScaledValueWeighted(self.stateDisplayXOffset,self.StateDisplay) or 0
    return self.TextHolder:GetWidth()-width-offset,offset
end
local function anchorClass(self)
    self.Class:ClearAllPoints()
    self.Class:SetPoint("LEFT",self.Level,"RIGHT",self.interStringTextSpacing,0)
    self.Class:SetPoint("TOP",self.Level)
end
function card:LayoutCardDisplayTextCompact()
    local remaining,offset=available(self)
    local level=self.Level:GetUnboundedStringWidth()
    self.Level:SetWidth(level)
    remaining=remaining-2*self.interStringTextSpacing-level
    local name,class=self.Name:GetUnboundedStringWidth(),self.Class:GetUnboundedStringWidth()
    local cap=remaining-math.min(class,30)
    if name>cap then
        local limit=math.max(math.min(self.TextHolder:GetWidth()*0.5,cap),remaining-class,0)
        name=math.min(name,limit)
    end
    self.Name:SetWidth(name)
    self.Class:SetWidth(math.min(class,math.max(remaining-name,0)))
    self.Level:ClearAllPoints()
    self.Level:SetPoint("LEFT",self.Name,"RIGHT",self.interStringTextSpacing,0)
    self.Level:SetPoint("TOP",self.Name)
    anchorClass(self)
    self.StateDisplay:ClearAllPoints()
    self.StateDisplay:SetPoint("LEFT",self.Class,"RIGHT",offset,0)
    self:LayoutSecondaryTextLines(self.Name)
end
function card:LayoutCardDisplayTextExpanded()
    local remaining,offset=available(self)
    self.Name:SetWidth(math.min(self.Name:GetUnboundedStringWidth(),math.max(remaining,0)))
    local room=self.TextHolder:GetWidth()-self.interStringTextSpacing-30
    self.Level:SetWidth(math.min(self.Level:GetUnboundedStringWidth(),math.max(room,0)))
    self.StateDisplay:ClearAllPoints()
    self.StateDisplay:SetPoint("LEFT",self.Name,"RIGHT",offset,0)
    self.Level:ClearAllPoints()
    self.Level:SetPoint("TOPLEFT",self.Name,"BOTTOMLEFT",0,-TextSizeManager:GetScaledValue(self.lineSpacing))
    anchorClass(self)
    self.Class:SetPoint("RIGHT",self.TextHolder)
    self:LayoutSecondaryTextLines(self.Level)
end
bind("RecentAlliesSocialCardMixin",card)
