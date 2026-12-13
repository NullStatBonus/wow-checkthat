local st,installed,era=...
if not rawget(_G,"CommunitiesFrameMixin") then return end
local function bind(name,methods)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_communitiesframe.lua"
            installed[#installed+1]=path
        end
    end
end

-- Blizzard_Communities/CommunitiesFrame.lua and CommunitiesTabs.lua.
local frame,control={},{}
local modes=COMMUNITIES_FRAME_DISPLAY_MODES
local events={"CLUB_STREAMS_LOADED","CLUB_STREAM_ADDED","CLUB_STREAM_REMOVED","CLUB_ADDED","CLUB_REMOVED","CLUB_UPDATED",
    "CLUB_SELF_MEMBER_ROLE_UPDATED","STREAM_VIEW_MARKER_UPDATED","BN_DISCONNECTED","PLAYER_GUILD_UPDATE","CHANNEL_UI_UPDATE",
    "UPDATE_CHAT_COLOR","GUILD_RENAME_REQUIRED","REQUIRED_GUILD_RENAME_RESULT","CLUB_FINDER_RECRUITMENT_POST_RETURNED",
    "CLUB_FINDER_ENABLED_OR_DISABLED","CLUB_STREAM_SUBSCRIBED","CLUB_FINDER_CAN_WHISPER_APPLICANT"}
local applicantEvents={"GUILD_ROSTER_UPDATE","CLUB_FINDER_RECRUITS_UPDATED","CLUB_FINDER_APPLICATIONS_UPDATED"}
local popups={"INVITE_COMMUNITY_MEMBER","INVITE_COMMUNITY_MEMBER_WITH_INVITE_LINK","CONFIRM_DESTROY_COMMUNITY",
    "CONFIRM_REMOVE_COMMUNITY_MEMBER","SET_COMMUNITY_MEMBER_NOTE","CONFIRM_DESTROY_COMMUNITY_STREAM",
    "CONFIRM_LEAVE_AND_DESTROY_COMMUNITY","CONFIRM_LEAVE_COMMUNITY","ADD_GUILDMEMBER","ADD_GUILDMEMBER_WITH_FINDER_LINK"}
local function officer() return IsGuildLeader() or C_GuildInfo.IsGuildOfficer() end
local function leader(member)
    local role=member and member.role
    return role and (role==Enum.ClubRoleIdentifier.Owner or role==Enum.ClubRoleIdentifier.Leader)
end
local function finder(mode) return mode==modes.GUILD_FINDER or mode==modes.COMMUNITY_FINDER end
local function guildMode(mode)
    return mode==modes.GUILD_BENEFITS or mode==modes.GUILD_INFO or (not era and mode==modes.GUILD_PREFERRED_PLAY_SETTINGS)
end
local function info(id) return id and C_Club.GetClubInfo(id) or nil end
function frame:GetSelectedClubId() return self.selectedClubId end
function frame:GetSelectedClubInfo() return self.selectedClubInfo end
function frame:GetSelectedStreamId()
    local stream=self.selectedClubId and self:GetSelectedStreamForClub(self.selectedClubId)
    return stream and stream.streamId
end
function frame:GetDisplayMode() return self.displayMode end
function frame:IsShowingApplicantList()
    return self.displayMode==modes.GUILD_APPLICANT_LIST or self.displayMode==modes.COMMUNITY_APPLICANT_LIST
end
function frame:IsClubTypeSelected(kind)
    local club=info(self:GetSelectedClubId())
    return club and club.clubType==kind or false
end
function frame:IsGuildSelected() return self:IsClubTypeSelected(Enum.ClubType.Guild) end
function frame:IsCharacterCommunitySelected() return self:IsClubTypeSelected(Enum.ClubType.Character) end
function frame:IsChatAccessible() return not (self.accountMuted or self.accountChatDisabled) end
function frame:OnChatDisabledChanged(disabled)
    if not disabled then self:SelectClub(nil) return end
    local mode=self:GetDisplayMode()
    if mode==modes.MINIMIZED then self.MaximizeMinimizeFrame.MaximizeButton:Click() end
    if mode==modes.CHAT or mode==modes.MINIMIZED then self:SetDisplayMode(modes.ROSTER) end
end
function frame:GetNeedsGuildNameChange() return self.hasForcedNameChange end
function frame:SetNeedsGuildNameChange(value) self.hasForcedNameChange=value end
function frame:SetGuildNameAlertBannerMode(value)
    self.GuildNameAlertFrame.topAnchored=value
    self:ValidateDisplayMode()
end
function frame:OnGuildNameAlertFrameClicked()
    self.GuildNameAlertFrame.topAnchored=false
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    self:ValidateDisplayMode()
end
function frame:UpdateMaximizeMinimizeButton()
    self.MaximizeMinimizeFrame.MinimizeButton:SetEnabled(self:IsChatAccessible() and self.displayMode~=modes.INVITATION and not finder(self.displayMode))
end
function frame:SetPrivilegesForClub(id,value) self.privilegesForClub[id]=value end
function frame:GetPrivilegesForClub(id) return self.privilegesForClub[id] or {} end
function frame:HasPrivilegesForClub(id) return self.privilegesForClub[id]~=nil end
function frame:HasInvitationPrivilegesForSelectedClub()
    local id=self:GetSelectedClubId()
    if info(id) then return self:GetPrivilegesForClub(id).canSendInvitation end
    return false
end
function frame:HasCommunityFinderPermissions(id,club)
    if not id then return false end
    local privileges=C_Club.GetClubPrivileges(id)
    local member=C_Club.GetMemberInfoForSelf(id)
    if not privileges or not member or not club then return false end
    return C_ClubFinder.IsEnabled() and leader(member) and privileges.canSendInvitation and club.clubType==Enum.ClubType.Character
end
function frame:SelectClub(id,force)
    if force or self.selectedClubId~=id then
        self.ChatEditBox:SetEnabled(id~=nil)
        self:UpdateSelectedClubInfo(id)
    end
end
function frame:UpdateSelectedClubInfo(id)
    local previous=self.selectedClubId
    self.selectedClubId=id
    self.selectedClubInfo=info(id)
    if previous~=id then self:OnClubSelected(id)
    else self:TriggerEvent(CommunitiesFrameMixin.Event.SelectedClubInfoUpdated,id) end
end
function frame:UpdateClubSelection()
    local previous=tonumber(GetCVar("lastSelectedClubId")) or 0
    local clubs=C_Club.GetSubscribedClubs()
    for _,club in ipairs(clubs) do
        if club.clubId==previous then self:SelectClub(previous) return end
    end
    CommunitiesUtil.SortClubs(clubs)
    if #clubs>0 then self:SelectClub(clubs[1].clubId)
    elseif IsInGuild() then self:SetDisplayMode(modes.CHAT)
    else
        self:SetDisplayMode(modes.GUILD_FINDER)
        self:SelectClub(nil)
    end
end
function frame:SetFocusedStream(id,stream)
    if self.focusedClubId and self.focusedStreamId then C_Club.UnfocusStream(self.focusedClubId,self.focusedStreamId) end
    self.focusedClubId,self.focusedStreamId=id,stream
    if id and stream then C_Club.FocusStream(id,stream) end
end
function frame:SelectStream(id,streamId,force)
    local previous=self.selectedStreamForClub[id]
    if not force and previous and previous.streamId==streamId then return end
    if streamId==nil then
        self.selectedStreamForClub[id]=nil
        self:TriggerEvent(CommunitiesFrameMixin.Event.StreamSelected,nil)
    else
        CommunitiesTicketManagerDialog_OnStreamChanged(id,streamId)
        for _,stream in ipairs(C_Club.GetStreams(id)) do
            if stream.streamId==streamId then
                self.selectedStreamForClub[id]=stream
                if id==self:GetSelectedClubId() then
                    self:SetFocusedStream(id,streamId)
                    C_Club.SetAutoAdvanceStreamViewMarker(id,streamId)
                    if C_Club.IsSubscribedToStream(id,streamId) then self.Chat:RequestInitialMessages(id,streamId) end
                    self:TriggerEvent(CommunitiesFrameMixin.Event.StreamSelected,streamId)
                    self:UpdateStreamDropdown()
                    self.VoiceChatHeadset.Button:SetCommunityInfo(id,stream)
                end
            end
        end
    end
    self:UpdateCommunitiesButtons()
end
function frame:ClearSelectedStreamForClub(id) self.selectedStreamForClub[id]=nil end
function frame:GetSelectedStreamForClub(id) return self.selectedStreamForClub[id] end
function frame:UpdateStreamDropdown()
    self.StreamDropdown:SetupMenu()
    self.StreamDropdown:UpdateUnreadNotification()
end
function frame:AddNewClubId(id) self.newClubIds[#self.newClubIds+1]=id end
function frame:StreamsLoadedForClub(id)
    if not ChatFrameUtil.CanAddChannel() then return end
    for _,newId in ipairs(self.newClubIds) do
        if newId==id then
            for index,stream in ipairs(C_Club.GetStreams(id) or {}) do
                if stream.streamType==Enum.ClubStreamType.General then
                    ChatFrameUtil.AddNewCommunitiesChannel(1,id,stream.streamId)
                    table.remove(self.newClubIds,index)
                    break
                end
            end
        end
    end
end
function frame:ToggleSubPanel(panel)
    if panel:IsShown() then
        self.activeSubPanel=nil
        HideUIPanel(panel)
    else
        self:CloseActiveDialogs()
        if self.activeSubPanel and self.activeSubPanel:IsShown() then HideUIPanel(self.activeSubPanel) end
        self.activeSubPanel=panel
        ShowUIPanel(panel)
    end
end
function frame:CloseActiveSubPanel()
    if self.activeSubPanel then HideUIPanel(self.activeSubPanel) self.activeSubPanel=nil end
end
function frame:RegisterDialogShown(dialog)
    self:CloseActiveDialogs(dialog)
    self.lastActiveDialog=dialog
end
function frame:CloseStaticPopups()
    for _,name in ipairs(popups) do if StaticPopup_Visible(name) then StaticPopup_Hide(name) end end
end
function frame:CloseActiveDialogs(except)
    self:CloseStaticPopups()
    self:CloseActiveSubPanel()
    if AddCommunitiesFlow_IsShown() then AddCommunitiesFlow_Hide() end
    if CommunitiesAvatarPicker_IsShown() then CommunitiesAvatarPicker_Hide() end
    if self.lastActiveDialog and self.lastActiveDialog~=except then self.lastActiveDialog:Hide() self.lastActiveDialog=nil end
end
function frame:ShowCreateChannelDialog() self.EditStreamDialog:ShowCreateDialog(self:GetSelectedClubId()) end
function frame:ShowEditStreamDialog(id,streamId)
    local stream=C_Club.GetStreamInfo(id,streamId)
    if stream then self.EditStreamDialog:ShowEditDialog(id,stream) end
end
function frame:OpenGuildMemberDetailFrame(id,member) self.GuildMemberDetailFrame:DisplayMember(id,member) end
function frame:CloseGuildMemberDetailFrame() self.GuildMemberDetailFrame:Hide() end
function frame:ShowNotificationSettingsDialog(id)
    self.NotificationSettingsDialog:SelectClub(id)
    self.NotificationSettingsDialog:Show()
end

function control:GetCommunitiesFrame() return self:GetParent() end
function control:OnShow() self:Update() end
function control:Update()
    if not self:IsShown() then return end
    local settings,recruit=self.CommunitiesSettingsButton,self.GuildRecruitmentButton
    settings:Hide()
    recruit:Hide()
    self.GuildControlButton:Hide()
    local parent=self:GetCommunitiesFrame()
    local id=parent:GetSelectedClubId()
    local club=info(id)
    if not club then return end
    local mode=parent:GetDisplayMode()
    local rights=parent:GetPrivilegesForClub(id)
    local member=C_Club.GetMemberInfoForSelf(id)
    if club.clubType~=Enum.ClubType.Guild then
        if mode~=modes.CHAT then return end
        local role=member and member.role
        local enabled=rights.canSetName or rights.canSetDescription or rights.canSetAvatar or
            rights.canSetBroadcast and role==Enum.ClubRoleIdentifier.Owner or role==Enum.ClubRoleIdentifier.Leader or role==Enum.ClubRoleIdentifier.Moderator
        settings:Show()
        settings:SetText(club.clubType==Enum.ClubType.BattleNet and COMMUNITIES_SETTINGS_BUTTON_LABEL or COMMUNITIES_SETTINGS_BUTTON_CHARACTER_LABEL)
        settings:ClearAllPoints()
        settings:SetPoint("RIGHT",parent.InviteButton,"LEFT",-2,0)
        settings:SetEnabled(enabled)
        settings.disabledTooltip=not enabled and CLUB_FINDER_NO_RECRUITING_PERMISSIONS or nil
        return
    end
    self.GuildControlButton:SetShown((IsGuildLeader() or not era and C_GuildInfo.IsGuildOfficer()) and
        (mode==modes.ROSTER or parent:IsShowingApplicantList()))
    if mode~=modes.CHAT or not member or not member.guildRankOrder or not C_ClubFinder.IsEnabled() then return end
    recruit:Show()
    local allowed,banned,reason=officer(),C_ClubFinder.IsPostingBanned(id),C_ClubFinder.GetClubFinderDisableReason()
    recruit:SetEnabled(reason==nil and allowed and not banned)
    if reason==Enum.ClubFinderDisableReason.Muted then recruit.disabledTooltip=COMMUNITY_FEATURE_UNAVAILABLE_MUTED
    elseif reason==Enum.ClubFinderDisableReason.Silenced then recruit.disabledTooltip=COMMUNITY_FEATURE_UNAVAILABLE_SILENCED
    elseif disableReason==Enum.ClubFinderDisableReason.VeteranTrial then recruit.disabledTooltip=CLUB_FINDER_DISABLE_REASON_VETERAN_TRIAL
    elseif not allowed then recruit.disabledTooltip=CLUB_FINDER_NO_RECRUITING_PERMISSIONS
    elseif banned then recruit.disabledTooltip=CLUB_FINDER_BANNED_POSTING_WARNING:format(CLUB_FINDER_TYPE_GUILD)
    else recruit.disabledTooltip=nil end
    recruit:ClearAllPoints()
    if recruit:IsShown() and self:GetParent().InviteButton:IsShown() then recruit:SetPoint("RIGHT",self:GetParent().InviteButton,"LEFT",-2,0)
    else recruit:SetPoint("BOTTOMRIGHT") end
end
bind("CommunitiesControlFrameMixin",control)

-- Blizzard_CommunitiesSecure/CommunitiesAddDialog.xml and .lua expose
-- visibility to the insecure frame through the shown/setshown attributes.
for _,name in ipairs({"CommunitiesAddDialog","CommunitiesCreateDialog"}) do
    if not _G[name] then
        local dialog=CreateFrame("Frame",name,UIParent)
        dialog:SetFrameStrata("DIALOG")
        dialog:Hide()
        dialog:SetScript("OnAttributeChanged",function(self,key,value)
            if key=="setshown" then self:SetShown(value) end
        end)
        dialog:SetScript("OnShow",function(self) self:SetAttribute("shown",true) end)
        dialog:SetScript("OnHide",function(self) self:SetAttribute("shown",false) end)
    end
end
bind(nil,{
    CommunitiesAvatarPicker_IsShown=function() return CommunitiesAvatarPickerDialog:IsShown() end,
    CommunitiesAvatarPicker_CloseDialog=function() CommunitiesAvatarPickerDialog:Hide() end,
    AddCommunitiesFlow_IsShown=function()
        return CommunitiesAddDialog:GetAttribute("shown") or CommunitiesCreateDialog:GetAttribute("shown") or CommunitiesAvatarPicker_IsShown()
    end,
    AddCommunitiesFlow_Hide=function()
        CommunitiesAddDialog:SetAttribute("setshown",false)
        CommunitiesCreateDialog:SetAttribute("setshown",false)
        CommunitiesAvatarPicker_CloseDialog()
    end,
    AddCommunitiesFlow_Toggle=function()
        if AddCommunitiesFlow_IsShown() then AddCommunitiesFlow_Hide() else CommunitiesAddDialog:SetAttribute("setshown",true) end
    end,
})

function frame:RequestSubscribedClubFinderPostingInfo()
    if C_ClubFinder.IsEnabled() then C_ClubFinder.RequestSubscribedClubPostingIDs() end
end
function frame:OnMemberListDropdownShown() HelpTip:Acknowledge(self,CLUB_FINDER_TUTORIAL_APPLICANT_LIST) end
function frame:SelectedClubHasApplicants()
    local id=self:GetSelectedClubId()
    if not id then return false end
    local list=C_ClubFinder.ReturnClubApplicantList(id)
    return list and #list>0
end
local seen=g_clubIdToSeenApplicants or {}
function frame:HasNewClubApplications(id)
    if not id then return false end
    local known=seen[id] or {}
    for _,applicant in ipairs(C_ClubFinder.ReturnClubApplicantList(id)) do
        if not known[applicant.playerGUID] then return true end
    end
    return false
end
function frame:UpdateSeenApplicants()
    local id=self:GetSelectedClubId()
    seen[id]={}
    for _,applicant in ipairs(C_ClubFinder.ReturnClubApplicantList(id)) do seen[id][applicant.playerGUID]=true end
    if self.GuildMemberListDropdown:IsShown() then self.GuildMemberListDropdown:UpdateNotificationFlash(false) end
    if self.CommunityMemberListDropdown:IsShown() then self.CommunityMemberListDropdown:UpdateNotificationFlash(false) end
end
function frame:HideOrShowNotificationOverlay(id)
    if not id then return end
    local club=info(id)
    local overlay=self.RosterTab.NotificationOverlay
    if club and self:HasNewClubApplications(id) and C_ClubFinder.IsEnabled() then
        if club.clubType==Enum.ClubType.Guild then
            local allowed=officer()
            overlay:SetShown(allowed)
            self.GuildMemberListDropdown:UpdateNotificationFlash(allowed)
            return
        elseif club.clubType==Enum.ClubType.Character then
            local allowed=leader(C_Club.GetMemberInfoForSelf(id))
            overlay:SetShown(allowed)
            self.CommunityMemberListDropdown:UpdateNotificationFlash(allowed)
            return
        end
    end
    overlay:Hide()
    self.CommunityMemberListDropdown:UpdateNotificationFlash(false)
    self.GuildMemberListDropdown:UpdateNotificationFlash(false)
end
function frame:UpdateCommunitiesButtons()
    local id=self:GetSelectedClubId()
    local invite=self.InviteButton
    invite:SetEnabled(false)
    invite.disabledTooltip=nil
    self.AddToChatButton:Hide()
    if id then
        local club=info(id)
        self:HideOrShowNotificationOverlay(id)
        if club then
            local full=club.memberCount and club.memberCount>=C_Club.GetClubCapacity()
            local guild=club.clubType==Enum.ClubType.Guild
            if guild or club.clubType==Enum.ClubType.Character or club.clubType==Enum.ClubType.BattleNet then
                local allowed
                if guild then allowed=CanGuildInvite() else allowed=self:GetPrivilegesForClub(id).canSendInvitation end
                invite:SetEnabled(allowed and not full)
                if not allowed then invite.disabledTooltip=ERR_CLUB_FINDER_ERROR_TYPE_NO_INVITE_PERMISSIONS
                elseif full then
                    if guild then invite.disabledTooltip=CLUB_INVITER_FAIL_GUILD_CAPACITY
                    else invite.disabledTooltip=CLUB_INVITER_FAIL_COMMUNITY_CAPACITY end
                end
            end
        end
        if self:GetDisplayMode()==modes.CHAT and self:GetSelectedStreamId()~=nil then
            local stream=C_Club.GetStreamInfo(id,self:GetSelectedStreamId())
            local kind=Enum.ClubStreamType
            self.AddToChatButton:SetShown(stream and stream.streamType~=kind.Guild and stream.streamType~=kind.Officer and
                (era or stream.streamType~=kind.Discord))
        end
    end
    self.CommunitiesControlFrame:Update()
end
function frame:UpdateCommunitiesTabs()
    local mode=self:GetDisplayMode()
    local roster=mode==modes.ROSTER or self:IsShowingApplicantList()
    local visible=mode==modes.CHAT or roster or guildMode(mode)
    self.ChatTab:SetShown(visible)
    self.RosterTab:SetShown(visible)
    self.GuildBenefitsTab:Hide()
    self.GuildInfoTab:Hide()
    if not era then self.GuildPreferredPlaySettingsTab:Hide() end
    if visible then
        local id=self:GetSelectedClubId()
        local club=info(id)
        if club then
            local guild=club.clubType==Enum.ClubType.Guild
            local benefits=GetNumGuildPerks()>0 or C_GuildInfo.IsGuildReputationEnabled()
            self.GuildBenefitsTab:SetShown(guild and benefits)
            self.GuildInfoTab:SetShown(guild)
            if not era then
                local locale,region=C_GuildInfo.GetPreferredPlaySettingsFeatures()
                self.GuildPreferredPlaySettingsTab:SetShown(guild and (locale or region))
            end
            if not benefits then self.GuildInfoTab:SetPoint("TOPLEFT",self.RosterTab,"BOTTOMLEFT",0,-20) end
        end
        if id then self:HideOrShowNotificationOverlay(id) end
    end
    SetUIPanelAttribute(self,"extraWidth",visible and 32 or 0)
    UpdateUIPanelPositions(self)
    self.ChatTab:SetChecked(mode==modes.CHAT)
    self.RosterTab:SetChecked(roster)
    self.GuildBenefitsTab:SetChecked(mode==modes.GUILD_BENEFITS)
    self.GuildInfoTab:SetChecked(mode==modes.GUILD_INFO)
    if not era then self.GuildPreferredPlaySettingsTab:SetChecked(mode==modes.GUILD_PREFERRED_PLAY_SETTINGS) end
end
function frame:SetDisplayMode(mode)
    if self.displayMode==mode then return end
    self:CloseActiveDialogs()
    self.displayMode=mode
    local show={}
    for _,group in pairs(modes) do
        for _,key in ipairs(group) do show[key]=show[key] or group==mode end
    end
    if self:IsShowingApplicantList() then self:UpdateSeenApplicants() end
    for key,state in pairs(show) do
        local child=self[key]
        if state and child.ShouldEverShow~=nil then state=child:ShouldEverShow() end
        child:SetShown(state)
    end
    self.PostingExpirationText:Hide()
    local id=self:GetSelectedClubId()
    local club=info(id)
    local guild=club and club.clubType==Enum.ClubType.Guild or false
    if mode==modes.ROSTER or self:IsShowingApplicantList() then
        if guild then C_GuildInfo.GuildRoster() end
        self.GuildMemberListDropdown:SetShown(guild)
        self.CommunityMemberListDropdown:SetShown(self:HasCommunityFinderPermissions(id,club))
    end
    if mode==modes.CHAT and C_ClubFinder.IsEnabled() and club then self:SetClubFinderPostingExpirationText(id,guild) end
    CommunitiesFrameInset:SetShown(not finder(mode))
    self:UpdateMaximizeMinimizeButton()
    mode=self:GetDisplayMode()
    if finder(mode) then
        HelpTip:Acknowledge(self,CLUB_FINDER_TUTORIAL_FINDER_BUTTONS_NO_SCROLL)
        HelpTip:Acknowledge(self,CLUB_FINDER_TUTORIAL_FINDER_BUTTONS_SCROLL)
    elseif mode==modes.GUILD_BENEFITS then
        local benefits=self.GuildBenefitsFrame
        if not era then benefits.GuildAchievementPointDisplay:SetShown(C_AchievementInfo.AreGuildAchievementsEnabled()) end
        if not C_GuildInfo.IsGuildReputationEnabled() then
            benefits.Rewards:Hide()
            benefits.GuildRewardsTutorialButton:Hide()
            benefits.FactionFrame:Hide()
        end
    end
    self:TriggerEvent(CommunitiesFrameMixin.Event.DisplayModeChanged,mode)
    self:DisplayReportedAlerts(id)
    self:UpdateCommunitiesButtons()
    self:UpdateCommunitiesTabs()
    self:CheckForTutorials()
end
function frame:ValidateDisplayMode()
    local id=self:GetSelectedClubId()
    if not id then return end
    local mode,club=self:GetDisplayMode(),info(id)
    self.accountMuted=C_Club.IsAccountMuted(id)
    self.accountChatDisabled=C_SocialRestrictions.IsChatDisabled()
    local chat=self:IsChatAccessible()
    self.defaultMode=chat and modes.CHAT or modes.ROSTER
    local guild=club and club.clubType==Enum.ClubType.Guild
    if not mode or not guild and guildMode(mode) or finder(mode) or mode==modes.INVITATION or mode==modes.TICKET
        or self:IsShowingApplicantList() or not chat and mode==modes.CHAT then
        self:SetDisplayMode(self.defaultMode)
    elseif not chat and mode==modes.MINIMIZED then self.MaximizeMinimizeFrame.MaximizeButton:Click() end
    local roster=self:GetDisplayMode()==modes.ROSTER or self:IsShowingApplicantList()
    self.GuildMemberListDropdown:SetShown(roster and guild)
    self.CommunityMemberListDropdown:SetShown(roster and self:HasCommunityFinderPermissions(id,club))
    self:DisplayReportedAlerts(id)
    self.ChatTab.IconOverlay:SetShown(not chat)
    if self.accountMuted then self.ChatTab.tooltip2=ERR_PARENTAL_CONTROLS_CHAT_MUTED
    elseif self.accountChatDisabled then
        local tip=GREEN_FONT_COLOR:WrapTextInColorCode(RESTRICT_CHAT_COMMUNITIES_TOOLTIP_INSTRUCTION)
        self.ChatTab.tooltip2=string.format(RESTRICT_CHAT_TOOLTIP_FORMAT,RESTRICT_CHAT_MESSAGE_SUPPRESSED,tip)
    else self.ChatTab.tooltip2=nil end
    self:UpdateMaximizeMinimizeButton()
    self:CheckForTutorials()
end
function frame:UpdatePortrait()
    local club=info(self:GetSelectedClubId())
    local guild=self:IsGuildSelected()
    local p=self.PortraitOverlay
    p.Portrait:SetShown(not guild)
    p.TabardEmblem:SetShown(guild)
    p.TabardBackground:SetShown(guild)
    p.TabardBorder:SetShown(guild)
    if not club then p.Portrait:SetTexture("Interface\\Icons\\achievement_guildperk_havegroup willtravel")
    elseif guild then SetLargeGuildTabardTextures("player",p.TabardEmblem,p.TabardBackground,p.TabardBorder)
    else C_Club.SetAvatarTexture(p.Portrait,club.avatarId,club.clubType) end
end
function frame:OnClubSelected(id)
    self:CloseActiveDialogs()
    self.ChatEditBox:SetEnabled(id~=nil)
    self.PostingExpirationText:Hide()
    if id then
        SetCVar("lastSelectedClubId",id)
        local club=info(id)
        if club then
            local stream=self:GetSelectedStreamForClub(id)
            if stream then self:SelectStream(id,stream.streamId,true)
            else
                local streams=C_Club.GetStreams(id)
                CommunitiesUtil.SortStreams(streams)
                self:SelectStream(id,streams[1] and streams[1].streamId)
            end
            if not self:HasPrivilegesForClub(id) then self:SetPrivilegesForClub(id,C_Club.GetClubPrivileges(id)) end
            self:DisplayReportedAlerts(id)
            self:ValidateDisplayMode()
            local mode=self:GetDisplayMode()
            local guild=club.clubType==Enum.ClubType.Guild
            if guild then C_GuildInfo.GuildRoster() QueryGuildRecipes() end
            if guild and officer() or club.clubType==Enum.ClubType.Character and leader(C_Club.GetMemberInfoForSelf(id)) then
                if mode==modes.CHAT or self:IsShowingApplicantList() then self:SetClubFinderPostingExpirationText(id,guild) end
                local kind=guild and Enum.ClubFinderRequestType.Guild or Enum.ClubFinderRequestType.Community
                C_ClubFinder.RequestApplicantList(kind)
                self.ApplicantList:SetApplicantRefreshTicker(kind)
            else self.ApplicantList:CancelRefreshTicker() end
            self.CommunitiesControlFrame:SetShown(mode==modes.CHAT or mode==modes.ROSTER)
        else
            self.PortraitOverlay.Portrait:SetTexture("Interface\\Icons\\Achievement_General_StayClassy")
            local invite=C_Club.GetInvitationInfo(id)
            if invite then
                self.InvitationFrame:DisplayInvitation(invite)
                self:SetDisplayMode(modes.INVITATION)
            else
                local ticket=self.CommunitiesList:GetTicketInfoForClubId(id)
                if ticket then self.TicketFrame:DisplayTicket(ticket) self:SetDisplayMode(modes.TICKET) end
            end
        end
    else self.ApplicantList:CancelRefreshTicker() end
    self:UpdatePortrait()
    self:UpdateCommunitiesButtons()
    self:UpdateCommunitiesTabs()
    self:TriggerEvent(CommunitiesFrameMixin.Event.ClubSelected,id)
    if id then self:UpdateStreamDropdown() end
    if self.CommunitiesList:IsShown() then self.CommunitiesList:OnClubSelected(id) end
    self:CheckForTutorials()
end

function frame:OnLoad()
    CallbackRegistryMixin.OnLoad(self)
    self:SetTitle(COMMUNITIES_FRAME_TITLE)
    self.StreamDropdown:SetWidth(115)
    self.CommunitiesListDropdown:SetWidth(135)
    self.CommunityMemberListDropdown:SetWidth(180)
    self.GuildMemberListDropdown:SetWidth(180)
    self.selectedStreamForClub,self.privilegesForClub,self.newClubIds={},{},{}
    self:UpdateCommunitiesButtons()
    self:RequestSubscribedClubFinderPostingInfo()
    self:RegisterEvent("ADDON_LOADED")
    self.ReportFrames={self.GuildNameChangeFrame,self.CommunityNameChangeFrame,self.GuildPostingChangeFrame,
        self.CommunityPostingChangeFrame,self.GuildNameAlertFrame}
    self.GuildNameAlertFrame:SetScript("OnClick",GenerateClosure(self.OnGuildNameAlertFrameClicked,self))
    EventRegistry:RegisterCallback("AccountInfo.ChatDisabled",self.OnChatDisabledChanged,self)
    if not era then self:RegisterForTransitions() end
end
function frame:RegisterForTransitions()
    InputUtil.RegisterForInterfaceTransitions(self)
    InputUtil.RegisterGamepadSetup(self,GenerateClosure(self.SetupGamepad,self))
end
function frame:SetupGamepad()
    local action=GamepadSharedUtility.CreatePromptedBinding(GAMEPAD_FACE_TOP,function()
        SmartNavigation:GetCurrentButton():Click("RightButton")
    end,CONTEXT_ACTION_LABEL_MORE_ACTIONS)
    action:SetVisibilityType(PromptedBindingMixin.VISIBILITY_TYPE.ONLY_IF_USABLE)
    action:AddButtonContext("ButtonContext_CommunitiesMemberListEntryButton")
    action:AddButtonContext("ButtonContext_CommunitiesListEntryButton")
    self.footer=GamepadSharedUtility.CreatePromptedBindingFooter(self,"CommunitiesFooter")
    self.footer:AddPromptedBinding(action)
    self.footer:AddStandardSelectPrompt()
    self.footer:AddStandardBackPrompt()
    self.footer:Finalize()
end
function frame:FocusGamepad() self.footer:ShowAndActivateBindings() end
function frame:UnfocusGamepad() self.footer:HideAndDeactivateBindings() end
function frame:OnShow()
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
    self:SetNeedsGuildNameChange(GetGuildRenameRequired())
    if ChannelFrame and ChannelFrame:IsShown() then HideUIPanel(ChannelFrame) end
    self.PostingExpirationText:Hide()
    local id=GuildMicroButton:GetNewClubId() or self:GetSelectedClubId()
    if id then
        self:SelectClub(id,true)
        if C_ClubFinder.IsEnabled() then C_ClubFinder.RequestPostingInformationFromClubId(id) end
    end
    self:UpdatePortrait()
    self:RequestSubscribedClubFinderPostingInfo()
    FrameUtil.RegisterFrameForEvents(self,events)
    FrameUtil.RegisterFrameForEvents(self,applicantEvents)
    self:UpdateClubSelection()
    self:UpdateStreamDropdown()
    MainMenuMicroButton_HideAlert(GuildMicroButton)
    UpdateMicroButtons()
    self:UpdateCommunitiesTabs()
    if self.CommunitiesList:IsShown() then self.CommunitiesList:ScrollToClub(self:GetSelectedClubId()) end
    self:RegisterCallback(CommunitiesFrameMixin.Event.MemberListDropdownShown,self.OnMemberListDropdownShown,self)
end
function frame:OnHide()
    PlaySound(SOUNDKIT.IG_CHARACTER_INFO_CLOSE)
    self:CloseActiveDialogs()
    if self.CommunityFinderFrame:IsShown() then self.CommunityFinderFrame:Hide() end
    if self.RecruitmentDialog:IsShown() then HideUIPanel(self.RecruitmentDialog) end
    self.ApplicantList:CancelRefreshTicker()
    C_Club.ClearClubPresenceSubscription()
    C_Club.ClearAutoAdvanceStreamViewMarker()
    C_Club.Flush()
    self:SetFocusedStream(nil,nil)
    FrameUtil.UnregisterFrameForEvents(self,events)
    FrameUtil.UnregisterFrameForEvents(self,applicantEvents)
    UpdateMicroButtons()
    self.GuildFinderFrame:ClearAllCardLists()
    self.CommunityFinderFrame:ClearAllCardLists()
    self:UnregisterCallback(CommunitiesFrameMixin.Event.MemberListDropdownShown,self)
end
function frame:OnEvent(event,id,stream)
    if event=="CLUB_STREAMS_LOADED" or event=="CLUB_STREAM_ADDED" then
        if event=="CLUB_STREAMS_LOADED" then self:StreamsLoadedForClub(id) end
        if id==self:GetSelectedClubId() then
            if not self:GetSelectedStreamForClub(id) then
                if event=="CLUB_STREAMS_LOADED" then stream=C_Club.GetStreams(id)[1].streamId end
                self:SelectStream(id,stream)
            end
            self:UpdateStreamDropdown()
        end
    elseif event=="CLUB_STREAM_REMOVED" then
        local current=self:GetSelectedStreamForClub(id)
        if current and current.streamId==stream then
            local streams=C_Club.GetStreams(id)
            if #streams>0 then self:SelectStream(id,streams[1].streamId) end
        end
        if id==self:GetSelectedClubId() then self:UpdateStreamDropdown() end
    elseif event=="CLUB_ADDED" then
        self:AddNewClubId(id)
        if self.CommunitiesList:IsShown() then
            if not self.ChatEditBox:HasFocus() then self:SelectClub(id) self.CommunitiesList:ScrollToClub(id) end
        elseif not self:GetSelectedClubId() then self:UpdateClubSelection() end
        C_ClubFinder.ResetClubPostingMapCache()
    elseif event=="CLUB_REMOVED" then
        self:SetPrivilegesForClub(id,nil)
        if id==self:GetSelectedClubId() then self:UpdateClubSelection() end
        self:ClearSelectedStreamForClub(id)
        C_ClubFinder.ResetClubPostingMapCache()
    elseif event=="CLUB_UPDATED" then
        self:ValidateDisplayMode()
        if self:GetSelectedClubId()==id then self:UpdateSelectedClubInfo(id) self:UpdatePortrait() end
    elseif event=="CLUB_SELF_MEMBER_ROLE_UPDATED" then
        self:SetPrivilegesForClub(id,id==self:GetSelectedClubId() and C_Club.GetClubPrivileges(id) or nil)
        self:UpdateCommunitiesButtons()
        self:ValidateDisplayMode()
        self.ApplicantList:CommunitiesMemberUpdate()
    elseif event=="STREAM_VIEW_MARKER_UPDATED" then
        if self.StreamDropdown:IsShown() then self.StreamDropdown:UpdateUnreadNotification() end
        if self.CommunitiesListDropdown:IsShown() then self.CommunitiesListDropdown:UpdateUnreadNotification() end
    elseif event=="BN_DISCONNECTED" then HideUIPanel(self)
    elseif event=="PLAYER_GUILD_UPDATE" then
        local guild=C_Club.GetGuildClubId()
        if guild and guild==self:GetSelectedClubId() then
            local p=self.PortraitOverlay
            SetLargeGuildTabardTextures("player",p.TabardEmblem,p.TabardBackground,p.TabardBorder)
        end
        C_ClubFinder.ResetClubPostingMapCache()
    elseif event=="CHANNEL_UI_UPDATE" or event=="UPDATE_CHAT_COLOR" then self:UpdateStreamDropdown()
    elseif event=="GUILD_RENAME_REQUIRED" then
        self:SetNeedsGuildNameChange(id)
        self:ValidateDisplayMode()
    elseif event=="REQUIRED_GUILD_RENAME_RESULT" then
        if id then self:SetNeedsGuildNameChange(GetGuildRenameRequired()) self:ValidateDisplayMode()
        else UIErrorsFrame:AddExternalErrorMessage(ERR_GUILD_NAME_INVALID) end
    elseif event=="CLUB_FINDER_RECRUITS_UPDATED" or event=="CLUB_FINDER_APPLICATIONS_UPDATED" then
        if C_ClubFinder.IsEnabled() then
            local selected=self:GetSelectedClubId()
            if selected then
                self.ApplicantList:BuildList()
                self:HideOrShowNotificationOverlay(selected)
                self:CheckForTutorials()
            end
        else self.RosterTab.NotificationOverlay:Hide() end
    elseif event=="GUILD_ROSTER_UPDATE" then
        if id then C_GuildInfo.GuildRoster() end
        self.ApplicantList:GuildMemberUpdate()
        self:UpdateCommunitiesButtons()
    elseif event=="CLUB_FINDER_RECRUITMENT_POST_RETURNED" then
        if self:GetDisplayMode()==modes.CHAT or self:IsShowingApplicantList() then
            local selected=self:GetSelectedClubId()
            local club=info(selected)
            if club then self:SetClubFinderPostingExpirationText(selected,club.clubType==Enum.ClubType.Guild) end
        end
    elseif event=="CLUB_FINDER_ENABLED_OR_DISABLED" then
        StaticPopup_Show("CLUB_FINDER_ENABLED_DISABLED")
        HideUIPanel(self)
    elseif event=="ADDON_LOADED" and id=="Blizzard_Communities" then
        self:UnregisterEvent("ADDON_LOADED")
        g_clubIdToSeenApplicants=seen
    elseif event=="CLUB_STREAM_SUBSCRIBED" then
        if id==self:GetSelectedClubId() and stream==self:GetSelectedStreamId() then self.Chat:RequestInitialMessages(id,stream) end
    elseif event=="CLUB_FINDER_CAN_WHISPER_APPLICANT" then
        ChatFrameUtil.SendTell(ConcatinateServerNameToPlayerName(id))
    end
end
bind("CommunitiesFrameMixin",frame)
-- Classic embeds the same behavior that Forever gets from RightSideTab.lua.
local tab={}
function tab:OnLoad() self.Icon:SetTexture(self.iconTexture) end
function tab:OnClick()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    self:SetChecked(true)
end
function tab:OnEnter()
    if not self.tooltip then return end
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip:SetText(self.tooltip)
    if self.tooltip2 then GameTooltip:AddLine(self.tooltip2,RED_FONT_COLOR.r,RED_FONT_COLOR.g,RED_FONT_COLOR.b,true) end
    GameTooltip:Show()
end
function tab:OnLeave() GameTooltip:Hide() end
if not era then bind("RightSideTabMixin",tab) end
bind("CommunitiesFrameTabMixin",{
    OnClick=function(self)
        if era then tab.OnClick(self) else RightSideTabMixin.OnClick(self) end
        self:GetParent():SetDisplayMode(self.displayMode)
    end,
    OnLoad=tab.OnLoad,OnEnter=tab.OnEnter,OnLeave=tab.OnLeave,
})
bind("CommunitiesChatTabMixin",{OnLoad=tab.OnLoad,OnEnter=tab.OnEnter,OnLeave=tab.OnLeave,OnClick=function(self,...)
    if IsShiftKeyDown() then
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        Settings.OpenToCategory(Settings.SOCIAL_CATEGORY_ID)
    elseif self:GetParent():IsChatAccessible() then CommunitiesFrameTabMixin.OnClick(self,...)
    else self:SetChecked(false) end
end})

function st.setupCommunitiesFrame(f)
    if st.setupVoiceHeadset then st.setupVoiceHeadset(f.VoiceChatHeadset) end
    f:Hide()
    Mixin(f,TitledPanelMixin,CommunitiesFrameMixin)
    local controls=Mixin(f.CommunitiesControlFrame,CommunitiesControlFrameMixin)
    controls:SetScript("OnShow",controls.OnShow)
    f.GuildFinderFrame=ClubFinderGuildFinderFrame
    f.CommunityFinderFrame=ClubFinderCommunityAndGuildFinderFrame
    if not f.StreamDropdown:IsObjectType("DropdownButton") then
        f.StreamDropdown=CreateFrame("DropdownButton",nil,f,"WowStyle1DropdownTemplate")
    end
    Mixin(f.StreamDropdown,CommunitiesStreamDropdownMixin)
    f.StreamDropdown:OnLoad()
    f:OnLoad()
    f:OnEvent("ADDON_LOADED","Blizzard_Communities")
    for _,script in ipairs({"OnShow","OnHide","OnEvent"}) do f:SetScript(script,f[script]) end
    if st.setupCommunityList then st.setupCommunityList(f) end
    if st.setupGuildNews then st.setupGuildNews(f) end
    if st.setupGuildDetails then st.setupGuildDetails(f) end
    if st.setupGuildPreferences then st.setupGuildPreferences(f) end
end

-- Recruitment notices, moderation alerts, and tutorials.
local alerts={}
function alerts:ClubFinderHyperLinkClicked(id)
    if IsCommunitiesUIDisabledByTrialAccount() then
        UIErrorsFrame:AddMessage(ERR_RESTRICTED_ACCOUNT_TRIAL,RED_FONT_COLOR:GetRGBA())
        return
    end
    if not C_ClubFinder.IsEnabled() then return end
    if not self:IsShown() then ShowUIPanel(self) end
    self.CommunityFinderFrame:ClubFinderOnClickHyperLink(id)
end
function alerts:HideClubFinderPostingExpirationStrings()
    local text=self.PostingExpirationText
    text.ExpirationTimeText:Hide()
    text.DaysUntilExpire:Hide()
    text.ExpiredText:Hide()
    text.InfoButton:Hide()
end
function alerts:ClubFinderPostingHasActiveFlag(id,flag)
    for _,value in ipairs(C_ClubFinder.GetStatusOfPostingFromClubId(id)) do if value==flag then return true end end
    return false
end
function alerts:SetClubFinderPostingExpirationText(id,guild)
    local text=self.PostingExpirationText
    self:HideClubFinderPostingExpirationStrings()
    if not C_ClubFinder.IsEnabled() or guild and not officer() or not guild and not leader(C_Club.GetMemberInfoForSelf(id)) then
        text:Hide()
        return
    end
    text:Show()
    local days=ClubFinderGetClubPostingExpirationTime(id)
    if C_ClubFinder.HasPostingBeenDelisted(id) then
        text.ExpiredText:SetText(guild and CLUB_FINDER_GUILD_POSTING_REMOVED_TEXT_SRRS or CLUB_FINDER_COMMUNITY_POSTING_REMOVED_TEXT_SRRS)
        local club=info(id)
        local isGuild=club and club.clubType==Enum.ClubType.Guild
        local kind=isGuild and CLUB_FINDER_TYPE_GUILD or club and club.clubType==Enum.ClubType.Character and CLUB_FINDER_COMMUNITY_TYPE
        local flags=Enum.ClubFinderClubPostingStatusFlags
        local banned=C_ClubFinder.IsPostingBanned(id)
        local description=club and self:ClubFinderPostingHasActiveFlag(id,flags.ForceDescriptionChange)
        local rename=club and (isGuild and self:GetNeedsGuildNameChange() or self:ClubFinderPostingHasActiveFlag(id,flags.ForceNameChange))
        if banned and kind then text.InfoButton.tooltipText=CLUB_FINDER_BANNED_POSTING_WARNING:format(kind)
        elseif rename and kind then text.InfoButton.tooltipText=ERR_CLUB_FINDER_ERROR_TYPE_FLAGGED_RENAME:format(kind)
        elseif description then text.InfoButton.tooltipText=CLUB_FINDER_GUILD_POSTING_ALERT_REMOVED_DESC end
        text.ExpiredText:Show()
        text.InfoButton:SetShown(rename or banned or description)
    elseif days and days>0 then
        text.ExpirationTimeText:SetText(guild and GUILD_FINDER_POSTING_GOING_TO_EXPIRE or COMMUNITY_FINDER_POSTING_EXPIRE_SOON)
        text.DaysUntilExpire:SetText(CLUB_FINDER_DAYS_UNTIL_EXPIRE:format(days))
        local color=days>5 and HIGHLIGHT_FONT_COLOR or RED_FONT_COLOR
        text.DaysUntilExpire:SetTextColor(color:GetRGB())
        text.ExpirationTimeText:Show()
        text.DaysUntilExpire:Show()
    elseif days then
        text.ExpiredText:SetText(guild and GUILD_FINDER_POSTING_EXPIRED or COMMUNITY_FINDER_POSTING_EXPIRED)
        text.ExpiredText:Show()
    end
end
function alerts:HideAllReportFramesExcept(except)
    for _,report in ipairs(self.ReportFrames) do if report~=except then report:Hide() end end
end
function alerts:GetDisplayableReportFrame(id)
    local club=C_Club.GetClubInfo(id)
    if not club then return end
    local guild=club.clubType==Enum.ClubType.Guild
    local flags=Enum.ClubFinderClubPostingStatusFlags
    local rename=self:ClubFinderPostingHasActiveFlag(id,flags.ForceNameChange)
    local manage=IsGuildLeader() or (era or C_Discord.IsEnabled()) and C_GuildInfo.IsGuildOfficer()
    if guild and manage and (rename or self:GetNeedsGuildNameChange()) then return self.GuildNameChangeFrame end
    if not C_ClubFinder.GetRecruitingClubInfoFromClubID(id) or not C_ClubFinder.IsEnabled() or C_ClubFinder.IsPostingBanned(id) then return end
    local description=self:ClubFinderPostingHasActiveFlag(id,flags.ForceDescriptionChange)
    if guild and manage and description then return self.GuildPostingChangeFrame end
    if club.clubType==Enum.ClubType.Character and self:HasCommunityFinderPermissions(id,club) then
        if description then return self.CommunityPostingChangeFrame end
        if rename then return self.CommunityNameChangeFrame end
    end
end
function alerts:ShowGuildNameAlertFrame(text)
    self.GuildNameAlertFrame.Alert:SetText(text)
    self.GuildNameAlertFrame:SetShown(true)
end
function alerts:DisplayReportedAlerts(id)
    if not id then return end
    local report=self:GetDisplayableReportFrame(id)
    self:HideAllReportFramesExcept(report)
    if not report then return end
    local banner=self.GuildNameAlertFrame
    local gm=IsGuildLeader()
    if banner.topAnchored==nil then banner.topAnchored=not gm end
    if report==self.GuildNameChangeFrame then
        report.GMText:SetText(gm and GUILD_NAME_ALERT_GM_HELP or GUILD_NAME_ALERT_MEMBER_HELP)
        report.EditBox:SetShown(gm)
        report.Button:SetShown(gm)
        report.RenameText:SetShown(gm)
        self:ShowGuildNameAlertFrame(GUILD_NAME_ALERT)
    elseif report==self.CommunityNameChangeFrame then self:ShowGuildNameAlertFrame(CLUB_FINDER_COMMUNITY_NAME_CHANGE_ALERT)
    elseif report==self.GuildPostingChangeFrame then self:ShowGuildNameAlertFrame(CLUB_FINDER_GUILD_POSTING_ALERT)
    elseif report==self.CommunityPostingChangeFrame then self:ShowGuildNameAlertFrame(CLUB_FINDER_COMMUNITY_POSTING_ALERT) end
    report:ClearAllPoints()
    if self:GetDisplayMode()==modes.MINIMIZED then
        report:SetPoint("TOPLEFT",self.Inset,"TOPRIGHT",3,-3)
        report:SetPoint("BOTTOMRIGHT",self.Inset,"BOTTOMLEFT",0,5)
    else
        report:SetPoint("TOPLEFT",self.CommunitiesList,"TOPRIGHT",24,-40)
        report:SetPoint("BOTTOMRIGHT",self.Inset,"BOTTOMRIGHT",0,0)
    end
    local top=banner.topAnchored
    banner:ClearAllPoints()
    if top then banner:SetPoint("BOTTOM",self,"TOP") else banner:SetPoint("TOP",report,"TOP",0,-24) end
    report:SetShown(not top)
    banner.Alert:ClearAllPoints()
    banner.Alert:SetFontObject(top and GameFontHighlight or GameFontHighlightMedium)
    banner.Alert:SetPoint(top and "BOTTOM" or "CENTER",banner,"CENTER",0,0)
    banner.Alert:SetWidth(top and 190 or 220)
    banner:SetSize(top and 256 or 300,top and 60 or 40)
    banner:SetEnabled(top)
    banner.ClickText:SetShown(top)
end
local function tutorial(self,button,text,flag,check,right)
    local tip={text=text,buttonStyle=HelpTip.ButtonStyle.Close,cvarBitfield="closedInfoFrames",bitfieldFlag=flag,
        targetPoint=right and HelpTip.Point.RightEdgeCenter or HelpTip.Point.BottomEdgeCenter,offsetX=-4,
        useParentStrata=check,checkCVars=check}
    return HelpTip:Show(self,tip,button)
end
function alerts:ShowClubFinderApplicantListBreadcrumbForLeader()
    tutorial(self,self.RosterTab,CLUB_FINDER_TUTORIAL_ROSTER,LE_FRAME_TUTORIAL_CLUB_FINDER_NEW_APPLICANTS_GUILD_LEADER,nil,true)
end
function alerts:ShowClubFinderApplicantListTutorialForLeader()
    local dropdown=self:IsGuildSelected() and self.GuildMemberListDropdown or self.CommunityMemberListDropdown
    tutorial(self,dropdown,CLUB_FINDER_TUTORIAL_APPLICANT_LIST,LE_FRAME_TUTORIAL_CLUB_FINDER_NEW_APPLICANTS_GUILD_LEADER)
end
local function settingsButton(self,guild)
    local controls=self.CommunitiesControlFrame
    return guild and controls.GuildRecruitmentButton or controls.CommunitiesSettingsButton
end
function alerts:TryShowClubFinderRecruitmentTutorialForLeader(guild)
    if not guild and not self:IsCharacterCommunitySelected() then return false end
    local flag=guild and LE_FRAME_TUTORIAL_CLUB_FINDER_NEW_GUILD_LEADER or LE_FRAME_TUTORIAL_CLUB_FINDER_NEW_COMMUNITY_LEADER
    return tutorial(self,settingsButton(self,guild),CLUB_FINDER_TUTORIAL_POSTING,flag,true)
end
function alerts:TryShowCrossFactionCommunitiesTutorialForLeader()
    if not self:IsCharacterCommunitySelected() then return false end
    return tutorial(self,settingsButton(self,false),CROSS_FACTION_COMMUNITIES_HELPTIP,LE_FRAME_TUTORIAL_CROSS_FACTION_COMMUNITY,true)
end
function alerts:TryShowClubFinderLanguageFilterTutorialForLeader(guild)
    if not guild and not self:IsCharacterCommunitySelected() then return false end
    return tutorial(self,settingsButton(self,guild),CLUB_FINDER_TUTORIAL_LANGUAGE_FILTER,LE_FRAME_TUTORIAL_CLUB_FINDER_NEW_LANGUAGE_FILTER,true)
end
function alerts:TryShowClubFinderLinkTutorialForLeader()
    return tutorial(self,self.InviteButton,CLUB_FINDER_TUTORIAL_GUILD_LINK,LE_FRAME_TUTORIAL_CLUB_FINDER_LINKING,true)
end
local function hideTip(self,text)
    if HelpTip:IsShowing(self,text) then HelpTip:Hide(self,text) end
end
function alerts:CheckForTutorials()
    if not C_ClubFinder.IsEnabled() or self.CommunitiesList:IsShown() then return end
    local guild=self:IsGuildSelected()
    local group=guild or self:IsCharacterCommunitySelected()
    if group and not self:HasInvitationPrivilegesForSelectedClub() then return end
    local id,mode=self:GetSelectedClubId(),self:GetDisplayMode()
    local chat=mode==modes.CHAT
    if (chat or mode==modes.ROSTER or mode==modes.GUILD_BENEFITS or mode==modes.GUILD_INFO)
        and self:SelectedClubHasApplicants() and not GetCVarBitfield("closedInfoFrames",LE_FRAME_TUTORIAL_CLUB_FINDER_NEW_APPLICANTS_GUILD_LEADER) then
        if mode==modes.ROSTER then self:ShowClubFinderApplicantListTutorialForLeader()
        else self:ShowClubFinderApplicantListBreadcrumbForLeader() end
        return
    end
    local settings=chat and settingsButton(self,false):IsShown()
    if settings and group then
        if self:TryShowCrossFactionCommunitiesTutorialForLeader() then hideTip(self,CLUB_FINDER_TUTORIAL_GUILD_LINK) return end
    else hideTip(self,CROSS_FACTION_COMMUNITIES_HELPTIP) end
    if settings or chat and settingsButton(self,true):IsShown() then
        local posting=C_ClubFinder.GetRecruitingClubInfoFromClubID(id)
        if posting then
            if not posting.localeSet and self:TryShowClubFinderLanguageFilterTutorialForLeader(guild) then return end
        elseif self:TryShowClubFinderRecruitmentTutorialForLeader(guild) then hideTip(self,CLUB_FINDER_TUTORIAL_GUILD_LINK) return end
    else hideTip(self,CLUB_FINDER_TUTORIAL_POSTING) end
    if chat and self.InviteButton:IsShown() and guild and id and C_ClubFinder.RequestPostingInformationFromClubId(id) then
        if self:TryShowClubFinderLinkTutorialForLeader() then hideTip(self,CLUB_FINDER_TUTORIAL_POSTING) end
    else hideTip(self,CLUB_FINDER_TUTORIAL_GUILD_LINK) end
end
bind("CommunitiesFrameMixin",alerts)

local function resize(button,mini)
    local f=button:GetParent()
    if mini then f:SetDisplayMode(modes.MINIMIZED)
    elseif f:GetDisplayMode()==modes.MINIMIZED then f:SetDisplayMode(f.defaultMode or modes.CHAT) end
    f:ValidateDisplayMode()
    f:SetSize(mini and 322 or 814,mini and 406 or 426)
    local chat=f.Chat
    if mini then
        chat:SetPoint("TOPLEFT",f,"TOPLEFT",13,-67)
        chat:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-35,36)
    else
        chat:SetPoint("TOPLEFT",f.CommunitiesList,"TOPRIGHT",31,-44)
        chat:SetPoint("BOTTOMRIGHT",f.MemberList,"BOTTOMLEFT",-32,28)
    end
    chat.ScrollBar:SetPoint("TOPLEFT",chat.MessageFrame,"TOPRIGHT",mini and 13 or 15,mini and 0 or 1)
    chat.ScrollBar:SetPoint("BOTTOMLEFT",chat.MessageFrame,"BOTTOMRIGHT",mini and 13 or 10,mini and -4 or -25)
    chat.InsetFrame:SetShown(not mini)
    f.ChatEditBox:ClearAllPoints()
    f.StreamDropdown:ClearAllPoints()
    if mini then
        f.ChatEditBox:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",10,0)
        f.ChatEditBox:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-12,0)
        f.StreamDropdown:SetPoint("LEFT",f.CommunitiesListDropdown,"RIGHT",10,0)
        f.StreamDropdown:SetWidth(115)
        ButtonFrameTemplateMinimizable_HidePortrait(f)
    else
        f.ChatEditBox:SetPoint("TOPLEFT",chat,"BOTTOMLEFT",-4,-4)
        f.ChatEditBox:SetPoint("TOPRIGHT",chat,"BOTTOMRIGHT",3,-4)
        f.StreamDropdown:SetPoint("TOPLEFT",195,-31)
        f.StreamDropdown:SetWidth(160)
        ButtonFrameTemplateMinimizable_ShowPortrait(f)
    end
    f.PortraitOverlay:SetShown(not mini)
    f.VoiceChatHeadset:SetPoint("TOPRIGHT",mini and -10 or -180,-26)
    UpdateUIPanelPositions()
