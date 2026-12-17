local st,installed=...
if not rawget(_G,"SocialUIBattleNetControlsContainerMixin") then return end
local function bind(name,methods)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_socialbnet.lua"
            installed[#installed+1]=path
        end
    end
end

-- Blizzard_SharedXML/AccountUtil.lua. BNGetInfo reads the configured social account.
bind(nil,{
    BNet_GetBattleTagSelf=function()
        local _,tag=BNGetInfo()
        return tag or ""
    end,
    BNet_GetBroadcastTextSelf=function()
        local _,_,_,text=BNGetInfo()
        return text or ""
    end,
    BNet_GetBattleTagComponents=function(tag)
        if not tag then return end
        local prefix,suffix=string.split("#",tag)
        return {prefix=prefix,tagSplitSymbol="#",suffix=suffix}
    end,
})

-- Blizzard_SocialUI/Mainline/SocialUITemplates.lua, Battle.net controls.
local status,menu,tag,copy={},{},{},{}
local scaleEvent="TextSizeManager.OnTextScaleUpdated"
local function hideTooltip() GetAppropriateTooltip():Hide() end
local function title(self,label,color)
    local tip=GetAppropriateTooltip()
    tip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip_SetTitle(tip,label,color)
    tip:Show()
end
function status:OnLoad()
    WowStyle1DropdownMixin.OnLoad(self)
    self:SetWidth(54)
end
function status:OnShow()
    self:RegisterEvent("BN_INFO_CHANGED")
    self:RefreshPresenceTypeSelf()
    self:InitializeMenu()
end
function status:OnHide() self:UnregisterEvent("BN_INFO_CHANGED") end
function status:OnEvent()
    self:RefreshPresenceTypeSelf()
    self:GenerateMenu()
end
function status:RefreshPresenceTypeSelf() self.presenceTypeSelf=SocialUIUtil.GetPresenceTypeSelf() end
function status:InitializeMenu()
    local function selected(value) return value==self.presenceTypeSelf end
    local function choose(value)
        if selected(value) then return end
        self.presenceTypeSelf=value
        SocialUIUtil.SetBattleNetPresenceFromSocialUIPresence(value)
    end
    local function icon(value)
        local size=self.presenceIconSizeForDropdown
        return CreateAtlasMarkup(SocialUIUtil.GetIconForPresenceType(value),size,size)
    end
    self:SetSelectionTranslator(function(selection) return icon(selection.data) end)
    self:SetupMenu(function(_,root)
        root:SetTag("MENU_SOCIAL_UI_BATTLE_NET_PRESENCE")
        local function radio(value,label)
            local text=SOCIAL_UI_PRESENCE_TYPE_DROPDOWN_FORMAT:format(icon(value),label)
            local item=root:CreateButton(text,nop,value)
            item:SetIsSelected(selected)
            item:SetResponder(choose)
            item:AddInitializer(SocialUIUtil.InitializeUserScaledDropdownButton)
        end
        local p=Enum.SocialUIPresenceType
        radio(p.Online,SOCIAL_UI_PRESENCE_TYPE_LABEL_ONLINE)
        radio(p.Away,SOCIAL_UI_PRESENCE_TYPE_LABEL_AWAY)
        radio(p.Busy,SOCIAL_UI_PRESENCE_TYPE_LABEL_BUSY)
        radio(p.AppearOffline,SOCIAL_UI_PRESENCE_TYPE_LABEL_APPEAR_OFFLINE)
    end)
    self:SetScript("OnEnter",function()
        local label=SocialUIUtil.GetLabelForPresenceType(self.presenceTypeSelf)
        local tip=GetAppropriateTooltip()
        tip:SetOwner(self,"ANCHOR_RIGHT",-18,0)
        GameTooltip_AddNormalLine(tip,SOCIAL_UI_PRESENCE_TYPE_DROPDOWN_TOOLTIP_FORMAT:format(HIGHLIGHT_FONT_COLOR:WrapTextInColorCode(label)))
        tip:Show()
    end)
    self:SetScript("OnLeave",hideTooltip)
end
bind("SocialUIOnlineStatusDropdownMixin",status)
function menu:OnShow() self:Refresh() end
function menu:Refresh()
    self:SetupMenu(function(_,root)
        root:SetTag("MENU_SOCIAL_UI_BATTLE_NET_BAR")
        if self:ShouldShowIgnoreListMenuOption() then
            local b=root:CreateButton(SOCIAL_UI_MENU_IGNORE_LIST_BUTTON_LABEL,function()
                self:SocialUIRequestToggleSideWindow(SocialUISideWindowType.IgnoreListFrame)
            end)
            b:AddInitializer(SocialUIUtil.InitializeUserScaledDropdownButton)
        end
    end)
end
function menu:OnMouseDown() self.Icon:AdjustPointsOffset(1,-1) end
function menu:OnMouseUp() self.Icon:AdjustPointsOffset(-1,1) end
function menu:OnEnter() self:ShowTooltip() end
function menu:ShowTooltip() title(self,SOCIAL_UI_BATTLE_NET_BAR_MENU_BUTTON_LABEL) end
menu.OnLeave=hideTooltip
function menu:ShouldShowIgnoreListMenuOption() return not C_Glue.IsOnGlueScreen() end
function menu:HasAnyAvailableMenuOptions() return self:ShouldShowIgnoreListMenuOption() end
bind("SocialUIBattleNetMenuButtonMixin",menu)
function tag:ShowBestDisplayTextAndButton()
    if not BNFeaturesEnabled() then return end
    local connected=BNConnected()
    if connected then self:ShowBattleTag() else self:ShowBattleNetUnavailableNotice() end
    self.BattleNetUnavailableNoticeButton:SetShown(not connected)
    self.CopyBattleTagToClipboardButton:SetShown(connected)
end
function tag:ShowBattleNetUnavailableNotice()
    self.DisplayText:SetText(NORMAL_FONT_COLOR:WrapTextInColorCode(SOCIAL_UI_BATTLE_NET_UNAVAILABLE_NOTICE))
end
function tag:ShowBattleTag()
    self.battleTag=BNet_GetBattleTagSelf()
    local parts=BNet_GetBattleTagComponents(self.battleTag)
    self.DisplayText:SetText(BATTLE_TAG_FONT_COLOR:WrapTextInColorCode(parts.prefix or "")
        ..BATTLE_TAG_SUFFIX_FONT_COLOR:WrapTextInColorCode(parts.tagSplitSymbol or "")
        ..BATTLE_TAG_SUFFIX_FONT_COLOR:WrapTextInColorCode(parts.suffix or ""))
end
function tag:OnEnter() self:ShowTooltipIfTruncated() end
function tag:ShowTooltipIfTruncated()
    if not self.DisplayText or not self.DisplayText:IsTruncated() then return end
    local tip=GetAppropriateTooltip()
    tip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip_AddNormalLine(tip,self.DisplayText:GetText(),false)
    tip:Show()
end
tag.OnLeave=hideTooltip
bind("SocialUIPersonalBattleTagDisplayMixin",tag)
function copy:OnLoad() self:SetDisplacedRegions(1,-1,self.Icon,self.HighlightTexture) end
function copy:OnEnter()
    ButtonStateBehaviorMixin.OnEnter(self)
    self:AddTooltip()
end
function copy:AddTooltip() title(self,SOCIAL_UI_BATTLE_TAG_COPY_BUTTON_LABEL,HIGHLIGHT_FONT_COLOR) end
function copy:OnLeave()
    ButtonStateBehaviorMixin.OnLeave(self)
    hideTooltip()
end
function copy:OnClick()
    self:CopyBattleTagToClipboard()
    self:DisplayCopiedNotice()
    PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
end
function copy:CopyBattleTagToClipboard()
    local battleTag=BNet_GetBattleTagSelf()
    CopyToClipboard(battleTag)
end
function copy:DisplayCopiedNotice() ChatFrameUtil.AddSystemMessage(SOCIAL_UI_PERSONAL_BATTLE_TAG_COPIED_NOTICE) end
bind("SocialUICopyBattleTagToClipboardButtonMixin",copy)
bind("SocialUIBattleNetUnavailableNoticeButtonMixin",{
    OnClick=function(self) self:SocialUIRequestToggleSideWindow(SocialUISideWindowType.BattleNetUnavailableNoticeFrame) end,
})

local controls={}
local events={"BN_CONNECTED","BN_DISCONNECTED","BN_INFO_CHANGED","PLAYER_ENTERING_WORLD","PLAYER_FLAGS_CHANGED","FRAMES_LOADED"}
function controls:OnLoad()
    local status=self.OnlineStatusDropdown
    status.Text:ClearAllPoints()
    status.Text:SetPoint("TOPRIGHT",status.Arrow,"LEFT",40,0)
    status.Text:SetPoint("TOPLEFT",8,-8)
end
function controls:OnShow()
    FrameUtil.RegisterFrameForEvents(self,events)
    EventRegistry:RegisterCallback(scaleEvent,self.LayoutPersonalBattleTagDisplayText,self)
    self:FullRefresh()
end
function controls:OnHide()
    FrameUtil.UnregisterFrameForEvents(self,events)
    EventRegistry:UnregisterCallback(scaleEvent,self)
end
function controls:RefreshElementVisibility()
    local enabled,connected=BNFeaturesEnabled(),BNConnected()
    self.OnlineStatusDropdown:SetShown(enabled)
    self.PersonalBattleTagDisplay:SetShown(enabled)
    self.BattleNetBackground:SetShown(enabled)
    self.BattleNetMenuButton:SetShown(self.BattleNetMenuButton:HasAnyAvailableMenuOptions())
    if not connected then self.BattleNetMenuButton:SocialUIRequestHideSideWindow(SocialUISideWindowType.BattleNetBroadcastFrame) end
end
function controls:FullRefresh()
    self:RefreshElementVisibility()
    self:RefreshPersonalBattleTagDisplay()
end
function controls:OnEvent() self:FullRefresh() end
function controls:RefreshPersonalBattleTagDisplay()
    self.PersonalBattleTagDisplay:ShowBestDisplayTextAndButton()
    self:LayoutPersonalBattleTagDisplayText()
end
function controls:LayoutPersonalBattleTagDisplayText()
    local display=self.PersonalBattleTagDisplay
    local text=display.DisplayText
    local available=self.BattleNetBackground:GetCenter()-display:GetLeft()
    local width=text:GetUnboundedStringWidth()
    text:ClearAllPoints()
    if width/2<=available then
        text:SetPoint("CENTER",self.BattleNetBackground,"CENTER")
        text:SetJustifyH("CENTER")
        text:SetWidth(width)
    else
        text:SetPoint("LEFT",display,"LEFT",4,0)
        text:SetJustifyH("LEFT")
        local button=display.CopyBattleTagToClipboardButton
        if not button:IsShown() then button=display.BattleNetUnavailableNoticeButton end
        text:SetWidth(math.min(width,display:GetWidth()-button:GetWidth()-16))
    end
end
bind("SocialUIBattleNetControlsContainerMixin",controls)

local function sound() PlaySound(SOUNDKIT.IG_CHAT_EMOTE_BUTTON) end
bind("SocialUIBattleNetUnavailableNoticeFrameMixin",{
    OnShow=function(self)
        EventRegistry:RegisterCallback(scaleEvent,self.Refresh,self)
        self:Refresh()
        sound()
    end,
    OnHide=function(self)
        EventRegistry:UnregisterCallback(scaleEvent,self)
        sound()
    end,
    Refresh=function(self) self:Layout() end,
})
local broadcast={}
local messageEvents={"BN_CUSTOM_MESSAGE_CHANGED","BN_CUSTOM_MESSAGE_LOADED"}
local function close(self) self:SocialUIRequestHideSideWindow(SocialUISideWindowType.BattleNetBroadcastFrame) end
function broadcast:OnLoad() self:InitializeBroadcastFrameElements() end
function broadcast:InitializeBroadcastFrameElements()
    local function submit() self:SetBroadcast() end
    self.EditBox:SetScript("OnEnterPressed",submit)
    self.UpdateButton:SetScript("OnClick",submit)
    self.CancelButton:SetScript("OnClick",function() close(self) end)
end
function broadcast:OnShow()
    FrameUtil.RegisterFrameForEvents(self,messageEvents)
    EventRegistry:RegisterCallback(scaleEvent,self.Layout,self)
    self:FullRefresh()
    sound()
end
function broadcast:OnHide()
    FrameUtil.UnregisterFrameForEvents(self,messageEvents)
    EventRegistry:UnregisterCallback(scaleEvent,self)
    self.EditBox:ClearFocus()
    sound()
end
function broadcast:OnEvent(event,account)
    if event=="BN_CUSTOM_MESSAGE_LOADED" or (event=="BN_CUSTOM_MESSAGE_CHANGED" and not account) then
        self:RefreshBroadcastText()
    end
end
function broadcast:OnMouseDown() self.EditBox:SetFocus() end
function broadcast:FullRefresh()
    self:RefreshBroadcastText()
    self.EditBox:SetFocus()
    self:Layout()
end
function broadcast:RefreshBroadcastText()
    local text=BNet_GetBroadcastTextSelf()
    self.EditBox:SetText(text)
end
function broadcast:SetBroadcast()
    local text=self.EditBox:GetText()
    if text~=BNet_GetBroadcastTextSelf() then C_BattleNet.SetCustomMessage(text) end
    close(self)
end
bind("SocialUIBattleNetBroadcastFrameMixin",broadcast)
bind("SocialUIBattleNetBroadcastEditBoxMixin",{
    OnTextChanged=function(self) self:RefreshPromptTextVisibility() end,
    RefreshPromptTextVisibility=function(self) self.PromptText:SetShown(self:GetText()=="") end,
    OnEscapePressed=function(self) self:ClearFocus() end,
})
