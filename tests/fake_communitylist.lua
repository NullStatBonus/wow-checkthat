-- Blizzard_Communities/CommunitiesList.lua. Entry rendering is in fake_communityrows.
local st,installed,era=...
if not rawget(_G,"CommunitiesListMixin") then return end
local function empty() end
local function bind(name,methods)
    local target=name and _G[name] or _G
    for k,fn in pairs(methods) do
        local path=name and name.."."..k or k
        if st.generated[path] and target[k]==st.generated[path] then
            target[k]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_communitylist.lua"
            installed[#installed+1]=path
        end
        if fn==empty then st.clientHooks[path]=true end
    end
end

local list={}
local events={"CLUB_ADDED","CLUB_REMOVED","CLUB_UPDATED","CLUB_INVITATION_ADDED_FOR_SELF",
    "CLUB_INVITATION_REMOVED_FOR_SELF","CLUB_FINDER_PLAYER_PENDING_LIST_RECIEVED","GUILD_ROSTER_UPDATE",
    "CLUB_FINDER_APPLICANT_INVITE_RECIEVED"}
function list:OnLoad()
    C_ClubFinder.PlayerRequestPendingClubsList(Enum.ClubFinderRequestType.All)
    local view=CreateScrollBoxListLinearView()
    view:SetElementInitializer("CommunitiesListEntryTemplate",function(button,data) button:Init(data) end)
    view:SetPadding(40,0,0,0,0)
    ScrollUtil.InitScrollBoxListWithScrollBar(self.ScrollBox,self.ScrollBar,view)
    self.declinedInvitationIds,self.pendingFavorites={},{}
end
function list:RegisterEventCallbacks()
    local f,e=self:GetCommunitiesFrame(),CommunitiesFrameMixin.Event
    f:RegisterCallback(e.InviteDeclined,self.OnCommunityInviteDeclined,self)
    f:RegisterCallback(e.DisplayModeChanged,self.OnCommunitiesFrameDisplayModeChanged,self)
end
function list:OnShow()
    FrameUtil.RegisterFrameForEvents(self,events)
    self:UpdateCommunitiesList()
    self:UpdateInvitations()
    self:Update()
    self:RegisterEventCallbacks()
end
function list:OnHide()
    local f,e=self:GetCommunitiesFrame(),CommunitiesFrameMixin.Event
    f:UnregisterCallback(e.InviteDeclined,self)
    f:UnregisterCallback(e.DisplayModeChanged,self)
    FrameUtil.UnregisterFrameForEvents(self,events)
end
function list:OnEvent(event,id)
    if event=="CLUB_ADDED" or event=="CLUB_REMOVED" or event=="GUILD_ROSTER_UPDATE" then
        self:UpdateCommunitiesList()
    elseif event=="CLUB_UPDATED" then
        local info=C_Club.GetClubInfo(id)
        if info then self:UpdateClub(info) end
        return
    elseif event=="CLUB_INVITATION_ADDED_FOR_SELF" or event=="CLUB_INVITATION_REMOVED_FOR_SELF" then
        if event=="CLUB_INVITATION_REMOVED_FOR_SELF" then tDeleteItem(self.declinedInvitationIds,id) end
        self:UpdateInvitations()
    elseif event=="CLUB_FINDER_PLAYER_PENDING_LIST_RECIEVED" or event=="CLUB_FINDER_APPLICANT_INVITE_RECIEVED" then
        self:UpdateFinderInvitations()
    else return end
    self:Update()
end
function list:OnCommunityInviteDeclined(id)
    table.insert(self.declinedInvitationIds,id)
    self:GetCommunitiesFrame():UpdateClubSelection()
    self:UpdateInvitations()
    self:Update()
end
function list:UpdateInvitations()
    self.invitations=C_Club.GetInvitationsForSelf()
    for _,id in ipairs(self.declinedInvitationIds) do
        for i,invite in ipairs(self.invitations) do
            if invite.invitationId==id then table.remove(self.invitations,i); break end
        end
    end
end
function list:UpdateFinderInvitations() self.finderInvitations=C_ClubFinder.PlayerGetClubInvitationList() end
function list:GetClubFinderInvitations() return self.finderInvitations end
function list:GetInvitations() return self.invitations end
function list:GetTickets() return self.tickets or {} end
function list:GetTicketInfoForClubId(id)
    for _,ticket in ipairs(self:GetTickets()) do if ticket.clubInfo.clubId==id then return ticket end end
    return nil
end
function list:AlreadyInClubOrHaveInvitation(id)
    for _,c in ipairs(self:GetCommunitiesList()) do if c.clubId==id then return true end end
    for _,invite in ipairs(self:GetInvitations()) do if invite.club.clubId==id then return true end end
    return false
end
function list:AlreadyHaveTicket(id)
    for _,ticket in ipairs(self:GetTickets()) do if ticket.ticketId==id then return true end end
    return false
end
function list:ValidateTickets()
    local tickets=self:GetTickets()
    for i=#tickets,1,-1 do
        if self:AlreadyInClubOrHaveInvitation(tickets[i].clubInfo.clubId) then table.remove(tickets,i) end
    end
end
function list:AddTicket(id,club)
    ShowUIPanel(CommunitiesFrame)
    if self:AlreadyHaveTicket(id) then return end
    if not self:AlreadyInClubOrHaveInvitation(club.clubId) then
        self.tickets=self:GetTickets()
        table.insert(self.tickets,{ticketId=id,clubInfo=club})
    end
    self:GetParent():SelectClub(club.clubId,true)
end
function list:RemoveTicket(id)
    for i,ticket in ipairs(self.tickets) do
        if ticket.ticketId==id then table.remove(self.tickets,i); self:Update(); return end
    end
end
-- Both clients clear only the singular field here. ValidateTickets prunes the queue.
function list:ClearTickets() self.ticket=nil end
function list:SortCommunitiesList() CommunitiesUtil.SortClubs(self:GetCommunitiesList()) end
function list:UpdateCommunitiesList()
    self.communitiesList=C_Club.GetSubscribedClubs()
    self:PredictFavorites(self.communitiesList)
    self:SortCommunitiesList()
end
function list:GetCommunitiesList() return self.communitiesList end
function list:Update()
    local guild=IsInGuild()
    self:ValidateTickets()
    local dp=CreateDataProvider()
    local function add(row,flag)
        row[flag]=true
        dp:Insert({clubInfo=row})
    end
    for _,ticket in ipairs(self:GetTickets()) do add(ticket,"isTicket") end
    for _,invite in ipairs(self:GetInvitations() or {}) do add(invite.club,"isInvitation") end
    for _,invite in ipairs(self:GetClubFinderInvitations() or {}) do add(invite,"isClubFinderInvitation") end
    for _,club in ipairs(self:GetCommunitiesList()) do add(club,"isClub") end
    local finder=C_ClubFinder.IsEnabled()
    if finder then
        local frame=self:GetCommunitiesFrame().GuildFinderFrame
        frame.isGuildType=true
        frame:UpdateType()
        if not guild then dp:Insert({setGuildFinder=true}) end
        if C_ClubFinder.IsCommunityFinderEnabled() then dp:Insert({setFindCommunity=true}) end
    end
    if C_Club.ShouldAllowClubType(Enum.ClubType.Character) or C_Club.ShouldAllowClubType(Enum.ClubType.BattleNet) then
        dp:Insert({setJoinCommunity=true})
    end
    if finder and guild then dp:Insert({setGuildFinder=true}) end
    self.ScrollBox:SetDataProvider(dp,ScrollBoxConstants.RetainScrollPosition)
end
function list:UpdateClub(info)
    local clubs=self:GetCommunitiesList()
    for i,club in ipairs(clubs or {}) do if club.clubId==info.clubId then clubs[i]=info; break end end
    self:Update()
end
function list:OnCommunitiesFrameDisplayModeChanged() self:Update() end
function list:OnClubSelected() self:Update() end
function list:ScrollToClub(id)
    self.ScrollBox:ScrollToElementDataByPredicate(function(data)
        return data.clubInfo and data.clubInfo.clubId==id
    end,ScrollBoxConstants.AlignCenter)
end
function list:SetFavorite(id,favorite)
    C_Club.SetFavorite(id,favorite)
    self.pendingFavorites[id]=favorite and GetServerTime() or 0
    self:PredictFavorites(self.communitiesList)
    self:SortCommunitiesList()
    self:Update()
    ChannelFrame:OnCommunityFavoriteChanged(id)
end
function list:PredictFavorites(clubs)
    local pending={}
    for _,club in ipairs(clubs) do
        local predicted=self.pendingFavorites[club.clubId]
        if predicted and predicted~=club.favoriteTimeStamp then
            club.favoriteTimeStamp=predicted~=0 and predicted or nil
            pending[club.clubId]=predicted
        end
    end
    self.pendingFavorites=pending
end
function list:IsFinderVisible()
    return self.ScrollBox:FindFrameByPredicate(function(b) return b.Name:GetText()==COMMUNITY_FINDER_FIND_COMMUNITY end)~=nil
end
bind("CommunitiesListMixin",list)

local function scripts(frame)
    for _,key in ipairs({"OnEvent","OnShow","OnHide"}) do frame:SetScript(key,frame[key]) end
end
function st.setupCommunityList(parent)
    -- The census contains the named child and some cached data but no XML scripts.
    local frame=parent.CommunitiesList
    if not frame:GetScript("OnShow") then
        Mixin(frame,CommunitiesListMixin)
        frame.ScrollBox=CreateFrame("Frame",nil,frame,"WowScrollBoxList")
        frame.ScrollBar=CreateFrame("EventFrame",nil,frame,"MinimalScrollBar")
        frame:OnLoad()
        scripts(frame)
    end
    for _,key in ipairs({"InvitationFrame","TicketFrame"}) do
        local dialog=parent[key]
        dialog:Hide()
        Mixin(dialog,CommunitiesInvitationFrameMixin)
        if key=="TicketFrame" then Mixin(dialog,CommunitiesTicketFrameMixin) end
        scripts(dialog)
    end
    -- Child visibility does not cascade in the harness. Populate the list
    -- before the parent selects a club, and release its callbacks on close.
    parent:SetScript("OnShow",function(f)
        if frame:IsShown() and not frame:IsEventRegistered("CLUB_ADDED") then frame:OnShow() end
        f:OnShow()
    end)
    parent:SetScript("OnHide",function(f)
        f:OnHide()
        if frame:IsEventRegistered("CLUB_ADDED") then frame:OnHide() end
    end)
    return frame
end

local dropdown={}
function dropdown:OnLoad()
    WowStyle1DropdownMixin.OnLoad(self)
    self:SetSelectionTranslator(function(selection) return selection.data.dropdownText end)
end
function dropdown:OnShow()
    self:SetupMenu()
    self:UpdateUnreadNotification()
    local parent=self:GetParent()
    if parent.RegisterCallback then parent:RegisterCallback(CommunitiesFrameMixin.Event.ClubSelected,self.OnCommunitiesClubSelected,self) end
end
function dropdown:OnHide()
    local parent=self:GetParent()
    if parent.RegisterCallback then parent:UnregisterCallback(CommunitiesFrameMixin.Event.ClubSelected,self) end
end
function dropdown:SetupMenu()
    DropdownButtonMixin.SetupMenu(self,function(_,root)
        root:SetTag("MENU_COMMUNITIES_LIST")
        local clubs=C_Club.GetSubscribedClubs()
        if not clubs then return end
        CommunitiesUtil.SortClubs(clubs)
        local function selected(c) return c.clubId==self:GetParent():GetSelectedClubId() end
        local function selectClub(c) self:GetParent():SelectClub(c.clubId) end
        for _,club in ipairs(clubs) do
            local text=club.name
            club.dropdownText=text
            if CommunitiesUtil.DoesCommunityHaveUnreadMessages(club.clubId) then
                text=CreateCommunitiesIconNotificationMarkup(text)
            end
            root:CreateRadio(text,selected,selectClub,club)
        end
    end)
end
function dropdown:OnCommunitiesClubSelected(id)
    if id and self:IsVisible() then self:OnClubSelected() end
end
function dropdown:OnClubSelected() self:SetupMenu(); self:UpdateUnreadNotification() end
function dropdown:UpdateUnreadNotification()
    local parent=self:GetParent()
    self.NotificationOverlay:SetShown(parent.RegisterCallback and CommunitiesUtil.DoesOtherCommunityHaveUnreadMessages(parent:GetSelectedClubId()) or false)
end
bind("CommunitiesListDropdownMixin",dropdown)

-- CommunitiesInvitationFrame.lua and its derived ticket template.
local invite,ticket={},{}
local inviteEvents={"CLUB_MEMBER_UPDATED","CLUB_MEMBERS_UPDATED","PLAYER_REPORT_SUBMITTED"}
function invite:OnShow()
    FrameUtil.RegisterFrameForEvents(self,inviteEvents)
    self:GetCommunitiesFrame().ClubFinderInvitationFrame:Hide()
end
function invite:OnHide() FrameUtil.UnregisterFrameForEvents(self,inviteEvents) end
function invite:OnEvent(event,id)
    if event=="CLUB_MEMBER_UPDATED" or event=="CLUB_MEMBERS_UPDATED" then
        if id==self.clubId then self:DisplayInvitation(C_Club.GetInvitationInfo(id)) end
    elseif event=="PLAYER_REPORT_SUBMITTED" and self.inviterInfo and self.inviterInfo.guid==id then
        self:DeclineInvitation()
    end
end
function invite:GetCommunitiesFrame() return self:GetParent() end
local function showClub(self,club)
    self.clubId=club.clubId
    self.Type:SetText(club.clubType==Enum.ClubType.Character and COMMUNITIES_INVITATION_FRAME_TYPE_CHARACTER or COMMUNITIES_INVITATION_FRAME_TYPE)
    C_Club.SetAvatarTexture(self.Icon,club.avatarId,club.clubType)
    self.Name:SetText(club.name)
    self.Description:SetText(club.description~="" and COMMUNITIES_INVIVATION_FRAME_DESCRIPTION_FORMAT:format(club.description) or "")
    self.MemberCount:SetText(COMMUNITIES_INVITATION_FRAME_MEMBER_COUNT:format(club.memberCount or 1))
end
function invite:DisplayInvitation(info)
    self.invitationId,self.inviterInfo=info.invitationId,info.inviter
    local club,inviter=info.club,info.inviter
    local name=inviter.name or ""
    local text=name
    if club.clubType==Enum.ClubType.Character then
        local class=inviter.classID and C_CreatureInfo.GetClassInfo(inviter.classID)
        local colored=class and WrapTextInColorCode(name,RAID_CLASS_COLORS[class.classFile].colorStr) or name
        text=GetPlayerLink(name,"["..colored.."]")
    end
    self.InvitationText:SetText(COMMUNITY_INVITATION_FRAME_INVITATION_TEXT:format(text))
    showClub(self,club)
    self.IconRing:SetAtlas(club.clubType==Enum.ClubType.BattleNet and "communities-ring-blue" or "communities-ring-gold")
    local names=""
    for i,leader in ipairs(info.leaders) do
        if leader.name then
            names=names..leader.name
            if i~=#info.leaders then names=names..PLAYER_LIST_DELIMITER end
        end
    end
    self.Leader:SetText(COMMUNITIES_INVIVATION_FRAME_LEADER_FORMAT:format(names))
    GuildMicroButton:MarkCommunitiesInvitiationDisplayed(self.clubId)
end
function invite:AcceptInvitation()
    C_Club.AcceptInvitation(self.clubId)
    local parent=self:GetCommunitiesFrame()
    parent:SelectClub(nil)
    parent:TriggerEvent(CommunitiesFrameMixin.Event.InviteAccepted,self.invitationId,self.clubId)
    self:Hide()
end
function invite:DeclineInvitation()
    C_Club.DeclineInvitation(self.clubId)
    self:GetCommunitiesFrame():TriggerEvent(CommunitiesFrameMixin.Event.InviteDeclined,self.invitationId,self.clubId)
    self:Hide()
end
function invite:OnHyperlinkClick(link,text,button)
    if button=="RightButton" then
        FriendsFrame_ShowDropdown(self.inviterInfo.name or "",1,nil,nil,nil,nil,self.clubId,nil,nil,nil,self.inviterInfo.guid)
    else SetItemRef(link,text,button,nil) end
end
bind("CommunitiesInvitationFrameMixin",invite)
ticket.OnShow,ticket.OnHide,ticket.OnEvent=empty,empty,empty
function ticket:DisplayTicket(info)
    self.ticketId=info.ticketId
    showClub(self,info.clubInfo)
    self.Leader:SetText(nil)
end
local function resolveTicket(self,accept)
    if accept then C_Club.RedeemTicket(self.ticketId) end
    local parent=self:GetCommunitiesFrame()
    parent.CommunitiesList:RemoveTicket(self.ticketId)
    parent:SelectClub(nil)
    if accept then parent:TriggerEvent(CommunitiesFrameMixin.Event.TicketAccepted,self.ticketId,self.clubId) end
    self:Hide()
end
function ticket:AcceptTicket() resolveTicket(self,true) end
function ticket:DeclineTicket() resolveTicket(self,false) end
bind("CommunitiesTicketFrameMixin",ticket)
bind(nil,{
    CreateCommunitiesIconNotificationMarkup=function(text,x,y)
        return string.format("%s %s",text,CreateAtlasMarkup("communities-icon-notification",11,11,x,y))
    end,
    CommunitiesInviteButton_OnClick=function(self)
        local parent=self:GetParent()
        CommunitiesUtil.OpenInviteDialog(parent:GetSelectedClubId(),parent:GetSelectedStreamId())
        HelpTip:Acknowledge(parent,CLUB_FINDER_TUTORIAL_GUILD_LINK)
    end,
    CommunitiesInvitebutton_OnHide=function()
        for _,id in ipairs({"INVITE_COMMUNITY_MEMBER","INVITE_COMMUNITY_MEMBER_WITH_INVITE_LINK"}) do
            if StaticPopup_Visible(id) then StaticPopup_Hide(id) end
        end
    end,
})

-- Blizzard_MicroMenu, Classic and Mainline/MainMenuBarMicroButtons.lua.
local guild={}
local function loadTextures(button,name,color)
    if era then
        button:RegisterForClicks("LeftButtonUp","RightButtonUp")
        button:RegisterEvent("UPDATE_BINDINGS")
        button:RegisterEvent("CHAT_DISABLED_CHANGED")
        button:RegisterEvent("CHAT_DISABLED_CHANGE_FAILED")
        local prefix="Interface\\Buttons\\UI-MicroButton-"
        button:SetNormalTexture(prefix..name.."-Up")
        button:SetPushedTexture(prefix..name.."-Down")
        button:SetDisabledTexture(prefix..name.."-Disabled")
        button:SetHighlightTexture(prefix.."Hilight")
    else
        local prefix="UI-HUD-MicroMenu-"..name
        button.textureName=name
        button:SetNormalAtlas(prefix.."-Up")
        button:SetPushedAtlas(prefix.."-Down")
        button:SetDisabledAtlas(prefix.."-Disabled")
        button:SetHighlightAtlas(prefix.."-Mouseover")
    end
    if era or color then
        for _,key in ipairs({"Normal","Pushed","Disabled","Highlight"}) do
            local texture=button["Get"..key.."Texture"](button)
            if era then texture:SetTexCoord(0,1,.359375,1)
            else texture:SetVertexColor(color.r,color.g,color.b) end
        end
    end
end
bind(nil,{LoadMicroButtonTextures=loadTextures,SetKioskTooltip=function(frame)
    if Kiosk.IsEnabled() then frame.minLevel=nil; frame.disabledTooltip=ERR_SYSTEM_DISABLED end
end})
local function useClubs()
    if era then return CommunitiesFrame_IsEnabled() end
    return C_Club.IsEnabled()
end
function guild:OnLoad()
    LoadMicroButtonTextures(self,era and "Socials" or "GuildCommunities")
    self.tooltipText=MicroButtonTooltipText(LOOKINGFORGUILD,"TOGGLEGUILDTAB")
    self.newbieText=NEWBIE_TOOLTIP_LOOKINGFORGUILDTAB
    if era then self:RegisterEvent("CVAR_UPDATE") else self:RegisterForClicks("AnyUp") end
    FrameUtil.RegisterFrameForEvents(self,{"UPDATE_BINDINGS","STREAM_VIEW_MARKER_UPDATED","INITIAL_CLUBS_LOADED",
        "CLUB_INVITATION_ADDED_FOR_SELF","CLUB_INVITATION_REMOVED_FOR_SELF","BN_DISCONNECTED","BN_CONNECTED",
        "PLAYER_ENTERING_WORLD","CLUB_FINDER_COMMUNITY_OFFLINE_JOIN","CHAT_DISABLED_CHANGED","CHAT_DISABLED_CHANGE_FAILED",
        "PLAYER_GUILD_UPDATE","NEUTRAL_FACTION_SELECT_RESULT"})
    if IsCommunitiesUIDisabledByTrialAccount() then self:Disable(); self.disabledTooltip=ERR_RESTRICTED_ACCOUNT_TRIAL end
    if era and Kiosk.IsEnabled() then self:Disable() end
    self.needsUpdate=true
    if era then self:UpdateVisibility() end
end
function guild:UpdateVisibility() self:SetShown(not CVarCallbackRegistry:GetCVarValueBool("useClassicGuildUI")) end
function guild:SetNewClubId(id) self.newClubId=id end
function guild:GetNewClubId() return self.newClubId end
function guild:HasUnseenInvitations()
    for _,invite in ipairs(C_Club.GetInvitationsForSelf()) do
        if not DISPLAYED_COMMUNITIES_INVITATIONS[invite.club.clubId] then return true end
    end
    return false
end
function guild:MarkCommunitiesInvitiationDisplayed(id)
    DISPLAYED_COMMUNITIES_INVITATIONS[id]=true
    self:UpdateNotificationIcon()
end
function guild:UpdateNotificationIcon()
    local show=useClubs() and self:IsEnabled() and C_SocialRestrictions.CanReceiveChat()
        and (self:HasUnseenInvitations() or CommunitiesUtil.DoesAnyCommunityHaveUnreadMessages())
    if era then self.NotificationOverlay:SetShown(show) else self:SetHasNotification(show) end
end
function guild:EvaluateAlertVisibility()
    if Kiosk.IsEnabled() or not self.showOfflineJoinAlert then return false end
    local shown=MainMenuMicroButton_ShowAlert(self,CLUB_FINDER_NEW_COMMUNITY_JOINED)
    if shown then self.showOfflineJoinAlert=false end
    return shown
end
function guild:OnClick()
    if (era or not Kiosk.IsEnabled()) and not KeybindFrames_InQuickKeybindMode() then ToggleGuildFrame() end
end
function guild:OnEvent(event,value)
    if Kiosk.IsEnabled() then return end
    if event=="PLAYER_ENTERING_WORLD" then
        self:EvaluateAlertVisibility()
        C_ClubFinder.PlayerRequestPendingClubsList(Enum.ClubFinderRequestType.All)
    elseif event=="UPDATE_BINDINGS" then
        GuildMicroButton.tooltipText=MicroButtonTooltipText(useClubs() and GUILD_AND_COMMUNITIES or IsInGuild() and GUILD or LOOKINGFORGUILD,"TOGGLEGUILDTAB")
    elseif event=="PLAYER_GUILD_UPDATE" or event=="NEUTRAL_FACTION_SELECT_RESULT" then
        self.needsUpdate=true
        UpdateMicroButtons()
    elseif event=="BN_CONNECTED" or event=="BN_DISCONNECTED" then UpdateMicroButtons()
    elseif event=="INITIAL_CLUBS_LOADED" then
        self:UpdateNotificationIcon()
        local old=DISPLAYED_COMMUNITIES_INVITATIONS
        DISPLAYED_COMMUNITIES_INVITATIONS={}
        for _,invite in ipairs(C_Club.GetInvitationsForSelf()) do
            local id=invite.club.clubId
            DISPLAYED_COMMUNITIES_INVITATIONS[id]=old[id]
        end
        UpdateMicroButtons()
    elseif event=="CLUB_FINDER_COMMUNITY_OFFLINE_JOIN" then
        self:SetNewClubId(value)
        self.showOfflineJoinAlert=true
        self:EvaluateAlertVisibility()
    elseif event=="CHAT_DISABLED_CHANGED" or event=="CHAT_DISABLED_CHANGE_FAILED" or event=="STREAM_VIEW_MARKER_UPDATED"
        or event=="CLUB_INVITATION_ADDED_FOR_SELF" or event=="CLUB_INVITATION_REMOVED_FOR_SELF" then
        self:UpdateNotificationIcon()
    elseif era and event=="CVAR_UPDATE" and value=="useClassicGuildUI" then
        self:UpdateVisibility()
        self:UpdateMicroButton()
    end
end
local function position(self,x,y)
    for _,region in ipairs({self.Emblem,self.HighlightEmblem}) do
        region:ClearAllPoints()
        region:SetPoint("CENTER",x,y)
    end
end
function guild:SetPushed() position(self,1,1); MainMenuBarMicroButtonMixin.SetPushed(self) end
function guild:SetNormal() position(self,0,2); MainMenuBarMicroButtonMixin.SetNormal(self) end
function guild:UpdateTabard(force)
    if not self.needsUpdate and not force then return end
    local emblem=select(10,GetGuildLogoInfo())
    local info=C_GuildInfo.GetGuildTabardInfo("player")
    if emblem and info then
        LoadMicroButtonTextures(self,"GuildCommunities-GuildColor",info.backgroundColor)
        if not era then
            self.Emblem:Show()
            self.HighlightEmblem:Show()
            SetSmallGuildTabardTextures("player",self.Emblem)
            SetSmallGuildTabardTextures("player",self.HighlightEmblem)
        end
    else
        LoadMicroButtonTextures(self,"GuildCommunities")
        if not era then self.Emblem:Hide(); self.HighlightEmblem:Hide() end
    end
    self.needsUpdate=nil
end
function guild:UpdateMicroButton()
    self.factionGroup=UnitFactionGroup("player")=="Neutral" and "Neutral" or nil
    self:UpdateTabard()
    local classic=era and C_CVar.GetCVarBool("useClassicGuildUI")
    -- rawget: a window that was never read is closed, and reading it would build it
    local communities,guildFrame=rawget(_G,"CommunitiesFrame"),rawget(_G,"GuildFrame")
    local open=(communities and communities:IsShown()) or (guildFrame and guildFrame:IsShown())
    if Kiosk.IsEnabled() then
        self:Disable()
        SetKioskTooltip(self)
        if not era then return end
    elseif IsCommunitiesUIDisabledByTrialAccount() or self.factionGroup then
        self:Disable()
        self.disabledTooltip=ERR_RESTRICTED_ACCOUNT_TRIAL
    elseif C_Club.IsEnabled() and not classic and not BNConnected() then
        self:Disable()
        self.disabledTooltip=BLIZZARD_COMMUNITIES_SERVICES_UNAVAILABLE
    elseif C_Club.IsEnabled() and not classic and C_Club.IsRestricted()~=Enum.ClubRestrictionReason.None then
        self:Disable()
        self.disabledTooltip=UNAVAILABLE
    else
        self:Enable()
        if not era and open then self:SetPushed()
        else
            if not era then self:SetNormal() end
            local clubs=not classic and useClubs()
            local name=clubs and GUILD_AND_COMMUNITIES or (classic or IsInGuild()) and GUILD or LOOKINGFORGUILD
            self.tooltipText=MicroButtonTooltipText(name,"TOGGLEGUILDTAB")
            self.newbieText=not era and clubs and NEWBIE_TOOLTIP_COMMUNITIESTAB or
                (name==LOOKINGFORGUILD and NEWBIE_TOOLTIP_LOOKINGFORGUILDTAB or NEWBIE_TOOLTIP_GUILDTAB)
        end
    end
    if era then
        if open then self:SetButtonState("PUSHED",true) else self:SetButtonState("NORMAL") end
    end
    self:UpdateNotificationIcon()
end
bind("GuildMicroButtonMixin",guild)
if GuildMicroButton and GuildMicroButtonMixin then
    local b=GuildMicroButton
    if not era then
        Mixin(b,MainMenuBarMicroButtonMixin)
        b.Event=rawget(b,"Event") or {}
        if b.Event.OnBeginPulse then
            CallbackRegistryMixin.OnLoad(b)
            b.isLoaded=true
        else b:MainMenuBarMicroButton_OnLoad() end
    end
    Mixin(b,GuildMicroButtonMixin)
end

-- CommunitiesHyperlink.lua. Coalesce only requests awaiting the same ticket.
local pending,listener={}
local function receive(frame,_,id)
    if not pending[id] then return end
    local err,club,show=C_Club.GetLastTicketResponse(id)
    if err==Enum.ClubErrorType.ErrorCommunitiesNone then
        CommunitiesFrame.CommunitiesList:AddTicket(id,club)
    elseif show then
        UIErrorsFrame:AddMessage(ERROR_CLUB_ACTION_REDEEM_TICKET:format(""),RED_FONT_COLOR:GetRGB())
    end
    pending[id]=nil
    if not next(pending) then frame:UnregisterEvent("CLUB_TICKET_RECEIVED") end
end
bind("CommunitiesHyperlink",{
    OnClickLink=function(id)
        if not listener then
            listener=CreateFrame("Frame")
            listener:SetScript("OnEvent",receive)
        end
        if pending[id] then return end
        listener:RegisterEvent("CLUB_TICKET_RECEIVED")
        pending[id]=true
        C_Club.RequestTicket(id)
    end,
    OnClickReference=function(id)
        if not C_Club.GetClubInfo(id) then return end
        if not CommunitiesFrame:IsShown() then ShowUIPanel(CommunitiesFrame) end
        CommunitiesFrame:SelectClub(id)
    end,
})

local calendar={}
function calendar:ShouldEverShow() return C_GuildInfo.AreGuildEventsEnabled() end
function calendar:GetCommunitiesFrame() return self:GetParent() end
function calendar:OnEnter()
    local club=self:GetCommunitiesFrame():GetSelectedClubInfo()
    if not club then return end
    local tip=GameTooltip
    tip:SetOwner(self,"ANCHOR_BOTTOMRIGHT",0,0)
    GameTooltip_SetTitle(tip,COMMUNITIES_CALENDAR_TOOLTIP_TITLE)
    if club.broadcast~="" then GameTooltip_AddNormalLine(tip,COMMUNITIES_CALENDAR_MOTD_FORMAT:format(club.broadcast),true) end
    local now=C_DateAndTime.GetCurrentCalendarTime()
    local rows=C_Calendar.GetClubCalendarEvents(club.clubId,now,C_DateAndTime.AdjustTimeByDays(now,4))
    for i=1,math.min(5,#rows) do
        local event=rows[i]
        local t=event.startTime
        GameTooltip_AddBlankLineToTooltip(tip)
        local day=now.weekday==t.weekday and COMMUNITIES_CALENDAR_TODAY or CALENDAR_WEEKDAY_NAMES[t.weekday]
        local time=GameTime_GetFormattedTime(t.hour,t.minute,true)
        GameTooltip_AddColoredLine(tip,COMMUNITIES_CALENDAR_EVENT_FORMAT:format(day,time),HIGHLIGHT_FONT_COLOR)
        GameTooltip_AddNormalLine(tip,event.title)
        local status=CalendarUtil.GetCalendarInviteStatusInfo(event.inviteStatus)
        GameTooltip_AddColoredLine(tip,status.name,status.color)
    end
    if #rows>0 then GameTooltip_AddBlankLineToTooltip(tip) end
    GameTooltip_AddInstructionLine(tip,COMMUNITIES_CALENDAR_CLICK_TO_ADD_INSTRUCTIONS)
    tip:Show()
end
function calendar:OnLeave() GameTooltip:Hide() end
function calendar:OnClick()
    if not era and (Kiosk.IsEnabled() or DISALLOW_FRAME_TOGGLING) then return end
    local club=self:GetCommunitiesFrame():GetSelectedClubInfo()
    local allowed=club and (club.clubType==Enum.ClubType.Guild or club.clubType==Enum.ClubType.Character)
    C_Calendar.SetNextClubId(allowed and club.clubId or nil)
    ToggleCalendar()
end
bind("CommunitiesCalendarButtonMixin",calendar)

-- CommunitiesErrors.lua. Each translated component has an independent fallback.
local actions,reasons={},{}
local function errorKeys(target,enum,prefix,keys)
    for name in keys:gmatch("%S+") do
        local id=enum[prefix..name]
        if id then target[id]=(prefix..name):gsub("(%l)(%u)","%1_%2"):upper() end
    end
end
errorKeys(actions,Enum.ClubActionType,"ErrorClubAction",[[
    Create Edit Destroy Leave CreateTicket DestroyTicket RedeemTicket GetTicket GetTickets GetBans
    GetInvitations RevokeInvitation AcceptInvitation DeclineInvitation CreateStream EditStream DestroyStream
    InviteMember EditMember EditMemberNote KickMember AddBan RemoveBan CreateMessage EditMessage DestroyMessage
]])
errorKeys(reasons,Enum.ClubErrorType,"ErrorCommunities",[[
    Unknown NeutralFaction UnknownRealm BadTarget WrongFaction Restricted Ignored Guild WrongRegion
    UnknownTicket MissingShortName Profanity Trial VeteranTrial
]])
errorKeys(reasons,Enum.ClubErrorType,"ErrorClub",[[
    Full NoClub NotMember AlreadyMember NoSuchMember NoSuchInvitation InvitationAlreadyExists InvalidRoleID
    InsufficientPrivileges TooManyClubsJoined VoiceFull StreamNoStream StreamInvalidName StreamCountAtMin
    StreamCountAtMax MemberHasRequiredRole SentInvitationCountAtMax ReceivedInvitationCountAtMax TargetIsBanned
    BanAlreadyExists BanCountAtMax TicketCountAtMax TicketNoSuchTicket TicketHasConsumedAllowedRedeemCount
    DoesntAllowCrossFaction
]])
reasons[Enum.ClubErrorType.ErrorCommunitiesChatMute]="ERR_PARENTAL_CONTROLS_CHAT_MUTED"
reasons[Enum.ClubErrorType.ErrorClubEditHasCrossFactionMembers]="COMMUNITIES_SETTING_CROSS_FACTION_TOOLTIP_ERROR"
bind(nil,{GetCommunitiesErrorString=function(action,reason,kind)
    local function label(key)
        if key then return kind~=Enum.ClubType.BattleNet and _G[key.."_COMMUNITY"] or _G[key] end
    end
    local fmt=label(actions[action])
    if fmt then return fmt:format(label(reasons[reason]) or "") end
end})
local removed=Enum.ClubRemovedReason
local removal={[removed.Removed]=CLUB_REMOVED_REASON_REMOVED,[removed.Banned]=CLUB_REMOVED_REASON_BANNED,
    [removed.ClubDestroyed]=CLUB_REMOVED_REASON_CLUB_DESTROYED}
local errors=CreateFrame("Frame")
errors:RegisterEvent("CLUB_ERROR")
errors:RegisterEvent("CLUB_REMOVED_MESSAGE")
errors:SetScript("OnEvent",function(_,event,id,reason,kind)
    local text
    if event=="CLUB_ERROR" then text=GetCommunitiesErrorString(id,reason,kind)
    elseif id and removal[reason] then text=removal[reason]:format(id) end
    if text then UIErrorsFrame:AddExternalErrorMessage(text) end
end)
