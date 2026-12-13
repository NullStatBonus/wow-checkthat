-- Forever Blizzard_RecruitAFriend and the shared SocialUI controls it inherits.
local st,installed,era=...
if era or not rawget(_G,"RecruitAFriendFrameMixin") then return end
local function empty() end
local function bind(name,methods)
    local target=name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_recruitfriend.lua"
            installed[#installed+1]=path
            if fn==empty then
                st.clientHooks=st.clientHooks or {}
                st.clientHooks[path]=true
            end
        end
    end
end
local function raf(name,methods) bind("RecruitAFriend"..name.."Mixin",methods) end

-- Blizzard_SocialUIShared/SocialUIUtil.lua and SocialUISharedTemplates.lua.
local preview={}
function preview:OnLoad() self.TemplateRegistrations,self.TemplateExtentCache={},{} end
function preview:RegisterTemplateForExtentPreview(name,calculator)
    if self.TemplateRegistrations[name] then return end
    local info=C_XMLUtil.GetTemplateInfo(name)
    if not info then return end
    local r={baseHeightCalculator=calculator}
    for _,pair in ipairs(info.keyValues or {}) do
        local k,v=pair.key,pair.value
        if k=="baseHeight" then r[k]=tonumber(v) or 0
        elseif k=="scaleWeight" then r[k]=tonumber(v) or 1
        elseif k=="useScaleWeight" or k=="useScaleWeightForHeight" then r[k]=v=="true" end
    end
    self.TemplateRegistrations[name]=r
    self.TemplateExtentCache[name]=self:CalculateTemplateExtent(name)
end
function preview:RegisterScrollableTemplatesForExtentPreview(templates)
    for _,entry in ipairs(templates) do
        if type(entry)=="table" then self:RegisterTemplateForExtentPreview(entry.template,entry.baseHeightCalculator)
        else self:RegisterTemplateForExtentPreview(entry) end
    end
end
function preview:CalculateTemplateExtent(name)
    local r=self.TemplateRegistrations[name]
    if not r then return 0 end
    local height=r.baseHeight
    if r.baseHeightCalculator then height=r.baseHeightCalculator() end
    if not height then return 0 end
    if r.useScaleWeightForHeight then return TextSizeManager:GetScaledValueWeighted(height,r) end
    return TextSizeManager:GetScaledValue(height)
end
function preview:ClearTemplateExtentCache() wipe(self.TemplateExtentCache) end
function preview:GetTemplateExtent(name)
    if not self.TemplateExtentCache[name] and self.TemplateRegistrations[name] then
        self.TemplateExtentCache[name]=self:CalculateTemplateExtent(name)
    end
    return self.TemplateExtentCache[name] or 0
end
bind("SocialUIScrollableElementExtentPreviewerMixin",preview)

-- Blizzard_FrameXMLUtil/Mainline/RAFUtil.lua
local version=Enum.RecruitAFriendRewardsVersion
bind("RAFUtil",{
    DoesRAFVersionUseLegacyArt=function(v) return v==version.VersionTwo end,
    GetTextureKitForRAFVersion=function(v)
        if v==version.VersionTwo then return "V2" elseif v==version.VersionThree then return "V3" end
    end,
    GetColorForRAFVersion=function(v)
        if v==version.VersionTwo then return RAF_VERSION_TWO_COLOR elseif v==version.VersionThree then return RAF_VERSION_THREE_COLOR end
    end,
})

-- RecruitAFriendFrame.lua. All RAF panels use the same account limits and active view.
local maxRecruits,maxMonths,maxUses,days=0,0,0,0
local function active()
    local social=SocialUIFrame and SocialUIFrame.RecruitAFriendFrame
    return social and C_SocialUI.IsSystemEnabled() and social or RecruitAFriendFrame
end
local system={GetRecruitAFriendFrame=active,GetRecruitAFriendRewardsFrame=function() return RecruitAFriendRewardsFrame end}
raf("System",system)
local function kit(f,v,regions)
    SetupTextureKitOnRegions(RAFUtil.GetTextureKitForRAFVersion(v),f,regions,TextureKitConstants.SetVisibility,TextureKitConstants.UseAtlasSize)
end
local function background(f,v,watermark,picture)
    f.Background:SetAtlas(RAFUtil.DoesRAFVersionUseLegacyArt(v) and f.legacyBackgroundAtlas or f.backgroundAtlas,TextureKitConstants.UseAtlasSize)
    kit(f,v,{Watermark=watermark,Picture=picture})
end
local frame={UpdateScrollBox=empty}
for k,fn in pairs(CallbackRegistryMixin) do
    if type(fn)=="function" and fn~=st.generated["CallbackRegistryMixin."..k] then frame[k]=fn end
end
local events={"NewRewardTabSelected","RewardsListOpened","RewardsListClosed"}
function frame:OnLoad()
    self:SetRAFSystemEnabled(C_RecruitAFriend.IsSystemEnabled())
    self:SetRAFRecruitingEnabled(C_RecruitAFriend.IsRecruitingEnabled())
    for _,e in ipairs({"RAF_SYSTEM_ENABLED_STATUS","RAF_RECRUITING_ENABLED_STATUS","RAF_SYSTEM_INFO_UPDATED",
        "RAF_INFO_UPDATED","BN_FRIEND_INFO_CHANGED","VARIABLES_LOADED"}) do self:RegisterEvent(e) end
    CallbackRegistryMixin.OnLoad(self)
    for _,e in ipairs(events) do self:AddDynamicEventMethod(self,RecruitAFriendFrameMixin.Event[e],self["On"..e]) end
    EventRegistry:RegisterCallback("QuickJoinToastButtonShown",self.UpdateRAFTutorialTips,self)
    self:InitializeRewardClaimingElements()
    self:SetNoRecruitsText(RAF_NO_RECRUITS_DESC)
    local view=CreateScrollBoxListLinearView(self:GetScrollBoxPadding())
    view:SetElementExtentCalculator(function(i,data) return self:ScrollElementExtentCalculator(i,data) end)
    view:SetElementInitializer(self.scrollContentsTemplate,function(b,data) b:Init(data) end)
    ScrollUtil.InitScrollBoxListWithScrollBar(self:GetRecruitScrollBox(),self:GetRecruitScrollBar(),view)
    self:UpdateRAFSystemInfo(C_RecruitAFriend.GetRAFSystemInfo())
    self:UpdateRAFInfo(C_RecruitAFriend.GetRAFInfo())
end
function frame:InitializeRewardClaimingElements()
    self.RewardClaiming.ClaimOrViewRewardButton.owningRecruitAFriendFrame=self
    self.RewardClaiming.NextRewardButton.owningRecruitAFriendFrame=self
end
function frame:GetRecruitScrollBox() return self.RecruitList.ScrollBox end
function frame:GetRecruitScrollBar() return self.RecruitList.ScrollBar end
function frame:GetRecruitCountFontString() return self.RecruitList.Header.Count end
function frame:GetRecruitmentButton() return self.RecruitmentButton end
function frame:SetNoRecruitsText(text) self.RecruitList.NoRecruitsDesc:SetText(text) end
function frame:IsActiveRecruitAFriendFrame() return active()==self end
function frame:GetScrollBoxPadding() return 0,0,0,0,0 end
function frame:ScrollElementExtentCalculator(_,data) return data.isDivider and 16 or 34 end
function frame:OnShow()
    CallbackRegistrantMixin.OnShow(self)
    if C_RecruitAFriend.IsSystemEnabled() and QuickJoinToastButton then HelpTip:Acknowledge(QuickJoinToastButton,RAF_REWARD_TUTORIAL_TEXT) end
end
function frame:OnHide()
    CallbackRegistrantMixin.OnHide(self)
    RecruitAFriendRewardsFrame:Hide()
    StaticPopupSpecial_Hide(RecruitAFriendRecruitmentFrame)
    self:UpdateRAFTutorialTips()
end
function frame:OnEvent(event,value)
    if event=="RAF_SYSTEM_ENABLED_STATUS" then
        self:SetRAFSystemEnabled(value)
        if self.rafEnabled then self:UpdateRAFInfo(C_RecruitAFriend.GetRAFInfo()) end
    elseif event=="RAF_RECRUITING_ENABLED_STATUS" then self:SetRAFRecruitingEnabled(value)
    elseif event=="RAF_SYSTEM_INFO_UPDATED" then self:UpdateRAFSystemInfo(value)
    elseif event=="RAF_INFO_UPDATED" then self:UpdateRAFInfo(value)
    elseif event=="BN_FRIEND_INFO_CHANGED" and self.rafInfo then
        self:UpdateRecruitList(self.rafInfo.recruits)
        self:UpdateScrollBox()
    elseif event=="VARIABLES_LOADED" then
        self.varsLoaded=true
        self:UpdateRAFTutorialTips()
    end
end
function frame:ShowSplashScreen()
    background(self.SplashFrame,self:GetLatestRAFVersion(),"recruitafriend_%s_iwatermark_big","recruitafriend_%s_splash_picture")
    self.SplashFrame:Show()
end
function frame:SetRAFSystemEnabled(value)
    self.rafEnabled=value
    self:UpdateRAFTutorialTips()
end
function frame:SetRAFRecruitingEnabled(value)
    self:GetRecruitmentButton():SetShown(value)
    if not value then StaticPopupSpecial_Hide(RecruitAFriendRecruitmentFrame) end
    self.rafRecruitingEnabled=value
    self:UpdateRAFTutorialTips()
end
function frame:UpdateRAFTutorialTips()
    if QuickJoinToastButton and QuickJoinToastButton:IsShown() and self.varsLoaded and self.rafEnabled and self:ShouldShowRewardTutorial() then
        HelpTip:Show(QuickJoinToastButton,{text=RAF_REWARD_TUTORIAL_TEXT,buttonStyle=HelpTip.ButtonStyle.Close,
            targetPoint=HelpTip.Point.RightEdgeCenter,autoEdgeFlipping=true,useParentStrata=true,system="Chat",systemPriority=30})
        self.shownRewardTutorial=true
    else HelpTip:Hide(QuickJoinToastButton,RAF_REWARD_TUTORIAL_TEXT) end
end
function frame:UpdateRAFSystemInfo(info)
    if info then maxRecruits,maxMonths,maxUses,days=info.maxRecruits,info.maxRecruitMonths,info.maxRecruitmentUses,info.daysInCycle end
end
local function accountName(account)
    local g=account.gameAccountInfo
    local name=FriendsListUtil.GetFriendAccountNameText(account)
    local char=FriendsFrame_GetFormattedCharacterName(g.characterName,nil,g.clientProgram,g.timerunningSeasonID)
    if char=="" then return name end
    local same=g.clientProgram==BNET_CLIENT_WOW and g.realmID and g.realmID>0 and g.factionName==UnitFactionGroup("player")
    if not same and CVarCallbackRegistry:GetCVarValueBool("colorblindMode") then char=char..CANNOT_COOPERATE_LABEL end
    return name.." "..(same and FRIENDS_WOW_NAME_COLOR_CODE or FRIENDS_OTHER_NAME_COLOR_CODE)..PARENS_TEMPLATE:format(char)..FONT_COLOR_CODE_CLOSE
end
local function sortRecruits(rows)
    local seen,online,offline={},false,false
    table.sort(rows,function(a,b) return a.bnetAccountID==b.bnetAccountID and a.wowAccountGUID<b.wowAccountGUID end)
    for _,r in ipairs(rows) do
        local id=r.bnetAccountID
        local account=C_BattleNet.GetAccountInfoByID(id,r.wowAccountGUID)
        local g=account and account.gameAccountInfo
        if g and not g.isWowMobile then
            r.isOnline,r.characterName,r.nameText=g.isOnline,g.characterName,accountName(account)
            r.nameColor=g.isOnline and FRIENDS_BNET_NAME_COLOR or FRIENDS_GRAY_COLOR
            r.plainName=BNet_GetBNetAccountName(account)
        else
            r.isOnline,r.nameText,r.nameColor=false,BNet_GetTruncatedBattleTag(r.battleTag),FRIENDS_GRAY_COLOR
            r.plainName=r.nameText
        end
        if r.nameText=="" and RAF_PENDING_RECRUIT then r.nameText,r.plainName=RAF_PENDING_RECRUIT,RAF_PENDING_RECRUIT end
        r.accountInfo=account
        seen[id]=(seen[id] or 0)+1
        r.recruitIndex=seen[id]
        if r.isOnline then online=true else offline=true end
    end
    for _,r in ipairs(rows) do
        if seen[r.bnetAccountID]>1 and not r.characterName then r.nameText=RAF_RECRUIT_NAME_MULTIPLE:format(r.nameText,r.recruitIndex) end
    end
    table.sort(rows,function(a,b)
        if a.isOnline~=b.isOnline then return a.isOnline end
        if a.versionRecruited~=b.versionRecruited then return a.versionRecruited>b.versionRecruited end
        return a.nameText<b.nameText
    end)
    return online and offline
end
function frame:HideShowContents(any)
    self.RecruitList.NoRecruitsDesc:SetShown(not any)
    self.RecruitList.ScrollBar:SetShown(any)
end
function frame:ShouldInsertOnlineOfflineDividerForRecruits() return true end
function frame:UpdateRecruitList(rows)
    self:HideShowContents(#rows>0)
    self:GetRecruitCountFontString():SetText(self.fractionString:format(#rows,maxRecruits))
    local divider=sortRecruits(rows) and self:ShouldInsertOnlineOfflineDividerForRecruits()
    local provider=CreateDataProvider()
    for _,r in ipairs(rows) do
        if divider and not r.isOnline then provider:Insert({isDivider=true}) divider=false end
        provider:Insert(r)
    end
    self:GetRecruitScrollBox():SetDataProvider(provider,ScrollBoxConstants.RetainScrollPosition)
end
function frame:OnUnwrapFlashBegun()
    if self.pendingNextReward then self:UpdateNextReward(self.pendingNextReward) end
end
function frame:UpdateNextReward(reward)
    if self.RewardClaiming.NextRewardButton:WaitingForFlash() then self.pendingNextReward=reward return end
    self.pendingNextReward=nil
    self.RewardClaiming:UpdateNextReward(reward,self.claimInProgress)
end
function frame:UpdateRAFInfo(info)
    if self.rafEnabled and info and #info.versions>0 then
        self.rafInfo=info
        local latest=self:GetLatestRAFVersionInfo()
        self:UpdateRecruitList(info.recruits)
        self.RewardClaiming:UpdateRAFInfo(latest)
        self.claimInProgress=info.claimInProgress
        if latest.nextReward then self:UpdateNextReward(latest.nextReward) end
        if self:IsActiveRecruitAFriendFrame() then
            if not self:GetSelectedRAFVersionInfo() then self:SetSelectedRAFVersion(latest.rafVersion) end
            RecruitAFriendRewardsFrame:SetUpTabs(info)
            RecruitAFriendRewardsFrame:Refresh()
        end
        RecruitAFriendRecruitmentFrame:UpdateRecruitmentInfo(info.recruitmentInfo,#info.recruits>=maxRecruits)
    end
    self:UpdateRAFTutorialTips()
end
function frame:GetRAFInfo() return self.rafInfo end
function frame:OnRewardsListOpened()
    self:SetSelectedRAFVersion(self:GetLatestRAFVersion())
    self.RewardClaiming.ClaimOrViewRewardButton:UpdateUnclaimedRewardsAnim()
end
function frame:OnRewardsListClosed() self.RewardClaiming.ClaimOrViewRewardButton:UpdateUnclaimedRewardsAnim() end
function frame:OnNewRewardTabSelected(v) self:SetSelectedRAFVersion(v) end
function frame:SetSelectedRAFVersion(v)
    if v==self.selectedRAFVersion then return end
    self.selectedRAFVersion=v
    RecruitAFriendRewardsFrame.ClaimLegacyRewardsButton:SetAutoClaimRewardsEnabled(false)
    RecruitAFriendRewardsFrame:FullRefresh()
end
function frame:GetSelectedRAFVersion() return self.selectedRAFVersion end
function frame:GetRAFVersionInfo(v)
    for _,info in ipairs(self.rafInfo.versions) do if info.rafVersion==v then return info end end
end
function frame:GetSelectedRAFVersionInfo() return self:GetRAFVersionInfo(self.selectedRAFVersion) end
function frame:GetLatestRAFVersion() return self.rafInfo.versions[1].rafVersion end
function frame:GetLatestRAFVersionInfo() return self.rafInfo.versions[1] end
function frame:IsLegacyRAFVersion(v) return v~=self:GetLatestRAFVersion() end
function frame:AreAnyRewardsAffordable()
    for _,info in ipairs(self.rafInfo.versions) do if info.numAffordableRewards>0 then return true end end
    return false
end
function frame:HasActivityRewardToClaim()
    if self.rafInfo then
        for _,r in ipairs(self.rafInfo.recruits) do
            for _,a in ipairs(r.activities) do if a.state==Enum.RafRecruitActivityState.Complete then return true end end
        end
    end
end
function frame:ShouldShowRewardTutorial()
    local available=self.rafInfo and #self.rafInfo.versions>0 and self:AreAnyRewardsAffordable()
    return not self:IsShown() and not self.shownRewardTutorial and (available or self:HasActivityRewardToClaim())
end
raf("Frame",frame)

local activity={}
function activity:OnLoad() self.ClaimGlowSpinAnim:Play() end
function activity:OnHide() self.Model:Hide() end
function activity:UpdateQuestName()
    if not self.questName and self.activityInfo then self.questName=C_QuestLog.GetTitleForQuestID(self.activityInfo.rewardQuestID) end
end
function activity:OnEnter()
    self:GetParent():EnableDrawLayer("HIGHLIGHT")
    local t=EmbeddedItemTooltip
    t:SetOwner(self,"ANCHOR_RIGHT")
    self:UpdateQuestName()
    self:UpdateIcon()
    if self.questName then
        local a,r=self.activityInfo,self.recruitInfo
        GameTooltip_SetTitle(t,self.questName,nil,true)
        t:SetMinimumWidth(300)
        GameTooltip_AddNormalLine(t,RAF_RECRUIT_ACTIVITY_DESCRIPTION:format(r.nameText),true)
        for _,text in ipairs(C_RecruitAFriend.GetRecruitActivityRequirementsText(a.activityID,r.acceptanceID)) do
            GameTooltip_AddColoredLine(t,text,HIGHLIGHT_FONT_COLOR,true)
        end
        GameTooltip_AddBlankLineToTooltip(t)
        GameTooltip_AddNormalLine(t,a.state==Enum.RafRecruitActivityState.Incomplete and QUEST_REWARDS or YOU_EARNED_LABEL,true)
        GameTooltip_AddQuestRewardsToTooltip(t,a.rewardQuestID,TOOLTIP_QUEST_REWARDS_STYLE_NONE)
        if a.state==Enum.RafRecruitActivityState.Complete then
            GameTooltip_AddBlankLineToTooltip(t)
            GameTooltip_AddInstructionLine(t,CLICK_CHEST_TO_CLAIM_REWARD,true)
        end
        GameTooltip_SetTooltipWaitingForData(t,false)
        self.UpdateTooltip=nil
    else
        GameTooltip_SetTitle(t,RETRIEVING_DATA,RED_FONT_COLOR)
        GameTooltip_SetTooltipWaitingForData(t,true)
        self.UpdateTooltip=self.OnEnter
    end
    t:Show()
end
function activity:OnLeave()
    self:GetParent():DisableDrawLayer("HIGHLIGHT")
    EmbeddedItemTooltip:Hide()
    self.UpdateTooltip=nil
    self:UpdateIcon()
end
function activity:PlayClaimRewardFanfare()
    self.ModelFadeOutAnim:Stop()
    self.Model:SetAlpha(1)
    self.Model:Hide()
    self.Model:Show()
end
function activity:OnClick()
    local a=self.activityInfo
    if a.state==Enum.RafRecruitActivityState.Complete and C_RecruitAFriend.ClaimActivityReward(a.activityID,self.recruitInfo.acceptanceID) then
        self:PlayClaimRewardFanfare()
        PlaySound(SOUNDKIT.RAF_RECRUIT_REWARD_CLAIM)
        C_Timer.After(.3,function()
            self.activityInfo.state=Enum.RafRecruitActivityState.RewardClaimed
            self:Refresh()
        end)
    end
end
function activity:UpdateIcon()
    local s,a=Enum.RafRecruitActivityState,self.activityInfo.state
    local atlas
    if self.Icon_TrialAccount and self.isTrialAccount then atlas=self.Icon_TrialAccount
    elseif self:IsMouseOver() then
        -- The source checks the global state on the cursor-over-open branch.
        if a==s.RewardClaimed then atlas=self.Icon_CursorOverChecked
        elseif self.Icon_CursorOverOpen and rawget(_G,"state")==s.Complete then atlas=self.Icon_CursorOverOpen
        else atlas=self.Icon_CursorOver end
    elseif a==s.Incomplete then atlas=self.Icon_ActiveChest
    elseif a==s.Complete then atlas=self.Icon_OpenChest
    else atlas=self.Icon_ClaimedChest end
    self.Icon:SetAtlas(atlas,true)
end
function activity:Setup(a,r)
    self.activityInfo,self.recruitInfo=a,r
    if not a then self:Hide() return end
    self.isTrialAccount=r.subStatus==Enum.RafRecruitSubStatus.Trial
    self:UpdateQuestName()
    self:UpdateIcon()
    local can=a.state==Enum.RafRecruitActivityState.Complete
    if self.lastCanClaim==nil then
        if can then self.ClaimGlow:SetAlpha(.8) self.ClaimGlowSpin:SetAlpha(.3) end
    elseif self.lastCanClaim~=can then
        if can then self.ClaimGlowOutAnim:Stop() self.ClaimGlowInAnim:Play()
        else self.ClaimGlowInAnim:Stop() self.ClaimGlowOutAnim:Play() end
    end
    self.lastCanClaim=can
end
function activity:Refresh() self:Setup(self.activityInfo,self.recruitInfo) end
bind("RecruitActivityButtonMixin",activity)
local model={}
function model:OnLoad()
    self.parentButton=self:GetParent()
    self:SetParent(RecruitAFriendFrame)
    self:SetFrameLevel(self.parentButton:GetFrameLevel()+1)
end
function model:OnShow() self:SetModel(1601381) end
function model:OnHide() self:ClearModel() end
function model:OnModelLoaded()
    self:MakeCurrentCameraCustom()
    self:SetCameraPosition(0,0,-25)
end
function model:OnAnimStarted() self.parentButton.ModelFadeOutAnim:Play() end
function model:OnAnimFinished() self:Hide() end
bind("RecruitActivityButtonModelMixin",model)

local function hideTip() GameTooltip_Hide() end
local row={OnLeave=hideTip}
function row:Init(data)
    if data.isDivider then self:SetupDivider() else self:SetupRecruit(data) end
end
function row:OnEnter()
    local r=self.recruitInfo
    if not r then return end
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip_SetTitle(GameTooltip,r.nameText,r.nameColor)
    GameTooltip_AddNormalLine(GameTooltip,RAF_RECRUIT_TOOLTIP_DESC:format(maxMonths),true)
    GameTooltip_AddBlankLineToTooltip(GameTooltip)
    local used=math.max(maxMonths-r.monthsRemaining,0)
    GameTooltip_AddColoredLine(GameTooltip,RAF_RECRUIT_TOOLTIP_MONTH_COUNT:format(used,maxMonths),HIGHLIGHT_FONT_COLOR,true)
    GameTooltip:Show()
end
function row:OnClick(button)
    local r=self.recruitInfo
    if button~="RightButton" or not r then return end
    UnitPopup_OpenMenu("RAF_RECRUIT",{name=r.plainName,bnetIDAccount=r.bnetAccountID,wowAccountGUID=r.wowAccountGUID,
        ownerFrame=self,isRafRecruit=true,guid=r.accountInfo and r.accountInfo.gameAccountInfo.playerGuid,
        menuElementPreInitializer=SocialUIUtil.InitializeUserScaledDropdownButton,
        menuMainTitlePreInitializer=SocialUIUtil.InitializeUserScaledDropdownTitle,
        menuSubtitlePreInitializer=SocialUIUtil.InitializeUserScaledDropdownTitle})
end
function row:MakeDivider(divider)
    self.DividerTexture:SetShown(divider)
    for _,region in ipairs({self.Background,self.Name,self.InfoText,self.Icon}) do region:SetShown(not divider) end
    for _,a in ipairs(self.Activities) do a:SetShown(not divider) end
    self:SetHeight(divider and 16 or 34)
    self:SetEnabled(not divider)
end
function row:SetupDivider()
    self:MakeDivider(true)
    self.recruitInfo=nil
    self:Show()
end
function row:UpdateActivities(r)
    for i,a in ipairs(self.Activities) do a:Setup(r.activities[i],r) end
end
function row:SetupRecruit(r)
    self:MakeDivider(false)
    self.recruitInfo=r
    self.Name:SetText(r.nameText)
    self.Name:SetTextColor(r.nameColor:GetRGB())
    if self.dynamicBackground then kit(self,r.versionRecruited,{Icon="recruitafriend_friendslist_%s_icon"}) end
    self:UpdateBackground(r,r.versionRecruited)
    local status=Enum.RafRecruitSubStatus
    local text,color=RAF_INACTIVE_RECRUIT,GRAY_FONT_COLOR
    if r.isOnline then
        if r.subStatus==status.Active then text,color=RAF_ACTIVE_RECRUIT,GREEN_FONT_COLOR
        elseif r.subStatus==status.Trial then text,color=RAF_TRIAL_RECRUIT,NORMAL_FONT_COLOR end
    elseif r.subStatus~=status.Inactive then text=FriendsFrame_GetLastOnlineText(r.accountInfo) end
    self.InfoText:SetText(text)
    self.InfoText:SetTextColor(color:GetRGB())
    if GameTooltip:GetOwner()==self then self:OnEnter() end
    self:UpdateActivities(r)
    self:Show()
end
function row:UpdateBackground(r,v)
    if not r.isOnline then self.Background:SetColorTexture(FRIENDS_OFFLINE_BACKGROUND_COLOR:GetRGBA())
    elseif self.dynamicBackground then self.Background:SetColorTexture((RAFUtil.GetColorForRAFVersion(v) or NORMAL_FONT_COLOR):GetRGBA()) end
end
bind("RecruitListButtonMixin",row)

local function help(b,anchor,x,y,text)
    GameTooltip:SetOwner(b,anchor,x,y)
    GameTooltip_AddNormalLine(GameTooltip,text)
    GameTooltip:Show()
end
local function errorTip(b,text)
    local t=GetAppropriateTooltip()
    t:SetOwner(b,"ANCHOR_RIGHT")
    GameTooltip_AddErrorLine(t,text)
    t:Show()
end
local function disabled(b,text)
    GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
    GameTooltip_SetTitle(GameTooltip,text,RED_FONT_COLOR,true)
    GameTooltip:Show()
end
raf("NextRewardInfoButton",{OnLeave=hideTip,OnEnter=function(self)
    help(self,"ANCHOR_BOTTOMRIGHT",0,40,RAF_NEXT_REWARD_HELP_TEXT)
end})
raf("VersionInfoButton",{OnLeave=hideTip,OnEnter=function(self)
    local f=self:GetRecruitAFriendFrame()
    local v=f:GetSelectedRAFVersionInfo()
    local text=f:IsLegacyRAFVersion(v.rafVersion) and RAF_LEGACY_REWARDS_HELP_TEXT or RAF_LATEST_REWARDS_HELP_TEXT
    help(self,"ANCHOR_RIGHT",-5,-46,text:format(v.numRecruits,v.numAffordableRewards))
end})
local base={}
function base:OnEnter()
    if not self:IsEnabled() then
        self.disabledTooltipShowing=true
        disabled(self,BLIZZARD_STORE_PROCESSING)
    end
end
function base:HideDisabledTooltip()
    hideTip()
    self.disabledTooltipShowing=false
end
function base:OnLeave() self:HideDisabledTooltip() end
base.OnHide=base.OnLeave
raf("ClaimRewardButtonBase",base)
for _,name in ipairs({"NextRewardInfoButton","VersionInfoButton","ClaimRewardButtonBase","RewardTab","RewardsFrame"}) do raf(name,system) end
local function cancel(b)
    b:SetAutoClaimRewardsEnabled(false)
    b:UpdateUnclaimedRewardsAnim()
end
bind(nil,{
    RecruitAFriend_TryCancelAutoClaim=function() cancel(RecruitAFriendRewardsFrame.ClaimLegacyRewardsButton) end,
    RecruitAFriend_TryPlayClaimRewardFanfare=function(v)
        local f=active()
        if v==f:GetLatestRAFVersion() then f.RewardClaiming.NextRewardButton:PlayClaimRewardFanfare() end
    end,
})
local function gameTime(r)
    if r.rewardType==Enum.RafRewardType.GameTime then
        PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
        WowTokenRedemptionFrame_ShowDialog("RAF_GAME_TIME_REDEEM_CONFIRMATION_SUB",r.rafVersion)
        return true
    end
end
local function refreshTip(b,shown)
    if shown and b:IsMouseOver() and not b:IsEnabled() and not b.disabledTooltipShowing then b:OnEnter()
    elseif not shown or b:IsEnabled() and b.disabledTooltipShowing then b:HideDisabledTooltip() end
end
local legacy={}
function legacy:OnLoad() self:RegisterEvent("RAF_REWARD_CLAIM_FAILED") end
function legacy:OnEvent(e) if e=="RAF_REWARD_CLAIM_FAILED" then cancel(self) end end
function legacy:OnClick()
    if self.haveUnclaimedReward and not self:GetRecruitAFriendFrame().RewardClaiming.NextRewardButton:IsUnwrapAnimating() then
        self.autoClaimRewards=true
        self:ClaimNextReward()
    end
end
function legacy:ClaimNextReward()
    if not gameTime(self.nextReward) then self.autoClaimRewards=C_RecruitAFriend.ClaimNextReward(self.nextReward.rafVersion) end
end
function legacy:SetAutoClaimRewardsEnabled(value)
    self.autoClaimRewards=value
    self:UpdateButtonEnabledState()
end
function legacy:UpdateButtonEnabledState()
    self:SetEnabled(not self.autoClaimRewards and self.haveUnclaimedReward and not self:GetRecruitAFriendFrame().claimInProgress)
end
function legacy:UpdateUnclaimedRewardsAnim()
    if self.numAffordableRewards<=0 or self:GetRecruitAFriendFrame().claimInProgress then self.UnclaimedRewardsAnim:Stop()
    else self.UnclaimedRewardsAnim:SetPlaying(self:IsEnabled()) end
end
function legacy:Update(info)
    self.nextReward,self.numAffordableRewards=info.nextReward,info.numAffordableRewards
    self.haveUnclaimedReward=self.nextReward and self.nextReward.canClaim
    self:SetShown(self.haveUnclaimedReward)
    if self.autoClaimRewards and self.numAffordableRewards<=0 then self.autoClaimRewards=false end
    self:UpdateButtonEnabledState()
    self:UpdateUnclaimedRewardsAnim()
    self:SetText(self.numAffordableRewards==1 and CLAIM_REWARD or RAF_CLAIM_MULTIPLE_REWARDS:format(self.numAffordableRewards))
    refreshTip(self,self.haveUnclaimedReward)
    if self.autoClaimRewards and self.haveUnclaimedReward and not self:GetRecruitAFriendFrame().claimInProgress then
        C_Timer.After(1.75,function() if self.autoClaimRewards then self:ClaimNextReward() end end)
    end
end
raf("ClaimLegacyRewardsButton",legacy)
local claim={}
function claim:OnLoad() self:SetEnabled(false) end
function claim:GetOwningRecruitAFriendFrame() return self.owningRecruitAFriendFrame end
function claim:OnClick()
    if self.haveUnclaimedReward then
        local b=self:GetOwningRecruitAFriendFrame().RewardClaiming.NextRewardButton
        if not b:IsUnwrapAnimating() and not gameTime(self.nextReward) and C_RecruitAFriend.ClaimNextReward() then b:PlayClaimRewardFanfare() end
    elseif RecruitAFriendRewardsFrame:IsShown() then RecruitAFriendRewardsFrame:Hide()
    else
        RecruitAFriendRewardsFrame:Show()
        StaticPopupSpecial_Hide(RecruitAFriendRecruitmentFrame)
    end
end
function claim:Update(nextReward,busy)
    self.nextReward=nextReward
    self.haveUnclaimedReward=nextReward and nextReward.canClaim
    self:SetEnabled(not self.haveUnclaimedReward or not busy)
    self:SetText(self.haveUnclaimedReward and CLAIM_REWARD or RAF_VIEW_ALL_REWARDS)
    if self.haveUnclaimedReward then RecruitAFriendRewardsFrame:Hide() end
    self:UpdateUnclaimedRewardsAnim()
    refreshTip(self,true)
end
function claim:UpdateUnclaimedRewardsAnim()
    if not self:IsEnabled() then self.UnclaimedRewardsAnim:Stop() return end
    local f=self:GetOwningRecruitAFriendFrame()
    if f.claimInProgress or self:GetRecruitAFriendRewardsFrame():IsShown() then self.UnclaimedRewardsAnim:Stop()
    else self.UnclaimedRewardsAnim:SetPlaying(f:AreAnyRewardsAffordable()) end
end
raf("ClaimOrViewRewardButton",claim)

local rewards={}
function rewards:OnLoad()
    self.rewardPool=CreateFramePool("FRAME",self,"RecruitAFriendRewardTemplate")
    self.rewardTabPool=CreateFramePool("CHECKBUTTON",self,"RecruitAFriendRewardTabTemplate")
end
function rewards:RefreshTabs()
    for tab in self.rewardTabPool:EnumerateActive() do tab:RefreshVisuals() end
end
function rewards:FullRefresh()
    self:Refresh()
    self:RefreshTabs()
end
function rewards:OnShow()
    self:GetRecruitAFriendFrame():TriggerEvent(RecruitAFriendFrameMixin.Event.RewardsListOpened)
    self:FullRefresh()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
    HideUIPanel(DressUpFrame)
end
function rewards:OnHide()
    self:GetRecruitAFriendFrame():TriggerEvent(RecruitAFriendFrameMixin.Event.RewardsListClosed)
    PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
    CloseSideDressUpFrame(self)
    self.ClaimLegacyRewardsButton:SetAutoClaimRewardsEnabled(false)
end
function rewards:UpdateBackground()
    background(self,self:GetRecruitAFriendFrame():GetSelectedRAFVersion(),"recruitafriend_%s_iwatermark_big")
end
function rewards:UpdateDescription(info)
    self.Description.Text:SetText(info.rafVersion==self:GetRecruitAFriendFrame():GetLatestRAFVersion() and RAF_REWARDS_DESC or RAF_LEGACY_REWARDS_DESC)
end
function rewards:SetUpTabs(info)
    self.rewardTabPool:ReleaseAll()
    if #info.versions<2 then return end
    local last
    for _,v in ipairs(info.versions) do
        local tab=self.rewardTabPool:Acquire()
        if last then tab:SetPoint("TOPLEFT",last,"BOTTOMLEFT",0,-17)
        else tab:SetPoint("TOPLEFT",self,"TOPRIGHT",-3,-35) end
        tab:Setup(v.rafVersion)
        last=tab
    end
end
function rewards:UpdateRewards(list)
    self.rewardPool:ReleaseAll()
    if not list then return end
    local last,right=nil,1+(#list-1)/2
    for i,r in ipairs(list) do
        if i>13 then break end
        local b,final=self.rewardPool:Acquire(),false
        if i==1 or i==right then b:SetPoint("TOPLEFT",self.Background,"TOPLEFT",i==1 and 34 or 195,-98)
        elseif i==#list then b:SetPoint("BOTTOM",self.Background,"BOTTOM",-60,44) final=true
        else b:SetPoint("TOPLEFT",last,"BOTTOMLEFT",0,-9) end
        b:Setup(r,i>=right and i<#list,final)
        last=b
    end
end
function rewards:Refresh()
    local f=self:GetRecruitAFriendFrame()
    local info=f:GetSelectedRAFVersionInfo()
    local restore=SideDressUpFrame:IsShown() and SideDressUpFrame:GetParent()==self
    CloseSideDressUpFrame(self)
    self:UpdateBackground()
    self:UpdateDescription(info)
    self:UpdateRewards(info.rewards)
    self.ClaimLegacyRewardsButton:Update(info,f.claimInProgress)
    self:Layout()
    SetUpSideDressUpFrame(self,500,682,"TOPLEFT","TOPRIGHT",-5,-2)
    SetUIPanelShown(SideDressUpFrame,restore)
end
raf("RewardsFrame",rewards)
raf("RewardButton",{SetClaimed=empty,SetCanClaim=empty})
raf("RewardButtonWithCheck",{SetCanClaim=empty})
raf("RewardButtonWithFanfare",{SetClaimed=empty})
local tab={}
function tab:Setup(v)
    self.rafVersion=v
    self.Icon:SetAtlas(self.IconAtlasFormat:format(RAFUtil.GetTextureKitForRAFVersion(v),TextureKitConstants.UseAtlasSize))
    self:RefreshVisuals()
    self:Show()
end
function tab:GetRAFVersion() return self.rafVersion end
function tab:TrySetChecked() self:SetChecked(self.rafVersion==self:GetRecruitAFriendFrame():GetSelectedRAFVersion()) end
function tab:TryPlayUnclaimedRewardsAnim()
    if self:GetChecked() then self.UnclaimedRewardsAnim:Stop() return end
    local f=self:GetRecruitAFriendFrame()
    if not f:IsLegacyRAFVersion(self.rafVersion) then self.UnclaimedRewardsAnim:Stop() return end
    local reward=f:GetRAFVersionInfo(self.rafVersion).nextReward
    self.UnclaimedRewardsAnim:SetPlaying(reward and reward.canClaim)
end
function tab:RefreshVisuals()
    self:TrySetChecked()
    self:TryPlayUnclaimedRewardsAnim()
end
function tab:OnClick()
    self:GetRecruitAFriendFrame():TriggerEvent(RecruitAFriendFrameMixin.Event.NewRewardTabSelected,self.rafVersion)
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
end
raf("RewardTab",tab)

local function toggleRecruitment()
    if RecruitAFriendRecruitmentFrame:IsShown() then StaticPopupSpecial_Hide(RecruitAFriendRecruitmentFrame)
    else
        C_RecruitAFriend.RequestUpdatedRecruitmentInfo()
        RecruitAFriendRewardsFrame:Hide()
        StaticPopupSpecial_Show(RecruitAFriendRecruitmentFrame)
    end
end
raf("RecruitmentButton",{
    OnClick=toggleRecruitment,
    OnEnter=function(self) if self.disableTooltip then errorTip(self,self.disableTooltip) end end,
    OnLeave=function() GetAppropriateTooltip():Hide() end,
})
local recruit={}
function recruit:OnLoad() self.EditBox:Disable() end
function recruit:OnShow() PlaySound(SOUNDKIT.IG_MAINMENU_OPEN) end
function recruit:OnHide() PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE) end
function recruit:UpdateRecruitmentInfo(info,full)
    local box=self.EditBox
    self.Description:SetText(RAF_RECRUITMENT_DESC:format(info and info.totalUses or maxUses,days))
    if info then
        local d=date("*t",info.expireTime)
        info.expireDateString=FormatShortDate(d.day,d.month,d.year)
        if info.sourceFaction~="" then
            self.FactionAndRealm:SetText(RAF_RECRUITS_FACTION_AND_REALM:format(info.sourceFaction,info.sourceRealm))
            self.FactionAndRealm:Show()
        else self.FactionAndRealm:Hide() end
        box.Instructions:Hide()
        box:SetText(info.recruitmentURL)
        box:SetCursorPosition(0)
    else
        local _,faction=UnitFactionGroup("player")
        self.FactionAndRealm:SetText(RAF_RECRUITS_FACTION_AND_REALM:format(faction,GetRealmName()))
        box.Instructions:SetText(RAF_NO_ACTIVE_LINK:format(days))
        box.Instructions:Show()
        box:SetText("")
    end
    local a,b=self.InfoText1,self.InfoText2
    if full then
        a:SetText(RAF_FULL_RECRUITS:format(maxRecruits,maxRecruits))
        a:SetTextColor(RED_FONT_COLOR:GetRGB())
    elseif info then
        local available=info.remainingUses>0
        a:SetTextColor(WHITE_FONT_COLOR:GetRGB())
        a:SetText((available and RAF_ACTIVE_LINK_EXPIRE_DATE or RAF_EXPENDED_LINK_EXPIRE_DATE):format(info.expireDateString))
        b:SetTextColor((available and WHITE_FONT_COLOR or RED_FONT_COLOR):GetRGB())
        b:SetText(RAF_LINK_REMAINING_USES:format(info.totalUses-info.remainingUses,info.totalUses))
    end
    a:SetShown(full or info~=nil)
    b:SetShown(not full and info~=nil)
    self.GenerateOrCopyLinkButton:Update(info,full)
end
raf("RecruitmentFrame",recruit)
local link={OnLeave=hideTip}
function link:OnClick()
    if self.recruitmentInfo then CopyToClipboard(self.recruitmentInfo.recruitmentURL)
    elseif C_RecruitAFriend.GenerateRecruitmentLink() then
        self.waitingForRecruitmentInfo=true
        self:Disable()
    end
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
end
function link:OnEnter()
    if self:IsEnabled() then return end
    if self.recruitsAreMaxed then disabled(self,RAF_FULL_RECRUITS:format(maxRecruits,maxRecruits))
    elseif not self.waitingForRecruitmentInfo then disabled(self,RAF_EXPENDED_LINK_EXPIRE_DATE:format(self.recruitmentInfo.expireDateString))
    elseif self.isTrialAccount then disabled(self,RAF_TRIAL_ACCOUNT_ERROR) end
end
function link:Update(info,full)
    self.recruitmentInfo,self.recruitsAreMaxed=info,full
    self.isTrialAccount=IsTrialAccount() or IsVeteranTrialAccount()
    if info then self.waitingForRecruitmentInfo=false end
    self:SetText(info and RAF_COPY_LINK or RAF_GENERATE_LINK)
    self:SetEnabled(not self.waitingForRecruitmentInfo and not full and not self.isTrialAccount and (not info or info.remainingUses>0))
end
raf("GenerateOrCopyLinkButton",link)

local claiming={}
function claiming:GetString(name) return self[name].Text or self[name] end
function claiming:SetNextRewardName(name,count,kind)
    local label=self:GetString("NextRewardName")
    label:SetText(count>1 and RAF_REWARD_NAME_MULTIPLE:format(name,count) or name)
    label:Show()
    label:SetTextColor((kind==Enum.RafRewardType.GameTime and HEIRLOOM_BLUE_COLOR or EPIC_PURPLE_COLOR):GetRGBA())
end
function claiming:UpdateNextReward(r,busy)
    background(self,r.rafVersion,"recruitafriend_%s_watermark_medium")
    self.ClaimOrViewRewardButton:Update(r,busy)
    local text=self:GetString("EarnInfo")
    if r.canClaim then text:SetText(RAF_YOU_HAVE_EARNED)
    elseif r.monthCost>1 then text:SetText(RAF_NEXT_REWARD_AFTER:format(r.monthCost-r.availableInMonths,r.monthCost))
    else text:SetText(r.monthsRequired==0 and RAF_FIRST_REWARD or RAF_NEXT_REWARD) end
    self.NextRewardButton:Setup(r,true)
    local function name(value) self:SetNextRewardName(value,r.repeatableClaimCount,r.rewardType) end
    if r.petInfo then name(r.petInfo.speciesName)
    elseif r.mountInfo then name(C_MountJournal.GetMountInfoByID(r.mountInfo.mountID))
    elseif r.appearanceInfo or r.appearanceSetInfo or r.illusionInfo then
        self.NextRewardButton.item:ContinueOnItemLoad(function() name(self.NextRewardButton.item:GetItemName()) end)
    elseif r.titleInfo then
        local title=TitleUtil.GetNameFromTitleMaskID(r.titleInfo.titleMaskID)
        if title then name(RAF_REWARD_TITLE:format(title)) end
    else name(RAF_BENEFIT4) end
    text:Show()
end
function claiming:UpdateRAFInfo(v)
    local months=v.monthCount.lifetimeMonths
    self:GetString("MonthCount"):SetText(v.numRecruits==0 and months==0 and RAF_FIRST_MONTH or RAF_MONTHS_EARNED:format(months))
end
bind("RewardClaimingMixin",claiming)

-- RecruitAFriendSocialView.lua
local card={MakeDivider=empty}
function card:SetupRecruit(r)
    RecruitListButtonMixin.SetupRecruit(self,r)
    self:UpdateCardTextColors(r)
    self:InitializePresenceDisplay(r)
    self:LayoutScaledContent()
end
function card:UpdateCardTextColors(r)
    self.Name:SetText((r.isOnline and HIGHLIGHT_FONT_COLOR or DARKGRAY_COLOR):WrapTextInColorCode(r.plainName))
    self.CharacterName:SetText((r.isOnline and NORMAL_FONT_COLOR or DARKGRAY_COLOR):WrapTextInColorCode(r.characterName or ""))
    if not r.isOnline then self.InfoText:SetTextColor(DARKGRAY_COLOR:GetRGB()) end
end
function card:InitializePresenceDisplay(r)
    self.PresenceHolder:SetPresence(SocialUIUtil.GetPresenceTypeForBattleNetAccountInfo(r.accountInfo))
end
function card:LayoutScaledContent()
    self:LayoutScaledPresenceHolderAnchors()
    self:LayoutScaledTextHolderAnchors()
    self:LayoutCardDisplayText()
end
function card:LayoutScaledPresenceHolderAnchors()
    local p=self.PresenceHolder
    p:ClearAllPoints()
    p:SetPoint("CENTER",self,"TOPLEFT",TextSizeManager:GetScaledValueWeighted(self.presenceHolderXOffset,p),
        TextSizeManager:GetScaledValueWeighted(self.presenceHolderYOffset,p))
end
function card:LayoutScaledTextHolderAnchors()
    local p,t=self.PresenceHolder,self.TextHolder
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT",p,"BOTTOMRIGHT",TextSizeManager:GetScaledValueWeighted(self.textHolderTopLeftXOffset,p),
        TextSizeManager:GetScaledValueWeighted(self.textHolderTopLeftYOffset,p))
    t:SetPoint("RIGHT",self:GetBestRightAnchorForTextHolder(),"LEFT",self.textHolderRightXOffset,0)
    t:SetPoint("BOTTOM",self,"BOTTOM",0,self.textHolderBottomYOffset)
end
function card:GetBestRightAnchorForTextHolder() return self.Activities[1] end
function card:LayoutCardDisplayText()
    local gap=TextSizeManager:GetScaledValue(self.lineSpacing)
    local last=self.Name
    last:ClearAllPoints()
    last:SetPoint("TOPLEFT",self.TextHolder)
    last:SetPoint("RIGHT",self.TextHolder)
    local function below(label)
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT",last,"BOTTOMLEFT",0,-gap)
        label:SetPoint("RIGHT",self.TextHolder)
        last=label
    end
    local hasName=self:HasCharacterName()
    self.CharacterName:SetShown(hasName)
    if hasName then below(self.CharacterName) end
    below(self.InfoText)
end
function card:UpdateBackground(r)
    self.Background:SetAtlas(r.isOnline and "friends-card-default" or "friends-card-disabled",TextureKitConstants.IgnoreAtlasSize)
end
function card:HasCharacterName() return self.recruitInfo~=nil and self.recruitInfo.characterName~=nil end
bind("RecruitListButtonSocialMixin",card)
bind("RecruitListButtonSocialMixin",row)

local social={}
function social:OnLoad()
    SocialUIScrollableElementExtentPreviewerMixin.OnLoad(self)
    self:RegisterScrollableTemplatesForExtentPreview({self.scrollContentsTemplate})
    self:InitializeNoRecruitsScrollBox()
    RecruitAFriendFrameMixin.OnLoad(self)
    self:InitializeRecruitHeader()
    self:InitializeTopDividerAnchoring()
    self:InitializeActionButton()
    self:InitializeClaimOrViewRewardButton()
end
function social:InitializeRecruitHeader()
    self.Header:SetWidth(0)
    self.Header:SetText(RAF_RECRUITED_FRIENDS)
end
function social:InitializeTopDividerAnchoring()
    self:SetFilterBarShown(false)
    self.TopDivider:SetWidth(self.BottomDivider:GetWidth())
    self:AnchorTopDividerBelowHeader()
end
function social:AnchorTopDividerBelowHeader()
    self.TopDivider:ClearAllPoints()
    self.TopDivider:SetPoint("TOP",self.Header,"BOTTOM",0,-5)
    self.TopDivider:SetPoint("LEFT",self,"LEFT",5,0)
end
function social:AnchorTopDividerToTop()
    self.TopDivider:ClearAllPoints()
    self.TopDivider:SetPoint("TOPLEFT",self,"TOPLEFT",5,-15)
    self.TopDivider:SetPoint("TOPRIGHT",self,"TOPRIGHT",-5,-15)
end
function social:InitializeActionButton()
    Mixin(self.ActionButton,RecruitAFriendSocialViewActionButtonMixin)
    self.ActionButton:SetText(RAF_RECRUITMENT)
end
function social:InitializeClaimOrViewRewardButton()
    self.RewardClaiming.ClaimOrViewRewardButton:SetText(RAF_VIEW_ALL_REWARDS)
end
function social:InitializeNoRecruitsScrollBox()
    ScrollUtil.InitScrollBoxWithScrollBar(self.NoRecruitsScrollBox,self.NoRecruitsScrollBar,CreateScrollBoxLinearView())
end
function social:OnHide()
    RecruitAFriendFrameMixin.OnHide(self)
    EventRegistry:UnregisterCallback("TextSizeManager.OnTextScaleUpdated",self)
end
function social:OnShow()
    RecruitAFriendFrameMixin.OnShow(self)
    EventRegistry:RegisterCallback("TextSizeManager.OnTextScaleUpdated",self.OnTextScaleUpdated,self)
    self:OnTextScaleUpdated()
end
function social:OnTextScaleUpdated()
    self:ClearTemplateExtentCache()
    local info=self:GetRAFInfo()
    if info then self:UpdateRecruitList(info.recruits) end
    self:SetNoRecruitsText(RAF_NO_RECRUITS_DESC)
end
function social:GetScrollBoxPadding() return 13,15,10,6,2 end
function social:GetRecruitScrollBox() return self.ScrollBox end
function social:GetRecruitScrollBar() return self.ScrollBar end
function social:GetRecruitCountFontString() return self.Count end
function social:GetRecruitmentButton() return self.ActionButton end
function social:ShouldInsertOnlineOfflineDividerForRecruits() return false end
function social:ScrollElementExtentCalculator() return self:GetTemplateExtent(self.scrollContentsTemplate) end
function social:HideShowContents(any)
    self.ScrollBox:SetShown(any)
    self.ScrollBar:SetShown(any)
    self.NoRecruitsScrollBox:SetShown(not any)
    self.NoRecruitsScrollBar:SetShown(not any)
end
function social:HasRecruits()
    local info=self:GetRAFInfo()
    return info~=nil and info.recruits~=nil and #info.recruits>0
end
function social:SetNoRecruitsText(text)
    local box=self.NoRecruitsScrollBox
    box.NoRecruitsDesc:SetText(text)
    box:FullUpdate(ScrollBoxConstants.UpdateImmediately)
    box:ScrollToBegin()
end
raf("FrameSocialView",social)
raf("FrameSocialView",frame)
raf("FrameSocialView",preview)
local function allowed() return not C_SocialRestrictions.IsFriendsDisabled() end
raf("SocialViewActionButton",{
    IsActionEnabled=allowed,
    ShowDisabledTooltip=function(self) errorTip(self,RECRUITING_FRIENDS_DISABLED) end,
    PerformClickAction=toggleRecruitment,
})
raf("SocialViewActionButton",SocialUIActionButtonMixin)
local scaled={}
function scaled:OnLoad()
    UserScaledButtonFitToTextMixin.OnLoad(self)
    RecruitAFriendClaimOrViewRewardButtonMixin.OnLoad(self)
end
function scaled:OnEnter()
    if self:IsEnabled() then SocialUIActionButtonMixin.OnEnter(self)
    else RecruitAFriendClaimRewardButtonBaseMixin.OnEnter(self) end
end
function scaled:OnTextScaleUpdated(scale,info)
    UserScaledButtonFitToTextMixin.OnTextScaleUpdated(self,scale,info)
    self:LayoutScaledButtonAnchors(info)
    self:LayoutScaledClaimGlow(scale,info)
end
function scaled:LayoutScaledButtonAnchors(info)
    self:ClearAllPoints()
    self:SetPoint("BOTTOM",0,TextSizeManager:GetScaledValueWeighted(self.bottomAnchorYOffset,info))
end
function scaled:LayoutScaledClaimGlow(scale,info)
    local weight=self:GetWeightedScale("width",scale,info)
    local glow=self.YellowGlow
    glow.Left:SetScale(1.4*weight)
    glow.Right:SetScale(1.4*weight)
    glow:SetPoint("LEFT",self,"LEFT",-17*weight,0)
    glow:SetPoint("RIGHT",self,"RIGHT",17*weight,0)
end
raf("SocialViewClaimOrViewRewardButton",scaled)
raf("SocialViewClaimOrViewRewardButton",claim)
bind(nil,{RecruitAFriendFrameSocialViewInitializeAADC=function(data)
    local f=data.contentFrame
    local enabled=allowed()
    f.RewardClaiming:SetShown(enabled)
    f.Header:SetShown(enabled)
    f.Count:SetShown(enabled)
    f.FriendsDisabledText:SetShown(not enabled)
    if enabled then
        f:AnchorTopDividerBelowHeader()
        f:HideShowContents(f:HasRecruits())
    else
        f:AnchorTopDividerToTop()
        f.FriendsDisabledText:SetText(SOCIAL_TAB_UNAVAILABLE:format(data.tabName))
        f.ScrollBox:Hide()
        f.ScrollBar:Hide()
        f.NoRecruitsScrollBox:Hide()
        f.NoRecruitsScrollBar:Hide()
    end
    f.ActionButton:RefreshEnabledState()
end})
