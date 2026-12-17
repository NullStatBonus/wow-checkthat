-- Blizzard_UIPanels_Game/{Vanilla,Camelot}/ReputationFrame.lua.
local st,installed,era=...
local g=_G
local function hook() end
local function bind(path,fn)
    local owner,key=path:match("^([^.]+)%.(.+)$")
    local t=owner and g[owner] or g
    key=key or path
    if fn==hook then
        st.clientHooks=st.clientHooks or {}
        st.clientHooks[path]=true
    end
    -- The captured character panel already has a ScrollBox view. Reinitializing
    -- it through the source closure fires callbacks before the track is sized.
    local live=path=="ReputationFrameMixin.OnLoad" and st.installedFrom[path]=="blizzard-ui"
    if live or st.generated[path] and t[key]==st.generated[path] then
        installed[#installed+1]=path
        t[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_reputationframe.lua"
    end
end
local function mix(name,methods,object)
    for k,v in pairs(methods) do
        bind(name.."."..k,v)
        if object then object[k]=g[name][k] end
    end
end
local function standing(reaction)
    return g.GetText("FACTION_STANDING_LABEL"..reaction,g.UnitSex("player"))
end
if era then
    -- Vanilla/ReputationFrame.xml: ReputationListScrollFrame has an explicit size.
    g.ReputationListScrollFrame:SetSize(296,354)
    bind("ReputationFrame_OnShow",function(self)
        g.ReputationFrame_Update()
        self:RegisterEvent("QUEST_LOG_UPDATE")
        self:RegisterEvent("UPDATE_FACTION")
    end)
    bind("ReputationFrame_OnHide",function(self)
        self:UnregisterEvent("QUEST_LOG_UPDATE")
        self:UnregisterEvent("UPDATE_FACTION")
    end)
    bind("ReputationFrame_OnEvent",function(_,event)
        if event=="UPDATE_FACTION" or event=="QUEST_LOG_UPDATE" then g.ReputationFrame_Update() end
    end)
    local function updateRow(i,index)
        local key="ReputationBar"..i
        local bar,header,check=g[key],g["ReputationHeader"..i],g[key.."Check"]
        local name,description,reaction,min,max,value,war,toggle,isHeader,collapsed,_,watched=g.GetFactionInfo(index)
        if isHeader then
            header.Text:SetText(name)
            header:SetNormalTexture(collapsed and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
            header.index,header.isCollapsed=index,collapsed
            bar:Hide()
            header:Show()
            check:Hide()
            return
        end
        local label=g[key.."FactionName"]
        label:SetText(name)
        bar.index,bar.standingText=index,standing(reaction)
        g[key.."FactionStanding"]:SetText(bar.standingText)
        g[key.."AtWarCheck"]:SetShown(war)
        value,max=value-min,max-min
        bar.tooltip=g.HIGHLIGHT_FONT_COLOR_CODE.." "..value.." / "..max..g.FONT_COLOR_CODE_CLOSE
        bar:SetMinMaxValues(0,max)
        bar:SetValue(value)
        local color=g.FACTION_BAR_COLORS[reaction]
        bar:SetStatusBarColor(color.r,color.g,color.b)
        bar:SetID(index)
        bar:Show()
        header:Hide()
        check:SetShown(watched)
        label:SetWidth(watched and 100 or 110)
        if watched then check:SetPoint("LEFT",label,"LEFT",label:GetStringWidth(),0) end
        local selected=g.GetSelectedFaction()==index
        if selected and g.ReputationDetailFrame:IsShown() then
            g.ReputationDetailFactionName:SetText(name)
            g.ReputationDetailFactionDescription:SetText(description)
            g.ReputationDetailAtWarCheckbox:SetChecked(war and 1 or nil)
            g.ReputationDetailAtWarCheckbox:SetEnabled(toggle)
            g.ReputationDetailAtWarCheckboxText:SetTextColor((toggle and g.RED_FONT_COLOR or g.GRAY_FONT_COLOR):GetRGB())
            g.ReputationDetailInactiveCheckbox:SetChecked(g.IsFactionInactive(index) and 1 or nil)
            g.ReputationDetailMainScreenCheckbox:SetChecked(watched and 1 or nil)
        end
        g[key.."Highlight1"]:SetShown(selected)
        g[key.."Highlight2"]:SetShown(selected)
    end
    bind("ReputationFrame_Update",function()
        local scroll,count=g.ReputationListScrollFrame,g.GetNumFactions()
        if not g.FauxScrollFrame_Update(scroll,count,g.NUM_FACTIONS_DISPLAYED,g.REPUTATIONFRAME_FACTIONHEIGHT) then
            g.ReputationListScrollFrameScrollBar:SetValue(0)
        end
        local offset=g.FauxScrollFrame_GetOffset(scroll)
        for i=1,g.NUM_FACTIONS_DISPLAYED do
            if i+offset<=count then updateRow(i,i+offset)
            else g["ReputationHeader"..i]:Hide(); g["ReputationBar"..i]:Hide() end
        end
        if g.GetSelectedFaction()==0 then g.ReputationDetailFrame:Hide() end
    end)
    bind("ReputationBar_OnClick",function(self)
        if g.ReputationDetailFrame:IsShown() and g.GetSelectedFaction()==self.index then g.ReputationDetailFrame:Hide()
        else
            g.SetSelectedFaction(self.index)
            g.ReputationDetailFrame:Show()
            g.ReputationFrame_Update()
        end
    end)
    bind("ReputationParagonWatchBar_OnEnter",hook)
    bind("ReputationParagonWatchBar_OnLeave",hook)
    return
end

-- Camelot/ProgressBars/ColoredProgressBar.lua
local colored,bar={},{}
function colored:OnLoad()
    self:SetFillPercent(0)
    self.FillArea:SetScript("OnSizeChanged",function() self:SetFillPercent(self.fillPercent) end)
end
function colored:SetText(text) self.Text:SetText(text) end
function colored:SetFillWidth(width) self.Fill:SetShown(width>0); self.Fill:SetWidth(width) end
function colored:SetFillPercent(percent)
    local p=math.max(0,math.min(1,percent))
    self.fillPercent=p
    self:SetFillWidth(p*self.FillArea:GetWidth())
    self.Fill:SetTexCoord(0,p,1,0)
end
local fills={"red","green","blue","white"}
function colored:SetFillTextureByColorType(kind)
    if fills[kind] then self.Fill:SetAtlas("common-stat-bar-"..fills[kind],true) end
end
mix("ColoredProgressBarMixin",colored)
function bar:UpdateBarValues(_,max,value) self:SetFillPercent(max~=0 and value/max or 0) end
function bar:UpdateBarColor(color) self.Fill:SetVertexColor(color:GetRGB()) end
function bar:UpdateBarProgressText(value) self.barProgressText=value end
function bar:UpdateReputationStandingText(value) self.reputationStandingText=value end
function bar:TryShowBarProgressText() if self.barProgressText then self:SetText(self.barProgressText) end end
function bar:TryShowReputationStandingText() if self.reputationStandingText then self:SetText(self.reputationStandingText) end end
mix("ReputationBarMixin",bar)

local R=g.C_Reputation
local frame=g.ReputationFrame
-- Camelot CharacterFrameConstants.lua and CharacterFrame.xml: the 398-wide
-- LeftPaneHost begins 20 below the 484-high character frame. ReputationFrame.xml
-- insets the viewport by 10/25 horizontally and 40/15 vertically.
frame.ScrollBox:SetSize(398-10-25,484-20-40-15)
local detail=frame.ReputationDetailFrame
local function selectFaction(index)
    R.SetSelectedFaction(index)
    g.EventRegistry:TriggerEvent("ReputationFrame.NewFactionSelected")
end
local function kind(data)
    if not data then return end
    local info=g.C_GossipInfo.GetFriendshipReputation(data.factionID)
    if info and info.friendshipFactionID>0 then return 2 end
    return R.IsMajorFaction(data.factionID) and 3 or 1
end
local function setupBar(b,d,k)
    local min,max,value,capped,text,color
    if k==1 then
        min,max,value=d.currentReactionThreshold,d.nextReactionThreshold,d.currentStanding
        capped,text,color=d.reaction==g.MAX_REPUTATION_REACTION,standing(d.reaction),g.FACTION_BAR_COLORS[d.reaction]
    elseif k==2 then
        local info=g.C_GossipInfo.GetFriendshipReputation(d.factionID)
        min,max,value=info.reactionThreshold,info.nextThreshold,info.standing
        capped,text,color=max==nil,info.reaction,g.FACTION_BAR_COLORS[5]
    elseif k==3 then
        local info=g.C_MajorFactions.GetMajorFactionData(d.factionID)
        min,max,value=0,info and info.renownLevelThreshold or 0,info and info.renownReputationEarned or 0
        capped=g.C_MajorFactions.HasMaximumRenown(d.factionID)
        text,color=g.RENOWN_LEVEL_LABEL:format(info and info.renownLevel or 0),g.BLUE_FONT_COLOR
    else return end
    if capped then max,value=1,1 else max,value=max-min,value-min end
    b:UpdateBarValues(0,max,value)
    local progress=not capped and g.REPUTATION_PROGRESS_FORMAT:format(g.BreakUpLargeNumbers(value),g.BreakUpLargeNumbers(max))
    b:UpdateBarProgressText(progress and g.HIGHLIGHT_FONT_COLOR:WrapTextInColorCode(progress) or nil)
    b:UpdateReputationStandingText(text)
    b:TryShowReputationStandingText()
    b:UpdateBarColor(color)
end

local header,toggle,entry,sub={},{},{},{}
function header:Initialize(row)
    self.elementData,self.factionID,self.factionIndex=row,row.factionID,row.factionIndex
    self.Name:SetText(row.name or "")
    self.StateIcon:SetAtlas(self:IsCollapsed() and "common-button-list-plus" or "common-button-list-minus",true)
end
function header:IsCollapsed() return self.elementData.isCollapsed end
function header:ToggleCollapsed()
    if self:IsCollapsed() then R.ExpandFactionHeader(self.factionIndex) else R.CollapseFactionHeader(self.factionIndex) end
end
function header:OnMouseDown() self.Name:AdjustPointsOffset(1,-1) end
function header:OnMouseUp() self.Name:AdjustPointsOffset(-1,1) end
function header:OnClick() self:ToggleCollapsed() end
mix("ReputationHeaderMixin",header)
function toggle:GetHeader() return self:GetParent() end
function toggle:RefreshIcon()
    local base=self:GetHeader():IsCollapsed() and "campaign_headericon_closed" or "campaign_headericon_open"
    self:GetNormalTexture():SetAtlas(base,true)
    self:GetPushedTexture():SetAtlas(base.."pressed",true)
end
function toggle:OnClick() self:GetHeader():ToggleCollapsed() end
mix("ReputationSubHeaderToggleCollapseButtonMixin",toggle)
function entry:OnLoad()
    g.CallbackRegistryMixin.OnLoad(self)
    self:AddDynamicEventMethod(g.EventRegistry,"ReputationFrame.NewFactionSelected",self.RefreshHighlightVisuals)
    self.Content.AccountWideIcon:SetScript("OnLeave",function() g.GameTooltip_Hide(); self:OnLeave() end)
    self.Content.BackgroundHighlight:SetFrameLevel(self:GetFrameLevel()-1)
end
function entry:Initialize(row)
    self.factionIndex,self.factionID,self.elementData=row.factionIndex,row.factionID,row
    self.Content.Name:SetText(row.name or "")
    self.reputationType=kind(row)
    self:InitializeReputationBarForReputationType()
    self:TryInitParagonDisplay()
    self:RefreshHighlightVisuals()
    self.Content.Name:SetPointsOffset(0,0)
    if not self:ShouldIndentNonAccountReputations() and not self.Content.AccountWideIcon:IsShown() then self.Content.Name:AdjustPointsOffset(-10,0) end
end
function entry:InitializeReputationBarForReputationType()
    if not self.reputationType then return end
    setupBar(self.Content.ReputationBar,self.elementData,self.reputationType)
    self.Content.ReputationBar.BonusIcon:SetShown(self.elementData.hasBonusRepGain)
end
function entry:ShouldIndentNonAccountReputations() return false end
function entry:TryInitParagonDisplay()
    local icon=self.Content.ParagonIcon
    if not R.IsFactionParagonForCurrentPlayer(self.factionID) then icon:Hide(); return end
    local _,_,_,pending,low=R.GetFactionParagonInfo(self.factionID)
    R.RequestFactionParagonPreloadRewardData(self.factionID)
    icon.Glow:SetShown(not low and pending)
    icon.Check:SetShown(not low and pending)
    icon:Show()
end
function entry:OnClick()
    R.SetSelectedFaction(self.factionIndex or 0)
    if self:IsSelected() then g.CharacterFrame:SetRightPaneCollapsed(false) end
    g.EventRegistry:TriggerEvent("ReputationFrame.NewFactionSelected")
end
function entry:OnMouseDown() self.Content:AdjustPointsOffset(1,-1) end
function entry:OnMouseUp() self.Content:AdjustPointsOffset(-1,1) end
function entry:OnEnter() self.Content.ReputationBar:TryShowBarProgressText(); self:RefreshHighlightVisuals() end
function entry:OnLeave() self.Content.ReputationBar:TryShowReputationStandingText(); self:RefreshHighlightVisuals() end
function entry:IsSelected() return R.GetSelectedFaction()==self.factionIndex end
function entry:IsAtWar() return self.elementData.atWarWith end
function entry:RefreshHighlightVisuals() self:RefreshAccountWideIcon(); self:RefreshBackgroundHighlight() end
function entry:RefreshAccountWideIcon()
    self.Content.AccountWideIcon:SetShown(R.IsAccountWideReputation(self.factionID) and (self:IsSelected() or self:IsMouseOver()))
end
function entry:RefreshBackgroundHighlight() self:RefreshBackgroundHighlightColor(); self:RefreshBackgroundHighlightOpacity() end
function entry:RefreshBackgroundHighlightColor()
    local c=self:IsAtWar() and g.FACTION_AT_WAR_COLOR or g.WHITE_FONT_COLOR
    for _,tex in ipairs(self.Content.BackgroundHighlight.TextureRegions) do tex:SetVertexColor(c:GetRGB()) end
end
function entry:RefreshBackgroundHighlightOpacity()
    local selected,over=self:IsSelected(),self:IsMouseOver()
    self.Content.BackgroundHighlight:SetAlpha(self:IsAtWar() and (selected and .85 or over and .65 or .5) or selected and .2 or over and .1 or 0)
end
function sub:Initialize(row)
    g.ReputationEntryMixin.Initialize(self,row)
    self.Content.Name:ClearAllPoints()
    self.Content.Name:SetPoint("LEFT",self.ToggleCollapseButton,"RIGHT",4,0)
    self.Content.Name:SetPoint("RIGHT",self.Content.ReputationBar,"LEFT",-10,0)
    self.Content.ReputationBar:SetShown(row.isHeaderWithRep)
    self.Content.BackgroundHighlight:SetShown(row.isHeaderWithRep)
    self:EnableMouse(row.isHeaderWithRep)
    self.ToggleCollapseButton:RefreshIcon()
end
sub.IsCollapsed,sub.ToggleCollapsed=header.IsCollapsed,header.ToggleCollapsed
mix("ReputationEntryMixin",entry)
mix("ReputationSubHeaderMixin",sub)
mix("ReputationSubHeaderMixin",entry)
mix("ReputationBarBonusIconMixin",{
    OnEnter=function(self)
        g.GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        g.GameTooltip_SetTitle(g.GameTooltip,g.BONUS_REPUTATION_TITLE,g.HIGHLIGHT_FONT_COLOR)
        g.GameTooltip_AddNormalLine(g.GameTooltip,g.BONUS_REPUTATION_TOOLTIP,true)
        g.GameTooltip:Show()
    end,
    OnLeave=function() g.GameTooltip_Hide() end,
})
mix("ReputationEntryAccountWideIconMixin",{
    OnEnter=function(self) if self:IsShown() then self:ShowTooltip() end end,
    ShowTooltip=function(self)
        g.GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        g.GameTooltip_AddNormalLine(g.GameTooltip,g.REPUTATION_TOOLTIP_ACCOUNT_WIDE_LABEL)
        g.GameTooltip:Show()
    end,
})
mix("ReputationBarParagonIconMixin",{OnUpdate=function(self)
    if not self.Glow:IsShown() then return end
    local t=g.GetTime()%2
    self.Glow:SetAlpha(t>1 and 2-t or t)
end})

-- Camelot CharacterFrame.lua. The captured detail pane has its child frames
-- and pool collection, but lacks the template's pool registrations.
local pane={}
local function pools(self)
    self.rowPools=g.CreateFramePoolCollection()
    for _,kind in ipairs({"Row","WrappedRow","IconRow","Category"}) do
        self.rowPools:CreatePool("FRAME",self.Content,"CharacterFrameSidePane"..kind.."Template")
    end
    self.layoutIndex=0
end
function pane:OnLoad()
    g.ScrollUtil.RegisterScrollBoxWithScrollBar(self.Description:GetScrollBox(),self.DescriptionScrollBar)
    g.CharacterFrame.SidePanes=g.CharacterFrame.SidePanes or {}
    table.insert(g.CharacterFrame.SidePanes,self)
    self:SetShown(not g.CharacterFrame:IsRightPaneCollapsed())
    pools(self)
end
function pane:SetPaneTitle(name,subtitle)
    self.Title:SetText(name or "")
    self.Subtitle:SetText(subtitle or "")
    self.Subtitle:SetShown(subtitle~=nil and subtitle~="")
end
function pane:SetPaneTitleColor(title,subtitle)
    if title then self.Title:SetVertexColor(title:GetRGB()) end
    if subtitle then self.Subtitle:SetVertexColor(subtitle:GetRGB()) end
end
function pane:SetDescription(text,height,color)
    local show=text~=nil and text~=""
    self.Description:SetShown(show)
    self.Description:SetTextColor(color or g.WHITE_FONT_COLOR)
    self.DescriptionScrollBar:SetShown(show)
    self.Description:SetHeight(show and (height or 90) or 1)
    if show then self.Description:SetText(text) end
end
function pane:ResetRows() self.rowPools:ReleaseAll(); self.layoutIndex=0 end
function pane:AcquireRow(template)
    local row=self.rowPools:Acquire(template)
    self.layoutIndex=self.layoutIndex+1
    row.layoutIndex=self.layoutIndex
    row:Show()
    return row
end
local function colorText(label,text,color)
    label:SetText(text or "")
    label:SetTextColor((color or g.NORMAL_FONT_COLOR):GetRGB())
end
function pane:AddRow(label,value,color,valueColor)
    local row=self:AcquireRow("CharacterFrameSidePaneRowTemplate")
    colorText(row.Label,label,color)
    colorText(row.Value,value,valueColor or g.HIGHLIGHT_FONT_COLOR)
    return row
end
function pane:AddWrappedRow(text,color)
    local row=self:AcquireRow("CharacterFrameSidePaneWrappedRowTemplate")
    colorText(row.Label,text,color)
    row:SetHeight(math.max(1,row.Label:GetStringHeight()))
    return row
end
function pane:AddIconRow(icon,text,color)
    if not icon or icon==0 then return self:AddWrappedRow(text,color) end
    local row=self:AcquireRow("CharacterFrameSidePaneIconRowTemplate")
    row.Icon:SetTexture(icon)
    colorText(row.Label,text,color)
    row:SetHeight(math.max(row.IconSlot:GetHeight(),row.Label:GetStringHeight()))
    return row
end
function pane:AddCategory(text)
    local row=self:AcquireRow("CharacterFrameSidePaneCategoryTemplate")
    row.Label:SetText(text or "")
    return row
end
function pane:AddSpacer(height)
    local row=self:AcquireRow("CharacterFrameSidePaneWrappedRowTemplate")
    row.Label:SetText("")
    row:SetHeight(height or 8)
    return row
end
function pane:LayoutRows() self.Content:Layout() end
function pane:SetEmpty(text)
    self:ResetRows()
    self:LayoutRows()
    self:SetPaneTitle(nil,nil)
    self:SetDescription(nil)
    self.Divider:Hide()
    self.Footer:Hide()
    self.EmptyText:SetText(text or "")
    self.EmptyText:Show()
end
function pane:ClearEmpty() self.EmptyText:Hide(); self.Divider:Show(); self.Footer:Show() end
mix("CharacterFrameSidePaneMixin",pane,detail)

local D,renown={},{}
function D:OnLoad()
    g.CharacterFrameSidePaneMixin.OnLoad(self)
    g.CallbackRegistryMixin.OnLoad(self)
    self:AddStaticEventMethod(g.EventRegistry,"ReputationFrame.NewFactionSelected",self.Refresh)
    self.Description:ClearAllPoints()
    self.Description:SetPoint("TOP",self.StandingBar,"BOTTOM",0,-8)
    self.Description:SetPoint("LEFT",self,"LEFT",0,0)
    self.Description:SetPoint("RIGHT",self,"RIGHT",-14,0)
    self.Footer:SetHeight(108)
end
function D:OnShow() self:Refresh() end
function D:OnHide() self:ClearSelectedFaction() end
function D:Refresh()
    local index=R.GetSelectedFaction()
    local d=R.GetFactionDataByIndex(index)
    if not d or d.factionID<=0 then self:ShowEmptyState(); return end
    self:ClearEmpty()
    self.StandingBar:Show()
    self:SetPaneTitle(d.name,self:RefreshStandingBar(d))
    self:SetPaneTitleColor(g.CHARACTER_FRAME_SIDE_PANEL_REPUTATION_COLOR,g.WHITE_FONT_COLOR)
    self:SetDescription(d.description,200)
    self:ResetRows()
    if R.IsAccountWideReputation(d.factionID) then self:AddWrappedRow(g.REPUTATION_TOOLTIP_ACCOUNT_WIDE_LABEL,g.GREEN_FONT_COLOR) end
    self:LayoutRows()
    local war,inactive=self.AtWarCheckbox,self.MakeInactiveCheckbox
    local toggle=d.canToggleAtWar and not d.isHeader
    war:SetEnabled(toggle)
    war:SetChecked(d.atWarWith)
    war.Label:SetTextColor((toggle and g.RED_FONT_COLOR or g.GRAY_FONT_COLOR):GetRGB())
    inactive:SetEnabled(d.canSetInactive)
    inactive:SetChecked(not R.IsFactionActive(index))
    inactive.Label:SetTextColor((d.canSetInactive and g.NORMAL_FONT_COLOR or g.GRAY_FONT_COLOR):GetRGB())
    self.WatchFactionCheckbox:SetChecked(d.isWatched)
    self.ViewRenownButton:Refresh()
end
function D:RefreshStandingBar(d)
    local b=self.StandingBar
    local k=kind(d)
    if not k then b:SetText(""); return end
    setupBar(b,d,k)
    b:TryShowBarProgressText()
    if not b.barProgressText then b:SetText("") end
    return b.reputationStandingText
end
function D:ShowEmptyState()
    self:SetEmpty(g.REPUTATION_DETAIL_SELECT_PROMPT)
    self.StandingBar:Hide()
    self.AtWarCheckbox:Hide()
    self.MakeInactiveCheckbox:Hide()
    self.WatchFactionCheckbox:Hide()
    self.ViewRenownButton:Hide()
end
function D:ClearEmpty()
    g.CharacterFrameSidePaneMixin.ClearEmpty(self)
    self.AtWarCheckbox:Show()
    self.MakeInactiveCheckbox:Show()
    self.WatchFactionCheckbox:Show()
end
function D:ClearSelectedFaction() selectFaction(0) end
function renown:Refresh()
    local d=R.GetFactionDataByIndex(R.GetSelectedFaction())
    self.factionID=d and d.factionID
    if not self.factionID or not R.IsMajorFaction(self.factionID) then self:Disable(); self:Hide(); return end
    local data=g.C_MajorFactions.GetMajorFactionData(self.factionID)
    self.disabledTooltip=data and data.unlockDescription or ""
    self:SetEnabled(data and data.isUnlocked or false)
    self:Show()
end
mix("ReputationDetailFrameMixin",D,detail)
mix("ReputationDetailViewRenownButtonMixin",renown,detail.ViewRenownButton)
mix("ColoredProgressBarMixin",colored,detail.StandingBar)
mix("ReputationBarMixin",bar,detail.StandingBar)
local function checkbox(name,button,tooltip,click)
    mix("ReputationDetail"..name.."CheckboxMixin",{
        OnClick=click,
        OnEnter=function(self)
            g.GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            g.GameTooltip_AddNormalLine(g.GameTooltip,tooltip,true)
            g.GameTooltip:Show()
        end,
        OnLeave=function() g.GameTooltip_Hide() end,
    },button)
end
local function clickSound(self)
    g.PlaySound(self:GetChecked() and g.SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or g.SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
end
checkbox("AtWar",detail.AtWarCheckbox,g.REPUTATION_AT_WAR_DESCRIPTION,function(self)
    R.ToggleFactionAtWar(R.GetSelectedFaction())
    clickSound(self)
    frame:Update()
end)
checkbox("Inactive",detail.MakeInactiveCheckbox,g.REPUTATION_MOVE_TO_INACTIVE,function(self)
    local index=R.GetSelectedFaction()
    local row=R.GetFactionDataByIndex(index)
    R.SetFactionActive(index,not self:GetChecked())
    frame:ReselectFactionByID(row and row.factionID)
    frame:Update()
    clickSound(self)
end)
checkbox("WatchFaction",detail.WatchFactionCheckbox,g.REPUTATION_SHOW_AS_XP,function(self)
    R.SetWatchedFactionByIndex(self:GetChecked() and R.GetSelectedFaction() or 0)
    g.StatusTrackingBarManager:UpdateBarsShown()
    clickSound(self)
end)
local F={}
local events={"MAJOR_FACTION_RENOWN_LEVEL_CHANGED","MAJOR_FACTION_UNLOCKED","QUEST_LOG_UPDATE","UPDATE_FACTION"}
local function selectable(d) return d and d.factionID>0 and (not d.isHeader or d.isChild) end
function F:ReselectFactionByID(id)
    if id then
        for i=1,R.GetNumFactions() do
            local d=R.GetFactionDataByIndex(i)
            if d and d.factionID==id then selectFaction(i); return end
        end
    end
    selectFaction(0)
end
function F:SelectFirstFactionIfNoneSelected()
    local i=R.GetSelectedFaction()
    if i and i>0 and selectable(R.GetFactionDataByIndex(i)) then return end
    for n=1,R.GetNumFactions() do
        if selectable(R.GetFactionDataByIndex(n)) then selectFaction(n); return end
    end
end
local function configure(view)
    local function indent(row)
        if row.isHeader and not row.isChild then return 0 end
        if not row.isHeader and row.isChild then return 46 end
        return 2
    end
    if view.SetElementIndentCalculator then view:SetElementIndentCalculator(indent)
    else view.elementIndentCalculator=indent end
    local function init(button,row) button:Initialize(row) end
    view:SetElementFactory(function(factory,row)
        factory(not row.isHeader and "ReputationEntryTemplate" or row.isChild and "ReputationSubHeaderTemplate" or "ReputationHeaderTemplate",init)
    end)
    view:SetPadding(10,10,10,10,3)
end
function F:Update()
    -- The captured view predates the installed list mixins. Bind the
    -- virtualized view once they are ready, before assigning the first rows.
    local view=self.ScrollBox:GetView()
    if view and view.LayoutFrames and st.installedFrom["ScrollBoxListMixin.SetView"]~="blizzard-ui" then
        view=g.CreateAndInitFromMixin(g.ScrollBoxListLinearViewMixin,0,0,0,0,0)
        configure(view)
        self.ScrollBox:SetView(view)
    end
    if self.needsInitialSelection then self.needsInitialSelection=nil; self:SelectFirstFactionIfNoneSelected() end
    local rows={}
    for i=1,R.GetNumFactions() do
        local row=R.GetFactionDataByIndex(i)
        if row then row.factionIndex=i; rows[#rows+1]=row end
    end
    self.ScrollBox:SetDataProvider(g.CreateDataProvider(rows),g.ScrollBoxConstants.RetainScrollPosition)
    self.ReputationDetailFrame:Refresh()
end
function F:ShouldShowFilters() return false end
function F:OnShow()
    g.FrameUtil.RegisterFrameForEvents(self,events)
    self.needsInitialSelection=true
    self:Update()
    local parent=self:GetParent()
    if g.HelpTip:IsShowing(parent,g.REPUTATION_EXALTED_PLUS_HELP) then
        g.HelpTip:Hide(parent,g.REPUTATION_EXALTED_PLUS_HELP)
        g.SetCVarBitfield("closedInfoFrames",g.LE_FRAME_TUTORIAL_REPUTATION_EXALTED_PLUS,true)
    end
    self.filterDropdown:SetupMenu(function(_,root)
        root:SetTag("MENU_REPUTATION_FRAME_FILTER")
        local sorts=g.Enum.ReputationSortType
        local function selected(kind) return R.GetReputationSortType()==kind end
        for _,sort in ipairs({sorts.None,sorts.Account,sorts.Character}) do
            local name=sort==sorts.None and g.REPUTATION_SORT_TYPE_SHOW_ALL or sort==sorts.Account and g.REPUTATION_SORT_TYPE_ACCOUNT or g.UnitName("player")
            root:CreateRadio(name,selected,R.SetReputationSortType,sort)
        end
        if g.GetExpansionLevel()==g.GetServerExpansionLevel() and g.GetExpansionLevel()~=g.LE_EXPANSION_CLASSIC then
            root:CreateDivider()
            root:CreateCheckbox(g.REPUTATION_CHECKBOX_SHOW_LEGACY_REPUTATIONS,R.AreLegacyReputationsShown,
                function() R.SetLegacyReputationsShown(not R.AreLegacyReputationsShown()) end):SetSelectionIgnored()
        end
    end)
end
function F:OnHide() g.FrameUtil.UnregisterFrameForEvents(self,events) end
function F:OnEvent(event)
    for _,name in ipairs(events) do if name==event then self:Update(); return end end
end
function F:OnLoad()
    local current=self.ScrollBox:GetView()
    local view=current or g.CreateScrollBoxListLinearView()
    configure(view)
    if current then g.ScrollUtil.RegisterScrollBoxWithScrollBar(self.ScrollBox,self.ScrollBar)
    else g.ScrollUtil.InitScrollBoxListWithScrollBar(self.ScrollBox,self.ScrollBar,view) end
    self.ScrollBox:RegisterCallback(g.ScrollBoxListMixin.Event.OnDataRangeChanged,g.GenerateClosure(self.RefreshAccountWideReputationTutorial),self)
    if self:ShouldShowFilters() then self.filterDropdown:SetWidth(130) else self.filterDropdown:Hide() end
end
mix("ReputationFrameMixin",F,frame)
local stockView=frame.ScrollBox:GetView()
if stockView and stockView.SetElementFactory then
    configure(stockView)
    -- The captured view predates stock Lua. Bind its data callbacks through
    -- ScrollBoxListMixin so SetDataProvider updates the rows on its own.
    if st.installedFrom["ScrollBoxListMixin.SetView"]=="blizzard-ui" then
        frame.ScrollBox:SetView(stockView)
    end
end
pools(detail)
if not detail.Description.SetText then
    local container=detail.Description.ScrollBox.FontStringContainer
    local font=container.FontString
    function detail.Description:GetScrollBox() return self.ScrollBox end
    function detail.Description:SetText(value)
        font:SetText(value)
        container:SetHeight(font:GetStringHeight())
    end
    function detail.Description:SetTextColor(color) font:SetTextColor(color:GetRGB()) end
    function detail.Description:GetFontString() return font end
end
if not detail.Content.Layout then
    function detail.Content:Layout()
        local y,rows=0,{}
        for row in detail.rowPools:EnumerateActive() do rows[row.layoutIndex]=row end
        for i=1,detail.layoutIndex do
            local row=rows[i]
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT",self,"TOPLEFT",0,-y)
            y=y+row:GetHeight()+2
        end
        self:SetHeight(math.max(0,y-2))
    end
end