end
local function toggleFinder(guild)
    if Kiosk.IsEnabled() or DISALLOW_FRAME_TOGGLING or UnitFactionGroup("player")=="Neutral" then return end
    ToggleCommunitiesFrame()
    local f=CommunitiesFrame
    if not f:IsShown() then return end
    f:SetDisplayMode(guild and modes.GUILD_FINDER or modes.COMMUNITY_FINDER)
    f.GuildFinderFrame.isGuildType=guild
    f.GuildFinderFrame.selectedTab=1
    f.GuildFinderFrame:UpdateType()
    f:SelectClub(nil)
    f.Inset:Hide()
end
bind(nil,{
    CommunitiesFrameMaximizeMinimizeButton_OnLoad=function(button)
        button:SetOnMaximizedCallback(function(b) resize(b,false) end)
        button:SetOnMinimizedCallback(function(b) resize(b,true) end)
        button:SetMinimizedCVar("miniCommunitiesFrame")
    end,
    CommunitiesFrame_ShouldDisplayPersonalAchievements=function() return true end,
    ToggleGuildFinder=function() toggleFinder(true) end,
    ToggleCommunityFinder=function() toggleFinder(false) end,
    ToggleCommunitiesFrame=function()
        if not Kiosk.IsEnabled() and not DISALLOW_FRAME_TOGGLING then ToggleFrame(CommunitiesFrame) end
    end,
})
