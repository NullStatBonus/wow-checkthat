-- Blizzard_BNet, Blizzard_SocialToast, Blizzard_FrameXML AlertFrames,
-- Blizzard_ChatFrameBase ChatAlertFrameMixin and Blizzard_SharedXML AlertFrameIntrinsic.
local st,installed,era=...
if not rawget(_G,"BNToastMixin") then return end
local function bind(name,methods)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_socialtoast.lua"
            installed[#installed+1]=path
        end
    end
end
local frame,sub,container,chat={},{},{},{}
function frame:SetAlertContainer(c) self.alertContainer=c end
function frame:GetAlertContainer() return self.alertContainer end
function frame:OnManagedAlertFrameVisibilityChanged()
    local c=self:GetAlertContainer()
    if c then c:UpdateAnchors() end
end
function frame:OnPostShow() self:OnManagedAlertFrameVisibilityChanged() end
frame.OnPostHide=frame.OnPostShow
function frame:ManagesOwnOutroAnimation() return not self.externallyManagedOutroAnimation end
function frame:SetExternallyManagedOutroAnimation(v) self.externallyManagedOutroAnimation=v end
bind("ContainedAlertFrameMixin",frame)
sub.SetAlertContainer,sub.GetAlertContainer=frame.SetAlertContainer,frame.GetAlertContainer
function sub:ContainFrame(f) f:SetAlertContainer(self:GetAlertContainer()) end
function sub:OnLoad(f) self:ContainFrame(f) end
bind("ContainedAlertSubSystemMixin",sub)
function sub:OnLoad(f)
    ContainedAlertSubSystemMixin.OnLoad(self,f)
    self.anchorFrame=f
end
function sub:CheckQueuedAlerts() end
function sub:AdjustAnchors(previous)
    return self.anchorFrame:IsShown() and self.anchorFrame or previous
end
bind("AlertFrameExternallyAnchoredMixin",sub)
function sub:AdjustAnchors(previous)
    local f=self.anchorFrame
    if not f:IsShown() then return previous end
    local point,relative=f:GetAlertContainer():GetPointsForJustification(previous)
    f:ClearAllPoints()
    f:SetPoint(point,previous,relative,0,0)
    if f.OnAlertAnchorUpdated then f:OnAlertAnchorUpdated() end
    return f
end
bind("AlertFrameAutoAnchoredMixin",sub)
for _,name in ipairs({"AlertFrameExternallyAnchoredMixin","AlertFrameAutoAnchoredMixin"}) do
    st.clientHooks[name..".CheckQueuedAlerts"]=true
end
function container:AddExternallyAnchoredSubSystem(f)
    return self:AddAlertFrameSubSystem(self:CreateSubSystem(AlertFrameExternallyAnchoredMixin,f))
end
function container:AddAutoAnchoredSubSystem(f)
    return self:AddAlertFrameSubSystem(self:CreateSubSystem(AlertFrameAutoAnchoredMixin,f))
end
function container:SetJustification(j)
    if self.justification~=j then self.justification=j;self:UpdateAnchors() end
end
function container:GetJustification() return self.justification or "CENTER" end
local suffix={LEFT="LEFT",CENTER="",RIGHT="RIGHT"}
function container:GetPointsForJustification(previous)
    local side=suffix[self:GetJustification()]
    return "BOTTOM"..side,(previous==self and "BOTTOM" or "TOP")..side
end
function container:BlockLeftClickingAlerts(reason) self.reasonsToBlockLeftClickingAlerts[reason]=true end
function container:UnblockLeftClickingAlerts(reason) self.reasonsToBlockLeftClickingAlerts[reason]=nil end
function container:IsLeftClickingAlertsBlocked() return next(self.reasonsToBlockLeftClickingAlerts)~=nil end
bind("AlertContainerMixin",container)
function chat:OnLoad()
    AlertContainerMixin.OnLoad(self)
    self:SetJustification("LEFT")
    self:SetWidth(DEFAULT_CHAT_FRAME.buttonFrame:GetWidth())
    self:SetPoint("BOTTOMLEFT",DEFAULT_CHAT_FRAME.buttonFrame,"TOPLEFT",0,27)
end
function chat:SetChatButtonSide(side)
    if side=="left" or side=="right" then self:SetJustification(side:upper()) end
end
bind("ChatAlertFrameMixin",chat)
local g={}
function g.AlertFrame_SetDuration(f,duration) f.duration=duration end
function g.AlertFrame_PauseOutAnimation(f) f.waitAndAnimOut:Stop() end
function g.AlertFrame_PlayOutAnimation(f,delay)
    f.waitAndAnimOut.animOut:SetStartDelay(delay or 1)
    f.waitAndAnimOut:Play()
end
function g.AlertFrame_ResumeOutAnimation(f)
    if f:ManagesOwnOutroAnimation() then AlertFrame_PlayOutAnimation(f,1) end
end
function g.AlertFrame_PlayIntroAnimation(f)
    f.animIn:Play()
    if f.glow then
        if f.glow.suppressGlow then f.glow:Hide()
        else f.glow:Show();f.glow.animIn:Play() end
    end
    if f.shine then f.shine:Show();f.shine.animIn:Play() end
end
function g.AlertFrame_PlayOutroAnimation(f)
    AlertFrame_PauseOutAnimation(f)
    if not f:IsMouseOver() then AlertFrame_PlayOutAnimation(f,f.duration or 4) end
end
function g.AlertFrame_PlayAnimations(f)
    AlertFrame_PlayIntroAnimation(f)
    if f:ManagesOwnOutroAnimation() then AlertFrame_PlayOutroAnimation(f) end
end
function g.AlertFrame_ShowNewAlert(f)
    f:Show()
    AlertFrame_PlayAnimations(f)
end
function g.AlertFrame_OnClick(f,button)
    if button=="RightButton" then
        f.animIn:Stop()
        if f.glow then f.glow.animIn:Stop() end
        if f.shine then f.shine.animIn:Stop() end
        f.waitAndAnimOut:Stop()
        f:Hide()
        return true
    end
    return not era and f:GetAlertContainer():IsLeftClickingAlertsBlocked()
end
bind(nil,g)
local close,social={},{ }
function close:OnClick() self:GetParent():Hide() end
function close:OnEnter() self:GetParent():OnEnter() end
function close:OnLeave() self:GetParent():OnLeave() end
function social:OnEnter() AlertFrame_PauseOutAnimation(self) end
function social:OnLeave() AlertFrame_ResumeOutAnimation(self) end
bind("DefaultAnimOutMixin",{OnFinished=close.OnClick})
bind("SocialToastCloseButtonMixin",close)
bind("SocialToastMixin",social)

local toast,time={},{}
local ONLINE,OFFLINE,BROADCAST,PENDING,INVITE,CLUB,FINDER=1,2,3,4,5,6,7
local function anchor(f,priority)
    if era or ChatAlertFrame then
        local system=ChatAlertFrame:AddAutoAnchoredSubSystem(f)
        ChatAlertFrame:SetSubSystemAnchorPriority(system,priority)
    end
end
function toast:OnLoad()
    self.BNToastEvents={
        showToastOnline={"BN_FRIEND_ACCOUNT_ONLINE"},showToastOffline={"BN_FRIEND_ACCOUNT_OFFLINE"},
        showToastClubInvitation={"CLUB_INVITATION_ADDED_FOR_SELF"},showToastBroadcast={"BN_CUSTOM_MESSAGE_CHANGED"},
        showToastFriendRequest={"BN_FRIEND_INVITE_ADDED","BN_FRIEND_INVITE_LIST_INITIALIZED"},
    }
    self.BNToasts={}
    self.DoubleLine:SetSpacing(3)
    self:RegisterEvent("VARIABLES_LOADED")
    self:RegisterEvent("BN_DISCONNECTED")
    self:RegisterEvent("BN_BLOCK_FAILED_TOO_MANY")
    if not era then self:RegisterEvent("CLUB_FINDER_APPLICANT_INVITE_RECIEVED") end
    anchor(self,1)
end
function toast:OnEvent(event,data,companion)
    if event=="BN_DISCONNECTED" then self:ClearToasts()
    elseif event=="BN_BLOCK_FAILED_TOO_MANY" then self:BlockFailed(data)
    elseif event=="BN_FRIEND_ACCOUNT_ONLINE" or event=="BN_FRIEND_ACCOUNT_OFFLINE" then
        if era or not companion then self:AddToast(event=="BN_FRIEND_ACCOUNT_ONLINE" and ONLINE or OFFLINE,data) end
    elseif event=="BN_CUSTOM_MESSAGE_CHANGED" then self:OnCustomMessageChanged(data)
    elseif event=="BN_FRIEND_INVITE_ADDED" then self:AddToast(INVITE)
    elseif event=="CLUB_INVITATION_ADDED_FOR_SELF" then self:AddToast(CLUB,data)
    elseif event=="BN_FRIEND_INVITE_LIST_INITIALIZED" then self:AddToast(PENDING,data)
    elseif event=="VARIABLES_LOADED" then self:OnVariablesLoaded()
    elseif not era and event=="CLUB_FINDER_APPLICANT_INVITE_RECIEVED" then
        for _,guid in ipairs(data) do
            if not C_ClubFinder.DoesPlayerBelongToClubFromClubGUID(guid) then
                local info=C_ClubFinder.GetRecruitingClubInfoFromFinderGUID(guid)
                local status=C_ClubFinder.GetPlayerClubApplicationStatus(info.clubFinderGUID)
                if status and status==Enum.PlayerClubRequestStatus.Approved then self:AddToast(FINDER,info) end
            end
        end
    end
end
function toast:BlockFailed(kind)
    if kind=="RID" or kind=="CID" then StaticPopup_Show("BN_BLOCK_FAILED_TOO_MANY_"..kind) end
end
function toast:OnCustomMessageChanged(id) if id then self:AddToast(BROADCAST,id) end end
function toast:OnVariablesLoaded()
    AlertFrame_SetDuration(self,GetCVar("toastDuration"))
    self:SetToastsEnabled(GetCVarBool("showToastWindow"))
end
local function register(self,events,enabled)
    for _,event in pairs(events) do
        if enabled then self:RegisterEvent(event) else self:UnregisterEvent(event) end
    end
end
function toast:EnableToasts()
    for key,events in pairs(self.BNToastEvents) do if GetCVarBool(key) then register(self,events,true) end end
end
function toast:DisableToasts()
    self:ClearToasts()
    self:Hide()
    for _,events in pairs(self.BNToastEvents) do register(self,events,false) end
end
function toast:UpdateToastEvent(key,value)
    if GetCVarBool("showToastWindow") then register(self,self.BNToastEvents[key],value=="1") end
end
function toast:SetToastsEnabled(enabled)
    if enabled then self:EnableToasts() else self:DisableToasts() end
end
function toast:ClearToasts() wipe(self.BNToasts) end
function toast:CheckShowToast() if #self.BNToasts>0 then self:ShowToast() end end
function toast:OnHide() self:CheckShowToast() end
function toast:RemoveToast(kind,data)
    for i,t in ipairs(self.BNToasts) do
        if t.toastType==kind and t.toastData==data then table.remove(self.BNToasts,i);break end
    end
end
function toast:AddToast(kind,data)
    self:RemoveToast(kind,data)
    table.insert(self.BNToasts,{toastType=kind,toastData=data})
    self:ShowToast()
end
function toast:OnEnter()
    AlertFrame_PauseOutAnimation(self)
    if self.toastType==BROADCAST and self.BottomLine:IsTruncated() then
        self.TooltipFrame.Text:SetText(self.BottomLine:GetText())
        self.TooltipFrame:Show()
    end
end
function toast:OnLeave()
    AlertFrame_ResumeOutAnimation(self)
    self.TooltipFrame:Hide()
end
local function account(id)
    if not era then return C_BattleNet.GetAccountInfoByID(id) end
    local _,name,tag,_,character,_,client,_,_,_,_,message=BNGetFriendInfoByID(id)
    if name then return {accountName=name,battleTag=tag,customMessage=message,
        gameAccountInfo={characterName=character,clientProgram=client}} end
end
function toast:OnClick()
    local kind,data=self.toastType,self.toastData
    self:Hide()
    if kind==INVITE or kind==PENDING then
        if not era and SocialUIControl and SocialUIControl.IsEnabled() then
            SocialUIControl.OpenToTab(SocialUITabType.FriendRequests)
        else
            if not FriendsFrame:IsShown() then ToggleFriendsFrame(FRIEND_TAB_FRIENDS) end
            if GetCVarBool("friendInvitesCollapsed") then FriendsListFrame_ToggleInvites() end
            if era then FriendsTabHeaderTab1:Click() else FriendsTabHeader:SelectTab(FriendsTabHeader.friendsTabID) end
        end
    elseif kind==ONLINE or kind==BROADCAST then
        local info=account(data)
        if info then ChatFrameUtil.SendBNetTell(info.accountName) end
    elseif kind==CLUB then
        ShowUIPanel(CommunitiesFrame)
        CommunitiesFrame:SelectClub(data.club.clubId)
    end
end
local function color(line,c) line:SetTextColor(c.r,c.g,c.b) end
local function characterLine(line,info)
    local game=info.gameAccountInfo
    if era then
        if not info.battleTag then return end
        local name=BNet_GetValidatedCharacterName(game.characterName,info.battleTag,game.clientProgram)
        line:SetFormattedText(BNet_GetClientEmbeddedAtlas(game.clientProgram,14,14,0,-1)..(name or ""))
        color(line,FRIENDS_BNET_NAME_COLOR)
    else
        C_Texture.GetTitleIconTexture(game.clientProgram,Enum.TitleIconVersion.Small,function(ok,texture)
            if ok then
                line:SetFormattedText(BNet_GetValidatedCharacterNameWithClientEmbeddedTexture(
                    game.characterName,info.battleTag,texture,32,32,10))
                color(line,FRIENDS_BNET_NAME_COLOR)
            end
        end,game.subIcon)
    end
    line:Show()
end
function toast:ShowToast()
    local item=table.remove(self.BNToasts,1)
    local kind,data=item.toastType,item.toastData
    local top,mid,bot,both=self.TopLine,self.MiddleLine,self.BottomLine,self.DoubleLine
    top:Hide();mid:Hide();bot:Hide();both:Hide()
    if kind==INVITE or kind==PENDING then
        self.IconTexture:SetTexCoord(.75,1,0,.5)
        both:Show()
        if kind==INVITE then both:SetText(BN_TOAST_NEW_INVITE);both:SetMaxLines(0)
        else both:SetFormattedText(BN_TOAST_PENDING_INVITES,data) end
    elseif kind==ONLINE or kind==OFFLINE then
        local info=account(data)
        if not info then return end
        if kind==ONLINE then characterLine(mid,info) end
        self.IconTexture:SetTexCoord(0,.25,.5,1)
        top:Show()
        local name=FRIENDS_BNET_NAME_COLOR:WrapTextInColorCode(info.accountName)
        if kind==ONLINE then
            top:SetText(name)
            bot:Show()
            bot:SetText(FRIENDS_GRAY_COLOR:WrapTextInColorCode(BN_TOAST_ONLINE))
        else
            top:SetFormattedText(name)
            bot:Show()
            bot:SetText(BN_TOAST_OFFLINE)
            color(bot,FRIENDS_GRAY_COLOR)
        end
    elseif kind==BROADCAST then
        local info=account(data)
        if not info or info.customMessage=="" or (era and not info.customMessage) then return end
        BNToastFrameIconTexture:SetTexCoord(0,.25,0,.5)
        top:Show();top:SetText(info.accountName);color(top,FRIENDS_BNET_NAME_COLOR)
        bot:Show();bot:SetText(info.customMessage);color(bot,FRIENDS_GRAY_COLOR)
    elseif kind==CLUB or (not era and kind==FINDER) then
        self.IconTexture:SetTexCoord(.5,.75,0,.5)
        both:Show()
        local club=kind==CLUB and data.club or data
        local bnet=era or (kind==CLUB and club.clubType==Enum.ClubType.BattleNet)
        both:SetText(BN_TOAST_NEW_CLUB_INVITATION:format((bnet and BATTLENET_FONT_COLOR or NORMAL_FONT_COLOR):WrapTextInColorCode(club.name)))
        both:SetMaxLines(2)
    end
    local tall=mid:IsShown() and bot:IsShown()
    bot:SetPoint("TOPLEFT",tall and mid or top,"BOTTOMLEFT",0,-4)
    self:SetHeight(tall and 63 or 50)
    PlaySound(SOUNDKIT.UI_BNET_TOAST)
    self.toastType,self.toastData=kind,data
    AlertFrame_ShowNewAlert(self)
end
bind("BNToastMixin",toast)
function time:OnLoad()
    self:RegisterEvent("SESSION_TIME_ALERT")
    anchor(self,2)
end
function time:OnEvent(_,ms) if not self:IsShown() then self:Start(ms) end end
function time:Start(ms)
    self:SetExternallyManagedOutroAnimation(true)
    AlertFrame_ShowNewAlert(self)
    self.timer=ms/1000
end
function time:OnUpdate(elapsed)
    if self.timer then
        self.timer=self.timer-elapsed
        if self.timer<0 then
            self:SetExternallyManagedOutroAnimation(false)
            AlertFrame_PlayOutroAnimation(self)
            self.timer=nil
        end
    end
    self.Text:SetFormattedText(TIME_PLAYED_ALERT,SecondsToTime(GetSessionTime(),true,true))
    self:SetHeight(self.Text:GetStringHeight()+20)
end
bind("BNetTimeAlertMixin",time)
