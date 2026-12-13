-- Forever reward frame logic. Keep loaded FrameXML methods where available.
local st,installed,era=...
if era then return end
local function bind(name,methods,fallback)
    local dest=_G
    if name then dest=rawget(_G,name) end
    if not dest then return end
    for k,fn in pairs(methods) do
        local path=name and name.."."..k or k
        if st.generated[path] and dest[k]==st.generated[path] or k==fallback and st.installedFrom[path]=="blizzard-ui" then
            dest[k]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_rewardrows.lua"
            installed[#installed+1]=path
        end
    end
end

-- GarrisonBaseUtils.lua
local portrait={}
local function border(self)
    if self.quality==Enum.GarrFollowerQuality.Title then return "legionmission-portraitring_levelborder_epicplus" end
    return "GarrMission_PortraitRing_LevelBorder"
end
function portrait:SetPortraitIcon(id)
    self.Portrait:SetTexture((id==nil or id==0) and "Interface\\Garrison\\Portraits\\FollowerPortrait_NoPortrait" or id)
end
function portrait:SetQualityColor(r,g,b)
    self.LevelBorder:SetVertexColor(r,g,b)
    self.PortraitRingQuality:SetVertexColor(r,g,b)
end
function portrait:SetQuality(q)
    self.quality=q
    local title=q==Enum.GarrFollowerQuality.Title
    self.LevelBorder:SetAtlas(border(self),true)
    self.PortraitRing:SetAtlas(title and "legionmission-portraitring-epicplus" or "GarrMission_PortraitRing_Quality",true)
    self.PortraitRingQuality:SetShown(not title)
    local color=not title and q and ColorManager.GetColorDataForFollowerQuality(q)
    if color then self:SetQualityColor(color.r,color.g,color.b) else self:SetQualityColor(1,1,1) end
end
function portrait:SetNoLevel()
    self.Level:Hide()
    self.LevelBorder:Hide()
end
function portrait:SetLevel(level)
    self.LevelBorder:SetAtlas(border(self),self.quality==Enum.GarrFollowerQuality.Title)
    self.LevelBorder:SetWidth(58)
    self.LevelBorder:Show()
    self.Level:Show()
    self.Level:SetText(level)
end
function portrait:SetILevel(level)
    self.LevelBorder:SetAtlas("GarrMission_PortraitRing_iLvlBorder")
    self.LevelBorder:SetWidth(70)
    self.LevelBorder:Show()
    self.Level:Show()
    self.Level:SetFormattedText(GARRISON_FOLLOWER_ITEM_LEVEL,level)
end
function portrait:SetupPortrait(info,show)
    self:SetPortraitIcon(info.portraitIconID)
    self:SetQuality(info.quality)
    local options=GarrisonFollowerOptions[info.followerTypeID]
    if info.isTroop or info.quality<options.minQualityLevelToShowLevel then self:SetNoLevel()
    elseif show or options.showILevelOnFollower then self:SetILevel(info.iLevel)
    else self:SetLevel(info.level) end
end
bind("GarrisonFollowerPortraitMixin",portrait)

-- FrameXML/PVPUITemplates.lua
local pvp={}
local function conquest()
    return C_CurrencyInfo.GetCurrencyInfo(Constants.CurrencyConsts.CONQUEST_CURRENCY_ID)
end
function pvp:Setup()
    local c=conquest()
    local full=(c and c.totalEarned or 0)>=(c and c.maxQuantity or 0)
    self:SetTexture("Interface\\icons\\achievement_legionpvp2tier3",full and 0.2 or 1)
    self.CheckMark:SetShown(full)
    if full then self.CheckMark:SetDesaturated(true) end
    self.Ring:SetDesaturated(full)
end
function pvp:Clear()
    self:SetTexture(nil,1)
    self.questID=nil
    self.CheckMark:Hide()
end
function pvp:SetTexture(texture,a)
    if texture then self.Icon:SetTexture(texture) else self.Icon:SetColorTexture(0,0,0) end
    self.Icon:SetAlpha(a)
end
function pvp:SetTooltipAnchor(anchor) self.questTooltipAnchor=anchor end
local function activeSeason()
    if ConquestFrame_HasActiveSeason then return ConquestFrame_HasActiveSeason() end
    -- Load-on-demand PVPUI/Mainline: offseason (1) or active (3).
    return ConquestFrame and (ConquestFrame.seasonState==1 or ConquestFrame.seasonState==3)
end
function pvp:TryShowTooltip()
    local t=EmbeddedItemTooltip
    GameTooltip_SetTitle(t,PVP_CONQUEST,HIGHLIGHT_FONT_COLOR)
    t:SetOwner(self,"ANCHOR_RIGHT")
    local line=CONQUEST_REQUIRES_PVP_SEASON
    if activeSeason() then
        GameTooltip_SetTitle(t,PVP_CONQUEST,HIGHLIGHT_FONT_COLOR)
        local c=conquest()
        line=c.totalEarned>=c.maxQuantity and CONQUEST_PVP_WEEK_CONQUEST_COMPLETE or CONQUEST_PVP_WEEK_NO_CONQUEST
    end
    GameTooltip_AddColoredLine(t,line,NORMAL_FONT_COLOR)
    t:Show()
end
function pvp:HideTooltip() EmbeddedItemTooltip:Hide() self.UpdateTooltip=nil end
function pvp:OnEnter() self:TryShowTooltip() end
function pvp:OnLeave() ResetCursor() self:HideTooltip() end
function pvp:OnClick()
    if self.questID and self.questID>0 and IsModifiedClick() then
        local index,kind=QuestUtils_GetBestQualityItemRewardIndex(self.questID)
        HandleModifiedItemClick(GetQuestLogItemLink(kind,index,self.questID))
    end
end
-- Configured FrameXML can load before the season helper. Its protected call
-- then aborts before showing even the no-season tooltip.
local seasonFallback
if not ConquestFrame_HasActiveSeason and st.installedFrom["PVPConquestRewardMixin.TryShowTooltip"]=="blizzard-ui" then
    local source,packaged=PVPConquestRewardMixin.TryShowTooltip,pvp.TryShowTooltip
    function pvp:TryShowTooltip()
        if ConquestFrame_HasActiveSeason then return source(self) end
        return packaged(self)
    end
    seasonFallback="TryShowTooltip"
end
bind("PVPConquestRewardMixin",pvp,seasonFallback)

-- RecruitAFriendFrame.lua. The base SetClaimed and SetCanClaim hooks are empty.
local function locked(r) return not r.claimed and not r.canClaim and not r.canAfford end
local button={}
function button:OnLoad() self.tooltipXOffset=5 end
function button:Setup(r,right)
    self.rewardInfo,self.tooltipRightAligned=r,right
    self.Icon:SetTexture(r.iconID)
    self.Icon:SetDesaturated(locked(r))
    self.IconOverlay:SetShown(locked(r))
    self:SetClaimed(r.claimed)
    self:SetCanClaim(r.canClaim)
    self.item,self.titleName,self.dressupReward=nil,nil,false
    if r.itemID>0 then self.item=Item:CreateFromItemID(r.itemID) end
    if r.petInfo then self.dressupReward=r.petInfo.displayID>0
    elseif r.mountInfo then self.dressupReward=r.mountInfo.mountID>0
    elseif r.titleInfo then self.titleName=TitleUtil.GetNameFromTitleMaskID(r.titleInfo.titleMaskID)
    elseif r.appearanceInfo or r.appearanceSetInfo or r.illusionInfo then self.dressupReward=true end
    self:Show()
end
function button:SetTooltipOwner()
    local right=self.tooltipRightAligned
    GameTooltip:SetOwner(self,right and "ANCHOR_RIGHT" or "ANCHOR_LEFT",right and self.tooltipXOffset or -self.tooltipXOffset,-self:GetHeight())
end
function button:OnEnter()
    if not self.rewardInfo then return end
    self:SetTooltipOwner()
    GameTooltip:SetItemByID(self.rewardInfo.itemID)
    self.UpdateTooltip=self.dressupReward and function() self:OnEnter() end or nil
    if IsModifiedClick("DRESSUP") and self.dressupReward then ShowInspectCursor() else ResetCursor() end
end
function button:OnLeave() self.UpdateTooltip=nil ResetCursor() GameTooltip_Hide() end
function button:OnClick()
    local r=self.rewardInfo
    if IsModifiedClick("DRESSUP") and self.dressupReward then
        local pet=r.petInfo
        if pet then DressUpBattlePet(pet.creatureID,pet.displayID,pet.speciesID)
        elseif r.mountInfo then DressUpMount(r.mountInfo.mountID)
        elseif r.appearanceInfo then DressUpVisual(r.appearanceInfo.appearanceID)
        elseif r.appearanceSetInfo then DressUpTransmogSet(r.appearanceSetInfo.appearanceIDs)
        elseif r.illusionInfo then
            local slot,id=TransmogUtil.GetBestWeaponInfoForIllusionDressup()
            DressUpVisual(id,slot,r.illusionInfo.spellItemEnchantmentID)
        end
    elseif IsModifiedClick("CHATLINK") and r.itemID then
        local _,link=C_Item.GetItemInfo(r.itemID)
        if not ChatFrameUtil.InsertLink(link) then ChatFrameUtil.OpenChat(link) end
    end
end
bind("RecruitAFriendRewardButtonMixin",button)
local checked={}
function checked:SetClaimed(value) self.CheckMark:SetShown(value) end
function checked:Setup(r,right)
    RecruitAFriendRewardButtonMixin.Setup(self,r,right)
    local unavailable=locked(r)
    self.IconBorder:SetDesaturated(unavailable)
    local c=unavailable and WHITE_FONT_COLOR or (r.rewardType==Enum.RafRewardType.GameTime and HEIRLOOM_BLUE_COLOR or EPIC_PURPLE_COLOR)
    self.IconBorder:SetVertexColor(c:GetRGBA())
end
bind("RecruitAFriendRewardButtonWithCheckMixin",checked)
bind("RecruitAFriendRewardButtonWithCheckMixin",button)
bind("RecruitAFriendRewardMixin",{Setup=function(self,r,right,last)
    self.Button:Setup(r,right)
    local text=self.Months.Text
    local color=r.claimed and GREEN_FONT_COLOR or (locked(r) and GRAY_FONT_COLOR or WHITE_FONT_COLOR)
    text:SetTextColor(color:GetRGB())
    text:SetText(r.repeatable and RAF_REPEATABLE_MONTHS:format(r.monthCost) or RAF_MONTHS:format(r.monthsRequired+r.monthCost))
    if last then self.Months:SetWidth(220) text:SetWidth(220) end
    self:Show()
end})

local fanfare={}
function fanfare:OnLoad() self.tooltipXOffset=10 self.ModelScene:EnableMouse(false) end
function fanfare:Setup(r,right)
    RecruitAFriendRewardButtonMixin.Setup(self,r,right)
    self.IconBorder:SetAtlas((r.claimed or r.canClaim) and self.Icon_RingClaimed or self.Icon_RingUnclaimed,false)
end
function fanfare:OnClick()
    if IsModifiedClick("DRESSUP") and self.dressupReward then
        if RecruitAFriendRewardsFrame:IsShown() then RecruitAFriendRewardsFrame:Hide() end
        RecruitAFriendRewardButtonMixin.OnClick(self)
    end
end
function fanfare:WaitingForFlash() return self.waitingForFlash end
function fanfare:IsUnwrapAnimating() return self.ModelScene:IsUnwrapAnimating() end
function fanfare:UpdateFanfareModelScene(can)
    if can then
        self.ModelScene:TransitionToModelSceneID(253,CAMERA_TRANSITION_TYPE_IMMEDIATE,CAMERA_MODIFICATION_TYPE_MAINTAIN,true)
        self.ModelScene:PrepareForFanfare(true)
        self.ModelScene:Show()
    else self.ModelScene:Hide() end
end
function fanfare:SetCanClaim(can)
    self.ClaimGlowSpinAnim:Play()
    if self.lastCanClaim==nil then
        if can then
            self.ClaimGlow:SetAlpha(0.8)
            self.ClaimGlowSpin:SetAlpha(0.3)
            self:UpdateFanfareModelScene(can)
        end
    elseif self.lastCanClaim~=can then
        if can then
            self.ClaimGlowOutAnim:Stop()
            self.ClaimGlowInAnim:Play()
            self:UpdateFanfareModelScene(can)
        else
            self.ClaimGlowInAnim:Stop()
            self.ClaimGlowOutAnim:Play()
            if not self:IsUnwrapAnimating() then self.ModelScene:Hide() end
        end
    end
    self.lastCanClaim=can
end
function fanfare:PlayClaimRewardFanfare()
    self.waitingForFlash=true
    C_Timer.After(0.8,function()
        self.ClaimFlashAnim:Stop()
        self.ClaimFlashAnim:Play()
        self.waitingForFlash=false
        self.owningRecruitAFriendFrame:OnUnwrapFlashBegun()
    end)
    self.ModelScene:StartUnwrapAnimation(function() self:UpdateFanfareModelScene(self.lastCanClaim) end)
end
bind("RecruitAFriendRewardButtonWithFanfareMixin",fanfare)
bind("RecruitAFriendRewardButtonWithFanfareMixin",button)

-- FrameXML/TopBannerManager.lua. Queue state is local to this simulated client.
local current,queue=nil,{}
local function start(b)
    current=b
    if b then b.frame:PlayBanner(b.data) end
end
bind(nil,{
    TopBannerManager_Show=function(frame,data,exclusive)
        local entry={frame=frame,data=data}
        if not current then start(entry) return end
        if exclusive then
            for _,pending in ipairs(queue) do if exclusive(entry,pending) then return end end
        end
        queue[#queue+1]=entry
    end,
    TopBannerManager_IsIdle=function() return current==nil end,
    TopBannerManager_LoadingScreenEnabled=function() if current then current.frame:StopBanner() end end,
    TopBannerManager_LoadingScreenDisabled=function()
        if current and current.frame.ResumeBanner then current.frame:ResumeBanner(current.data)
        else TopBannerManager_BannerFinished() end
    end,
    TopBannerManager_BannerFinished=function() start(table.remove(queue,1)) end,
})

-- Blizzard_CovenantToasts.lua and Blizzard_CovenantRenownToast.lua.
local effects={Kyrian={91},Venthyr={92},NightFae={93,96},Necrolord={94}}
bind("CovenantChoiceToasts",{GetSwirlEffectsByTextureKit=function(kit) return effects[kit] end})
local banner={}
function banner:CancelIconSwirlEffects() self.IconSwirlModelScene:ClearEffects() end
function banner:OnHide() self:CancelIconSwirlEffects() end
function banner:AddSwirlEffects(kit)
    for _,id in ipairs(CovenantChoiceToasts.GetSwirlEffectsByTextureKit(kit)) do
        self.IconSwirlModelScene:AddEffect(id,self)
    end
end
function banner:SetCovenantTextureKit(kit)
    SetupTextureKitOnFrames(kit,{
        [self.GlowLineTop]="CovenantChoice-Celebration-%sCloudyLine",
        [self.GlowLineTopAdditive]="CovenantChoice-Celebration-%s-DetailLine",
        [self.Icon.Tex]="CovenantChoice-Celebration-%sSigil",
    },TextureKitConstants.SetVisibility,TextureKitConstants.UseAtlasSize)
    self:CancelIconSwirlEffects()
    self:AddSwirlEffects(kit)
end
bind("CovenantCelebrationBannerMixin",banner)

local toast={}
local changed="COVENANT_SANCTUM_RENOWN_LEVEL_CHANGED"
function toast:OnLoad() self:RegisterEvent(changed) end
function toast:OnEvent(event,new,old)
    if event==changed and new>old and new>1 then self:ShowRenownLevelUpToast(C_Covenants.GetActiveCovenantID(),new) end
end
function toast:OnHide()
    CovenantCelebrationBannerMixin.OnHide(self)
    TopBannerManager_BannerFinished()
end
function toast:AddSwirlEffects(kit)
    for _,id in ipairs(CovenantChoiceToasts.GetSwirlEffectsByTextureKit(kit)) do
        self.IconSwirlModelScene:AddDynamicEffect({effectID=id,soundEnabled=false},self)
    end
end
function toast:ShowRenownLevelUpToast(id,level)
    local data=C_Covenants.GetCovenantData(id)
    if not data then return end
    if CovenantRenownFrame then HideUIPanel(CovenantRenownFrame) end
    TopBannerManager_Show(self,{covenantID=id,name=data.name,renownLevel=level,
        covenantColor=COVENANT_COLORS[data.textureKit],textureKit=data.textureKit})
end
function toast:SetupRewardVisuals(id,level)
    local rewards=C_CovenantSanctumUI.GetRenownRewardsForLevel(id,level)
    local icon,description
    if #rewards>0 then
        icon=RenownRewardUtil.GetUnformattedRenownRewardInfo(rewards[1],function() self:SetupRewardVisuals(id,level) end)
        if icon then self.RewardIcon:SetTexture(icon) end
    end
    local size=icon and 52 or 1
    self.RewardIcon:SetSize(size,size)
    self.RewardIcon:SetShown(not not icon)
    self.RewardIconRing:SetShown(not not icon)
    self.RewardIconMouseOver:SetShown(not not icon)
    for _,r in ipairs(rewards) do
        if r.toastDescription then description=description and description.."|n"..r.toastDescription or r.toastDescription end
    end
    self.RewardDescription:SetText(description)
end
local sounds={
    Kyrian={172612,172613,172614},Venthyr={172642,172645,172649},
    NightFae={172643,172646,172650},Necrolord={172644,172648,172651},
}
local fades={"ToastBG","GlowLineTop","GlowLineTopAdditive","Stars1","Stars2","IconSwirlModelScene",
    "Icon","RenownLabel","RewardIcon","RewardIconRing","RewardDescription"}
function toast:PlayBanner(data)
    local level,kit=data.renownLevel,data.textureKit
    self.RenownLabel:SetFormattedText(COVENANT_RENOWN_LEVEL_TOAST,level)
    self.RenownLabel:SetTextColor(data.covenantColor:GetRGB())
    self:SetCovenantTextureKit(kit)
    SetupTextureKitOnFrames(kit,{[self.GlowLineTopBottom]="CovenantChoice-Celebration-%sGlowLine"},
        TextureKitConstants.SetVisibility,TextureKitConstants.UseAtlasSize)
    for _,key in ipairs(fades) do self[key]:SetAlpha(0) end
    self:SetupRewardVisuals(data.covenantID,level)
    local levels=C_CovenantSanctumUI.GetRenownLevels(data.covenantID)
    PlaySound(sounds[kit][level==#levels and 3 or levels[level].isMilestone and 2 or 1])
    self.bannerData=data
    self:SetAlpha(1)
    self:Show()
    self.ShowAnim:Stop()
    self.ShowAnim:Play()
end
function toast:OnMouseEnter()
    GameTooltip:SetOwner(self.RewardIconMouseOver,"ANCHOR_NONE")
    GameTooltip:SetPoint("LEFT",self.RewardIconMouseOver,"RIGHT",10,0)
    self:RefreshTooltip()
    local a=self.ShowAnim
    if a.HoldAlpha:IsPlaying() then a.HoldAlpha:Pause()
    elseif a.HoldAlpha:IsDone() then a.FadeAlpha:SetToAlpha(1) a.FadeAlpha:Pause() end
end
function toast:OnMouseLeave()
    self.ShowAnim.FadeAlpha:SetToAlpha(0)
    self.ShowAnim:Stop()
    self.ShowAnim:Play(false,1)
    GameTooltip_Hide(self)
end
function toast:OnHoldAnimStarted()
    if GameTooltip:GetOwner()==self.RewardIconMouseOver then self.ShowAnim.HoldAlpha:Pause() end
end
function toast:RefreshTooltip()
    local t=GameTooltip
    if t:GetOwner()~=self.RewardIconMouseOver then return end
    local data=self.bannerData
    local rewards=C_CovenantSanctumUI.GetRenownRewardsForLevel(data.covenantID,data.renownLevel)
    local function refresh() self:RefreshTooltip() end
    local single=not self.isCapstone and #rewards==1
    if self.isCapstone then
        GameTooltip_SetTitle(t,RENOWN_REWARD_CAPSTONE_TOOLTIP_TITLE)
        GameTooltip_AddNormalLine(t,RENOWN_REWARD_CAPSTONE_TOOLTIP_DESC)
        GameTooltip_AddBlankLineToTooltip(t)
        GameTooltip_AddHighlightLine(t,RENOWN_REWARD_CAPSTONE_TOOLTIP_DESC2)
    elseif single then
        local _,name,desc=RenownRewardUtil.GetRenownRewardInfo(rewards[1],refresh)
        GameTooltip_SetTitle(t,name)
        GameTooltip_AddNormalLine(t,desc)
    else
        GameTooltip_SetTitle(t,RENOWN_REWARD_MILESTONE_TOOLTIP_TITLE:format(data.renownLevel))
    end
    if not single then
        for _,reward in ipairs(rewards) do
            local _,name=RenownRewardUtil.GetRenownRewardInfo(reward,refresh)
            if name then GameTooltip_AddNormalLine(t,RENOWN_REWARD_TOOLTIP_REWARD_LINE:format(name)) end
        end
    end
    t:Show()
end
function toast:StopBanner() self.ShowAnim:Stop() self:Hide() end
function toast:OnAnimFinished() self:Hide() end
bind("CovenantRenownToastMixin",toast)
