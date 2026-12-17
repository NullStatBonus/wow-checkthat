-- Blizzard_Communities/GuildRoster, GuildPerks and GuildRewards on Era and Forever.
local st,installed,era=...
if not rawget(_G,"CommunitiesGuildMemberDetailMixin") then return end
local function empty() end
local function bind(name,methods)
    local target=name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_guilddetails.lua"
            installed[#installed+1]=path
        end
        if fn==empty then st.clientHooks[path]=true end
    end
end

function st.setupGuildDetails(frame)
    local detail=CreateFrame("Frame",nil,frame,"CommunitiesGuildMemberDetailFrameTemplate")
    frame.GuildMemberDetailFrame=detail
    if not era and not detail.DisplayMember then
        -- Forever declares multiple mixins in a nested XML Mixins node.
        Mixin(detail,CommunitiesGuildMemberDetailMixin,FocusFramesInterfaceMixin)
        for _,script in ipairs({"OnShow","OnHide","OnEvent"}) do detail:SetScript(script,detail[script]) end
        detail:OnLoad()
    end
    detail:Hide()
    detail:SetFrameLevel(1000)
    detail:SetPoint("TOPLEFT",frame,"TOPRIGHT",-8,-76)
    -- GuildRoster.xml inline handlers read the current selection on each click.
    detail.CloseButton:SetScript("OnClick",function(button)
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        HideParentPanel(button)
    end)
    detail.GroupInviteButton:SetScript("OnClick",function() C_PartyInfo.InviteUnit(detail.Name:GetText()) end)
    detail.RemoveButton:SetScript("OnClick",function()
        local m=detail:GetMemberInfo()
        if m and m.guid and m.name then StaticPopup_Show("REMOVE_GUILDMEMBER",nil,nil,{name=m.name,guid=m.guid}) end
    end)
    local function editNote(public)
        local m=detail:GetMemberInfo()
        if m and m.guid then
            local current=m[public and "memberNote" or "officerNote"] or ""
            StaticPopup_Show("SET_GUILD_COMMUNITIY_NOTE",nil,nil,{guid=m.guid,currentNote=current,isPublic=public})
        end
    end
    detail.NoteBackground:SetScript("OnMouseUp",function() editNote(true) end)
    detail.OfficerNoteBackground:SetScript("OnMouseUp",function() editNote(false) end)
    local benefits=CreateFrame("Frame",nil,frame,"GuildBenefitsFrameTemplate")
    benefits:SetPoint("TOPLEFT",frame.CommunitiesList,"TOPRIGHT",24,-40)
    benefits:SetPoint("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-12,30)
    frame.GuildBenefitsFrame=benefits
end

local detail={}
function detail:OnLoad()
    self.RankDropdown:SetWidth(169-self.RankLabel:GetWidth())
    if not era then self:RegisterForTransitions() end
end
function detail:RegisterForTransitions()
    InputUtil.RegisterForInterfaceTransitions(self)
    InputUtil.RegisterGamepadInit(self,GenerateClosure(self.InitializeGamepad,self))
    InputUtil.RegisterGamepadUninit(self,GenerateClosure(self.UninitializeGamepad,self))
end
function detail:InitializeGamepad() self.CloseButton:Hide() end
function detail:UninitializeGamepad() self.CloseButton:Show() end
function detail:OnShow()
    self:RegisterEvent("GUILD_ROSTER_UPDATE")
    CommunitiesFrame:RegisterDialogShown(self)
    if not era and InputUtil.IsGamepadUIEnabled() then GamepadMode.FrameControlsManager:FrameShown(self,false,false) end
end
function detail:OnHide()
    self:UnregisterEvent("GUILD_ROSTER_UPDATE")
    if not era and InputUtil.IsGamepadUIEnabled() then GamepadMode.FrameControlsManager:FrameHidden(self) end
end
function detail:GetClubId() return self.clubId end
function detail:GetMemberInfo()
    if self.clubId~=nil and self.memberId~=nil then return C_Club.GetMemberInfo(self.clubId,self.memberId) end
    return nil
end
function detail:OnEvent(event,request)
    if event~="GUILD_ROSTER_UPDATE" then return end
    if request then C_GuildInfo.GuildRoster() end
    local id,m=self:GetClubId(),self:GetMemberInfo()
    if id~=nil and m then self:DisplayMember(id,m) end
    self:SetupRankDropdown()
end
function detail:SetupRankDropdown()
    local m=self:GetMemberInfo()
    if not m or m.guildRankOrder==nil or not m.guid then return end
    local me=C_Club.GetMemberInfoForSelf(self:GetClubId())
    if not me or me.guildRankOrder==nil then return end
    self.RankDropdown:SetupMenu(function(_,root)
        root:SetTag("MENU_GUILD_RANKS")
        local current=m.guildRankOrder
        local first=CanGuildPromote() and me.guildRankOrder+1 or current
        local last=CanGuildDemote() and GuildControlGetNumRanks() or current
        local function selected(rank) return rank==current end
        local function change(rank)
            if rank~=current then C_GuildInfo.SetGuildRankOrder(m.guid,rank) end
        end
        for rank=first,last do
            local option=root:CreateRadio(GuildControlGetRankName(rank),selected,change,rank)
            if not C_GuildInfo.IsGuildRankAssignmentAllowed(m.guid,rank) then
                option:SetEnabled(false)
                option:SetTooltip(function(tip)
                    GameTooltip_SetTitle(tip,GUILD_RANK_UNAVAILABLE)
                    GameTooltip_AddNormalLine(tip,GUILD_RANK_UNAVAILABLE_AUTHENTICATOR)
                end)
            end
        end
    end)
end
local function note(background,text,value,editable,hint)
    local color=editable and 1 or 0.65
    text:SetTextColor(color,color,color)
    if editable and (not value or value=="") then value=hint end
    background:EnableMouse(editable)
    text:SetText(value)
end
function detail:DisplayMember(id,m)
    if not m or not m.name or m.guildRankOrder==nil then self:Hide(); return end
    if not era and InputUtil.IsGamepadUIEnabled() and self.clubId==id and self.memberId==m.memberId then
        self:SetShown(not self:IsShown())
        return
    end
    self.clubId,self.memberId=id,m.memberId
    local me=C_Club.GetMemberInfoForSelf(id)
    if not me or me.guildRankOrder==nil then self:Hide(); return end
    self.Name:SetText(m.name)
    local class=m.classID and C_CreatureInfo.GetClassInfo(m.classID)
    if class then self.Level:SetText(FRIENDS_LEVEL_TEMPLATE:format(m.level,class.className)) end
    self.ZoneText:SetText(m.zone or "")
    self.RankText:SetText(m.guildRank or "")
    if not m.lastOnlineHour then self.OnlineText:SetText(GUILD_ONLINE_LABEL)
    else
        local recent=era and RecentTimeDate or TimeUtil.GetRecentTimeDate
        self.OnlineText:SetText(recent(m.lastOnlineYear,m.lastOnlineMonth,m.lastOnlineDay,m.lastOnlineHour))
    end
    note(self.NoteBackground,self.NoteBackground.PersonalNoteText,m.memberNote,m.isSelf or CanEditPublicNote(),GUILD_NOTE_EDITLABEL)
    local mine,rank,last=me.guildRankOrder,m.guildRankOrder,GuildControlGetNumRanks()
    local change=(CanGuildPromote() and rank>mine+1) or (CanGuildDemote() and rank<last and rank>mine)
    self.RankLabel:SetHeight(change and 20 or 0)
    self.RankDropdown:SetShown(change)
    self.RankText:SetShown(not change)
    local officer=C_GuildInfo.CanViewOfficerNote()
    if officer then
        note(self.OfficerNoteBackground,self.OfficerNoteBackground.OfficerNoteText,m.officerNote,C_GuildInfo.CanEditOfficerNote(),GUILD_OFFICERNOTE_EDITLABEL)
    end
    self.OfficerNoteLabel:SetShown(officer)
    self.OfficerNoteBackground:SetShown(officer)
    local height=officer and COMMUNITIES_GUILD_DETAIL_OFFICER_HEIGHT or COMMUNITIES_GUILD_DETAIL_NORM_HEIGHT
    self:SetHeight(height+self.Name:GetHeight()+self.RankLabel:GetHeight())
    self.RemoveButton:SetEnabled(CanGuildRemove() and rank>mine)
    self.GroupInviteButton:SetEnabled(m.lastOnlineHour==nil and not m.isRemoteChat and m.presence~=Enum.ClubMemberPresence.OnlineMobile)
    self:SetupRankDropdown()
    self:Show()
end
bind("CommunitiesGuildMemberDetailMixin",detail)

local function initList(frame,template,perks)
    local view=CreateScrollBoxListLinearView()
    view:SetElementInitializer(template,function(button,data) button:Init(data) end)
    if perks then view:SetPadding(4,4,8,4,0) end
    ScrollUtil.InitScrollBoxListWithScrollBar(frame.ScrollBox,frame.ScrollBar,view)
    if perks then
        local top=CreateAnchor("TOPLEFT",frame,"TOPLEFT",0,-4)
        local withBar={top,CreateAnchor("BOTTOMRIGHT",frame,"BOTTOMRIGHT",-5,0)}
        local withoutBar={top,CreateAnchor("BOTTOMRIGHT",frame,"BOTTOMRIGHT",14,0)}
        ScrollUtil.AddManagedScrollBarVisibilityBehavior(frame.ScrollBox,frame.ScrollBar,withBar,withoutBar)
    end
end
bind("CommunitiesGuildPerksButtonMixin",{Init=function(self,data)
    local name,spell,icon=GetGuildPerkInfo(data.index)
    self.Name:SetText(name)
    self.Icon:SetTexture(icon)
    self.spellID=spell
end})
local globals={}
-- Blizzard_SharedXML/DataProvider.lua wraps its local CreateDefaultIndicesTable.
function globals.CreateDataProviderByIndexCount(count)
    local entries={}
    for i=1,count do entries[i]={index=i} end
    return CreateDataProvider(entries)
end
function globals.CommunitiesGuildPerksFrame_OnLoad(self) initList(self,"CommunitiesGuildPerksButtonTemplate",true) end
function globals.CommunitiesGuildPerksFrame_OnShow(self) CommunitiesGuildPerks_Update(self) end
globals.CommunitiesGuildPerksFrame_OnEvent=empty
function globals.CommunitiesGuildPerksButton_OnEnter(self)
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT",36,0)
    GameTooltip:SetHyperlink(C_Spell.GetSpellLink(self.spellID))
end
function globals.CommunitiesGuildPerksButton_OnLeave() GameTooltip:Hide() end
function globals.CommunitiesGuildPerksButton_OnClick(self)
    if IsModifiedClick("CHATLINK") then ChatFrameUtil.LinkItem(nil,C_Spell.GetSpellLink(self.spellID)) end
end
function globals.CommunitiesGuildPerks_Update(self)
    local count=GetNumGuildPerks()
    if count>0 then self.ScrollBox:SetDataProvider(CreateDataProviderByIndexCount(count)) else self:Hide() end
end

local function standing(reaction)
    return GetText("FACTION_STANDING_LABEL"..reaction,UnitSex("player"))
end
local function progress(info)
    return info.currentStanding-info.currentReactionThreshold,info.nextReactionThreshold-info.currentReactionThreshold
end
local bar={}
function bar:OnShow() self:UpdateFaction(); self:RegisterEvent("UPDATE_FACTION") end
function bar:OnHide() self:UnregisterEvent("UPDATE_FACTION") end
function bar:OnEvent(event) if event=="UPDATE_FACTION" then self:UpdateFaction() end end
function bar:OnEnter()
    local info=C_Reputation.GetGuildFactionData()
    local current,max=progress(info)
    if max==0 then current,max=1,1 end
    local value,total=BreakUpLargeNumbers(current),BreakUpLargeNumbers(max)
    self.Label:SetText(GUILD_EXPERIENCE_LABEL:format(value,total))
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip:SetText(GUILD_REPUTATION)
    GameTooltip:AddLine(info.description,1,1,1,true)
    GameTooltip:AddLine(GUILD_EXPERIENCE_CURRENT:format(value,total,math.ceil(current/max*100)))
    GameTooltip:Show()
end
function bar:OnLeave()
    self.Label:SetText(standing(C_Reputation.GetGuildFactionData().reaction))
    GameTooltip:Hide()
end
function bar:UpdateFaction()
    local info=C_Reputation.GetGuildFactionData()
    if not info then return end
    if not self:IsMouseOver() then self.Label:SetText(standing(info.reaction)) end
    self:SetProgress(progress(info))
end
function bar:SetProgress(current,max)
    if max==0 then current,max=1,1 end
    local width=self:GetWidth()-4
    local filled=math.min(width*current/max,width)
    self.Progress:SetWidth(filled+1)
    self.Shadow:SetShown(filled<=width-4)
end
bind("CommunitiesGuildFactionBarMixin",bar)

local rewards={}
function rewards:OnLoad() initList(self,"CommunitiesGuildRewardsButtonTemplate") end
function rewards:OnShow()
    self:RegisterEvent("GUILD_REWARDS_LIST")
    self:RegisterEvent("GUILD_REWARDS_LIST_UPDATE")
    RequestGuildRewards()
end
function rewards:OnHide()
    self:UnregisterEvent("GUILD_REWARDS_LIST")
    self:UnregisterEvent("GUILD_REWARDS_LIST_UPDATE")
end
function rewards:OnEvent() self:Update(self) end
function rewards:Update()
    local data=CreateDataProvider()
    for index=1,GetNumGuildRewards() do
        if GetGuildRewardInfo(index)~=nil then data:Insert({index=index}) end
    end
    self.ScrollBox:SetDataProvider(data)
    if self.activeButton then CommunitiesGuildRewardsButton_OnEnter(self.activeButton) end
end
bind("CommunitiesGuildRewardsFrameMixin",rewards)
local reward={}
function reward:Init(data)
    local money,gender=GetMoney(),UnitSex("player")
    local info=C_Reputation.GetGuildFactionData()
    local achievement,id,name,icon,level,cost=GetGuildRewardInfo(data.index)
    self.itemID=id
    self.Name:SetText(name)
    self.Icon:SetTexture(icon)
    if cost and cost>0 then
        MoneyFrame_Update(self.Money,cost)
        SetMoneyFrameColorByFrame(self.Money,money>=cost and "white" or "red")
        self.Money:Show()
    else self.Money:Hide() end
    local locked=achievement and achievement>0
    self.achievementID=locked and achievement or nil
    self.DisabledBG:SetShown(locked)
    self.Icon:SetDesaturated(locked)
    self.Name:SetFontObject(locked and GameFontNormalLeftGrey or GameFontNormal)
    self.Lock:SetShown(locked)
    if locked then
        local _,title=GetAchievementInfo(achievement)
        self.SubText:SetText(REQUIRES_LABEL..COMMUNITIES_GUILD_REWARDS_ACHIEVEMENT_ICON..YELLOW_FONT_COLOR_CODE..title..FONT_COLOR_CODE_CLOSE)
        self.SubText:Show()
        self.Icon:SetVertexColor(1,1,1)
    elseif info and level>info.reaction then
        self.SubText:SetFormattedText(REQUIRES_GUILD_FACTION,GetText("FACTION_STANDING_LABEL"..level,gender))
        self.SubText:Show()
        self.Icon:SetVertexColor(1,0,0)
    else
        self.SubText:Hide()
        self.Icon:SetVertexColor(1,1,1)
    end
    self.index=data.index
end
bind("CommunitiesGuildRewardsButtonMixin",reward)

function globals.CommunitiesGuildRewardsButton_OnEnter(self)
    self:GetParent():GetParent():GetParent().activeButton=self
    local achievement,id,_,_,level=GetGuildRewardInfo(self.index)
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT",28,0)
    GameTooltip:SetHyperlink("item:"..id)
    local locked=achievement and achievement>0
    if locked then
        local _,name=GetAchievementInfo(achievement)
        GameTooltip:AddLine(" ",1,0,0,true)
        GameTooltip:AddLine(REQUIRES_GUILD_ACHIEVEMENT,1,0,0,true)
        GameTooltip:AddLine(ACHIEVEMENT_COLOR_CODE..name..FONT_COLOR_CODE_CLOSE)
    end
    if level>C_Reputation.GetGuildFactionData().reaction then
        GameTooltip:AddLine(" ",1,0,0,true)
        GameTooltip:AddLine(REQUIRES_GUILD_FACTION_TOOLTIP:format(standing(level)),1,0,0,true)
    end
    if locked then
        GameTooltip:AddLine(" ",1,0,0,true)
        GameTooltip:AddLine(INSPECT_REQUIREMENTS,0,1,0)
    end
    self.UpdateTooltip=CommunitiesGuildRewardsButton_OnEnter
    GameTooltip:Show()
end
function globals.CommunitiesGuildRewardsButton_OnLeave(self)
    GameTooltip:Hide()
    self:GetParent():GetParent():GetParent().activeButton=nil
    self.UpdateTooltip=nil
end
local function openAchievement(id)
    if era then OpenAchievementFrameToAchievement(id) else ShowAchievementFrameForAchievement(id) end
end
function globals.CommunitiesGuildRewardsButton_OnClick(self,button)
    if IsModifiedClick("CHATLINK") then
        local _,id=GetGuildRewardInfo(self.index)
        ChatFrameUtil.LinkItem(id)
    elseif button=="LeftButton" and IsControlKeyDown() then
        local achievement=GetGuildRewardInfo(self.index)
        if achievement and achievement>0 then openAchievement(achievement) end
    elseif button=="RightButton" then
        MenuUtil.CreateContextMenu(self,function(_,root)
            root:SetTag("MENU_GUILD_REWARDS")
            local achievement,id,name=GetGuildRewardInfo(self.index)
            root:CreateTitle(name)
            root:CreateButton(GUILD_NEWS_LINK_ITEM,function() ChatFrameUtil.LinkItem(id) end)
            if achievement and achievement>0 then
                root:CreateButton(GUILD_NEWS_VIEW_ACHIEVEMENT,function() openAchievement(achievement) end)
            end
        end)
    end
end
bind(nil,globals)

local points={}
function points:OnShow()
    local total=GetTotalAchievementPoints(true)
    if total then
        self.SumText:SetText(BreakUpLargeNumbers(total))
        self:SetWidth(self.SumText:GetWidth()+self.Icon:GetWidth()+20)
    else self.SumText:Hide(); self.Icon:Hide() end
end
function points:OnEnter()
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip_SetTitle(GameTooltip,GUILD_POINTS_TT)
    GameTooltip:Show()
end
function points:OnMouseUp()
    if IsInGuild() and CanShowAchievementUI() then
        AchievementFrame_LoadUI()
        AchievementFrame_ToggleAchievementFrame(false,true)
    end
end
bind("GuildAchievementPointDisplayMixin",points)
