-- Level 9. Blizzard_TokenUI, Blizzard_MailFrame and Blizzard_BuffFrame.
local st,installed,era=...
local function bind(name,methods)
    local t=_G
    if name then t=rawget(_G,name) end
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_interfacecontrols.lua"
            installed[#installed+1]=path
        end
    end
end
if era then
    bind(nil,{
        BackpackTokenFrame_IsShown=function() return BackpackTokenFrame.shouldShow end,
        GetNumWatchedTokens=function()
            if not BackpackTokenFrame.numWatchedTokens then BackpackTokenFrame_Update() end
            return BackpackTokenFrame.numWatchedTokens or 0
        end,
        BackpackTokenButton_OnClick=function(b)
            if IsModifiedClick("CHATLINK") then ChatFrameUtil.InsertLink(C_CurrencyInfo.GetCurrencyListLink(b.index)) end
        end,
        TokenFrame_OnEvent=function(_,event) if event=="CURRENCY_DISPLAY_UPDATE" then TokenFrame_Update() end end,
    })
    return
end
local function collapsed(self) return not self.elementData.isHeaderExpanded end
local function toggle(self)
    C_CurrencyInfo.ExpandCurrencyList(self.elementData.currencyIndex,self:IsCollapsed())
    TokenFrame:Update()
    TokenFrame.DetailFrame:ClearSelectionIfMissing()
end
bind("TokenHeaderMixin",{
    IsCollapsed=collapsed,ToggleCollapsed=toggle,
    Initialize=function(self,data)
        self.elementData=data
        self.Name:SetText(data.name or "")
        self.StateIcon:SetAtlas(self:IsCollapsed() and "common-button-list-plus" or "common-button-list-minus",TextureKitConstants.UseAtlasSize)
    end,
    OnMouseDown=function(self) self.Name:AdjustPointsOffset(1,-1) end,
    OnMouseUp=function(self) self.Name:AdjustPointsOffset(-1,1) end,
    OnClick=function(self) self:ToggleCollapsed() end,
})
bind("TokenSubHeaderMixin",{
    IsCollapsed=collapsed,ToggleCollapsed=toggle,
    Initialize=function(self,data)
        self.elementData=data
        self.Text:SetText(HIGHLIGHT_FONT_COLOR:WrapTextInColorCode(data.name))
        self.ToggleCollapseButton:RefreshIcon()
    end,
})
bind("TokenSubHeaderToggleCollapseButtonMixin",{
    GetHeader=function(self) return self:GetParent() end,
    OnClick=function(self) self:GetHeader():ToggleCollapsed() end,
    RefreshIcon=function(self)
        local atlas=self:GetHeader():IsCollapsed() and "campaign_headericon_closed" or "campaign_headericon_open"
        self:GetNormalTexture():SetAtlas(atlas,TextureKitConstants.UseAtlasSize)
        self:GetPushedTexture():SetAtlas(atlas.."pressed",TextureKitConstants.UseAtlasSize)
    end,
})

bind("MailMixin",{OnMouseWheel=function(self,value)
    local inbox=self.InboxFrame
    if value>0 then
        if inbox.PrevPageButton:IsEnabled() then inbox.PrevPageButton:PrevPage() end
    elseif inbox.NextPageButton:IsEnabled() then inbox.NextPageButton:NextPage() end
end})
local function pageButton(direction,delta)
    bind("Inbox"..direction.."Mixin",{
        OnClick=function(self) if self:IsEnabled() then self[direction](self) end end,
        [direction]=function()
            PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
            InboxFrame.pageNum=InboxFrame.pageNum+delta
            InboxFrame:GetMoreMail()
            InboxFrame:Update()
            if InputUtil.IsGamepadUIEnabled() then SmartNavigation:SelectTopLeftButton() end
        end,
    })
end
pageButton("NextPage",1)
pageButton("PrevPage",-1)

local buff={}
function buff:GetNextAuraForTooltip() return self.auraTooltipQueue and self.auraTooltipQueue[1] end
local function stop(self)
    BuffFrameTooltip:Hide()
    if self.auraTooltipTimer then self.auraTooltipTimer:Cancel(); self.auraTooltipTimer=nil end
end
function buff:ClearAuraTooltipQueue()
    self.auraTooltipQueue={}
    stop(self)
end
function buff:RemoveAuraForTooltip(id)
    local q=self.auraTooltipQueue
    if not q or id==nil then return end
    if id==self:GetNextAuraForTooltip() then stop(self) end
    for i,v in ipairs(q) do if v==id then table.remove(q,i); break end end
end
function buff:AddAuraForTooltip(id,priority)
    local q=self.auraTooltipQueue
    if not q or id==nil or not self:ShouldProcessTooltipQueue() or #q>=3 then return end
    for _,v in ipairs(q) do if v==id then return end end
    if priority then
        self:RemoveAuraForTooltip(self:GetNextAuraForTooltip())
        table.insert(q,1,id)
    else q[#q+1]=id end
end
bind("BuffFrameMixin",buff)

-- Camelot/StatusTrackingBarConstants.lua (indexed by BarsEnum).
local priority={2,3,4,0,1,5}
bind("StatusTrackingManagerMixin",{
    GetBarPriority=function(_,index) return priority[index] or -1 end,
    GetExpectedWidth=function() return InputUtil.IsGamepadUIEnabled() and 596 or 1192 end,
})

-- Blizzard_SwingTimer. The clock is shared with the client's frame tick.
local timer={}
function timer:GetBackground() return self.Background end
function timer:GetBorder() return self.Border end
function timer:GetStatusBar() return self.StatusBar end
function timer:GetStatusBarPip() return self:GetStatusBar().Pip end
function timer:GetTypeLabel() return self:GetStatusBar().TypeLabel end
function timer:GetTypeLabelShadow() return self:GetStatusBar().TypeLabelShadow end
function timer:GetTimeLabel() return self:GetStatusBar().TimeLabel end
function timer:HasSwingTimer() return self.swingDuration~=nil end
function timer:IsOutOfRange()
    if self.isInEditMode or self:HasSwingTimer() then return false end
    return self.isOutOfRange==true
end
function timer:ApplyRangePresentation()
    local dim=self:IsOutOfRange()
    local alpha=dim and 0.4 or 1
    self:GetBackground():SetAlpha(alpha)
    self:GetBorder():SetAlpha(alpha)
    self:GetStatusBar():SetAlpha(alpha)
    local color=dim and RED_FONT_COLOR or HIGHLIGHT_FONT_COLOR
    self:GetTypeLabel():SetTextColor(color:GetRGB())
    self:GetTimeLabel():SetTextColor(color:GetRGB())
end
function timer:SetOutOfRange(value)
    if self.isOutOfRange~=value then
        self.isOutOfRange=value
        self:ApplyRangePresentation()
    end
end
function timer:IsRangeCheckEnabled() return self.isRangeCheckEnabled==true end
function timer:UpdateRangeState()
    self:SetOutOfRange(self:IsRangeCheckEnabled() and C_SwingTimer.IsTargetWithinSwingRange(self.swingType)==false)
end
function timer:UpdateRangeCheckRegistration()
    local enabled=self:ShouldCheckRange()
    if enabled~=self:IsRangeCheckEnabled() then
        self.isRangeCheckEnabled=enabled
        C_SwingTimer.EnableRangeCheck(self.swingType,enabled)
    end
end
function timer:ClearSwingTimer()
    self.swingDuration,self.swingEndTime=nil,nil
    self:SetScript("OnUpdate",nil)
    self:GetStatusBar():SetValue(0)
    self:GetStatusBarPip():Hide()
    self:GetTimeLabel():SetText("0.0")
    self:ApplyRangePresentation()
end
function timer:ResetSwingTimer(duration)
    if not duration or duration<=0 then return end
    self.swingDuration,self.swingEndTime=duration,GetTime()+duration
    self:SetScript("OnUpdate",self.OnUpdate)
    self:GetStatusBar():SetValue(0)
    self:GetStatusBarPip():Show()
    self:GetTimeLabel():SetFormattedText("%.1f",duration)
    self:ApplyRangePresentation()
end
function timer:OnUpdate()
    if not self:HasSwingTimer() then return end
    local left=self.swingEndTime-GetTime()
    if left<=0 then self:ClearSwingTimer(); return end
    self:GetStatusBar():SetValue((self.swingDuration-left)/self.swingDuration)
    self:GetTimeLabel():SetFormattedText("%.1f",left)
end
function timer:HasOffHandWeapon()
    local _,v=UnitAttackSpeed("player")
    return v~=nil and v>0
end
function timer:HasRangedWeapon()
    local _,_,v=UnitAttackSpeed("player")
    return v~=nil and v>0
end
function timer:HasAppropriateWeapon()
    if self.swingType==Enum.PlayerSwingType.OffHand then return self:HasOffHandWeapon() end
    if self.swingType==Enum.PlayerSwingType.Ranged then return self:HasRangedWeapon() end
    return true
end
function timer:GetEquippedSwingDuration()
    local main,off,ranged=UnitAttackSpeed("player")
    if self.swingType==Enum.PlayerSwingType.OffHand then return off end
    if self.swingType==Enum.PlayerSwingType.Ranged then return ranged end
    return main
end
function timer:ResetSwingTimerForEquippedWeapon()
    if self:HasSwingTimer() and self:ShouldHandleSwing() then self:ResetSwingTimer(self:GetEquippedSwingDuration()) end
end
local function enabled() return CVarCallbackRegistry:GetCVarValueBool("showSwingTimer") end
function timer:ShouldDisplaySwing()
    local v=Enum.EditModeSwingTimerVisibility
    return self.visibility==v.Always or self.visibility==v.InCombat
end
function timer:ShouldHandleSwing() return self:HasAppropriateWeapon() and self:ShouldDisplaySwing() end
function timer:ShouldCheckRange() return not not enabled() and self:ShouldHandleSwing() end
function timer:ShouldClearSwing() return self:HasSwingTimer() and (not enabled() or not self:ShouldHandleSwing()) end
function timer:ShouldBeShown()
    if self.isInEditMode then return true end
    if not enabled() or not self:HasAppropriateWeapon() then return false end
    if self.visibility==Enum.EditModeSwingTimerVisibility.InCombat then return UnitAffectingCombat("player") end
    return self.visibility~=Enum.EditModeSwingTimerVisibility.Hidden
end
function timer:UpdateShownState()
    self:SetShown(self:ShouldBeShown())
    self:UpdateRangeState()
end
function timer:SetIsInEditMode(value)
    self.isInEditMode=value
    self:UpdateShownState()
    self:ApplyRangePresentation()
end
function timer:UpdateFrameState()
    self:UpdateRangeCheckRegistration()
    self:UpdateShownState()
    if self:ShouldClearSwing() then self:ClearSwingTimer() end
end
function timer:UpdateShownStateAndRegistration()
    self:UpdateFrameState()
    SwingTimerManagerFrame:UpdateSwingEventRegistration()
end
function timer:OnEvent(event,a,b,c)
    if event=="PLAYER_SWING" then
        if self.swingType==b and self:ShouldDisplaySwing() then self:ResetSwingTimer(a) end
    elseif event=="PLAYER_SWING_RANGE_UPDATE" then
        if self.swingType==a then self:SetOutOfRange(c and not b) end
    elseif event=="PLAYER_IN_COMBAT_CHANGED" then self:UpdateShownState()
    elseif event=="PLAYER_TARGET_CHANGED" then self:UpdateRangeState()
    elseif event=="WEAPON_SLOT_CHANGED" then
        self:UpdateFrameState()
        self:ResetSwingTimerForEquippedWeapon()
    elseif event=="PLAYER_ENTERING_WORLD" or (a=="player" and (event=="UNIT_INVENTORY_CHANGED" or event=="UNIT_ATTACK_SPEED")) then
        self:UpdateFrameState()
    end
end
function timer:InitializeBarPresentation()
    self:GetTypeLabel():SetText(self.typeText)
    local bar,pip=self:GetStatusBar(),self:GetStatusBarPip()
    bar:SetStatusBarTexture(self.barTexture)
    pip:ClearAllPoints()
    pip:SetPoint("RIGHT",bar:GetStatusBarTexture(),"RIGHT",0,0)
end
function timer:OnLoad()
    EditModeSystemMixin.OnSystemLoad(self)
    SwingTimerManagerFrame:RegisterFrame(self)
    self:InitializeBarPresentation()
    self:ClearSwingTimer()
    self:UpdateShownStateAndRegistration()
end
function timer:OnHide()
    EditModeSystemMixin.OnSystemHide(self)
    self:ClearSwingTimer()
end
bind("SwingTimerMixin",timer)

local manager={}
local shared={"PLAYER_IN_COMBAT_CHANGED","PLAYER_TARGET_CHANGED","WEAPON_SLOT_CHANGED","PLAYER_ENTERING_WORLD","PLAYER_SWING_RANGE_UPDATE"}
local unit={"UNIT_ATTACK_SPEED","UNIT_INVENTORY_CHANGED"}
function manager:OnLoad()
    self.swingTimerFrames={}
    CVarCallbackRegistry:RegisterCallback("showSwingTimer",self.OnShowSwingTimerCVarChanged,self)
    self:UpdateSharedEventRegistration()
end
function manager:RegisterFrame(frame) table.insert(self.swingTimerFrames,frame) end
function manager:OnEvent(event,...)
    for _,frame in ipairs(self.swingTimerFrames) do frame:OnEvent(event,...) end
    if event=="WEAPON_SLOT_CHANGED" or event=="PLAYER_ENTERING_WORLD" or event=="UNIT_ATTACK_SPEED" then
        self:UpdateSwingEventRegistration()
    end
end
function manager:OnShowSwingTimerCVarChanged()
    self:UpdateSharedEventRegistration()
    for _,frame in ipairs(self.swingTimerFrames) do frame:UpdateFrameState() end
    self:UpdateSwingEventRegistration()
end
function manager:UpdateSharedEventRegistration()
    if enabled() then
        FrameUtil.RegisterFrameForEvents(self,shared)
        FrameUtil.RegisterFrameForUnitEvents(self,unit,"player")
    else
        FrameUtil.UnregisterFrameForEvents(self,shared)
        FrameUtil.UnregisterFrameForEvents(self,unit)
        if self:IsEventRegistered("PLAYER_SWING") then self:UnregisterEvent("PLAYER_SWING") end
    end
end
function manager:ShouldRegisterSwingEvent()
    if enabled() then
        for _,frame in ipairs(self.swingTimerFrames) do
            if frame:ShouldHandleSwing() then return true end
        end
    end
    return false
end
function manager:UpdateSwingEventRegistration()
    if self:ShouldRegisterSwingEvent() then
        if not self:IsEventRegistered("PLAYER_SWING") then self:RegisterEvent("PLAYER_SWING") end
    elseif self:IsEventRegistered("PLAYER_SWING") then self:UnregisterEvent("PLAYER_SWING") end
end
bind("SwingTimerManagerMixin",manager)
