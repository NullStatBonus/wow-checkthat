-- Level 9. Blizzard_BuffFrame/BuffFrame.lua in both client trees.
local st,installed,era=...
if not rawget(_G,"AuraFrameMixin") then return end
local function bind(name,methods)
    local mixin=rawget(_G,name)
    if not mixin then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and mixin[key]==st.generated[path] then
            installed[#installed+1]=path
            mixin[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_buffframe.lua"
        end
    end
end
-- UnitFrame_Initialize assigns this before the first aura update.
if PlayerFrame and not PlayerFrame.unit then PlayerFrame.unit="player" end

local fader,container={},{}
function fader:Init(period,low,high)
    self.period,self.minAlpha,self.maxAlpha=period,low,high
    self.Animation:SetDuration(period/2)
    self:Play()
end
function fader:GetSmoothAlpha()
    return self.minAlpha+(self.maxAlpha-self.minAlpha)*self.Animation:GetSmoothProgress()
end
function container:OnLoad()
    self.WarningFader:Init(self.auraWarningFlashPeriod,self.auraWarningMinAlpha,self.auraWarningMaxAlpha)
end
function container:GetAuraWarningAlphaForDuration(duration)
    if duration and duration<BUFF_WARNING_TIME then return self.WarningFader:GetSmoothAlpha() end
    return self.auraWarningMaxAlpha
end
local function corner(c)
    return (c.addIconsToTop and "BOTTOM" or "TOP")..(c.addIconsToRight and "LEFT" or "RIGHT")
end
function container:UpdateGridLayout(rows,skip)
    local old=self.currentGridLayoutInfo
    local h,pad,n=self.isHorizontal,self.iconPadding,self.iconStride
    local right,up=self.addIconsToRight,self.addIconsToTop
    local cfg={isHorizontal=h,iconPadding=pad,iconStride=n,addIconsToRight=right,addIconsToTop=up}
    if old and old.addIconsToRight==right and old.addIconsToTop==up then
        cfg.anchor=old.anchor
        if old.isHorizontal==h and old.iconPadding==pad and old.iconStride==n then cfg.layout=old.layout end
    else
        cfg.anchor=AnchorUtil.CreateAnchor(corner(self),self,corner(self))
    end
    local create=h and GridLayoutUtil.CreateStandardGridLayout or GridLayoutUtil.CreateVerticalGridLayout
    cfg.layout=cfg.layout or create(n,pad,pad,right and 1 or -1,up and 1 or -1)
    local enabled={}
    for _,row in ipairs(rows) do
        if row.hasValidInfo or row.isExample or row.isAuraAnchor then enabled[#enabled+1]=row end
    end
    if skip then rows=enabled end
    local width,height,scale=h and 30 or 60,h and 40 or 30,self.iconScale or 1
    local point,relative=right and "LEFT" or "RIGHT",right and "RIGHT" or "LEFT"
    if h then point,relative=up and "BOTTOM" or "TOP",up and "TOP" or "BOTTOM" end
    for _,row in ipairs(rows) do
        row:SetScale(scale)
        row:SetSize(width,height)
        row.Icon:ClearAllPoints()
        row.Icon:SetPoint(point,row,point)
        row.Duration:ClearAllPoints()
        row.Duration:SetPoint(point,row.Icon,relative)
    end
    self:GetParent():UpdateSize(width,height,n or 1,pad or 0,scale,h,#enabled)
    GridLayoutUtil.ApplyGridLayout(rows,cfg.anchor,cfg.layout)
    self.currentGridLayoutInfo=cfg
end
bind("AuraContainerWarningFaderMixin",fader)
bind("AuraContainerMixin",container)

local frame,listener,base={},{},{}
function frame:AuraFrame_OnLoad()
    self.auraFrames={}
    for i=1,self.maxAuras do self.auraFrames[i]=CreateFrame("Button",nil,self.AuraContainer,"AuraButtonTemplate") end
    for _,anchor in ipairs(self.PrivateAuraAnchors or {}) do table.insert(self.auraFrames,anchor) end
    self:UpdateGridLayout()
end
function frame:IsExpanded() return true end
function frame:ShouldShowAura(row) return self:IsExpanded() or not row.hideUnlessExpanded end
function frame:UpdateAuras() self.auraInfo={} end
function frame:Update()
    self:UpdateAuras()
    self:UpdateAuraButtons()
end
function frame:HasActiveAura() return #self.auraInfo>=1 end
function frame:GetLastActiveAuraFrame()
    local last
    for _,button in ipairs(self.auraFrames) do
        if not button.hasValidInfo then break end
        last=button
    end
    return last
end
function frame:UpdateAuraButtons()
    local index=1
    for _,button in ipairs(self.auraFrames) do
        if not button.isAuraAnchor then
            button.isExample,button.hasValidInfo=false,false
            local row
            while self.auraInfo and index<=#self.auraInfo do
                local candidate=self.auraInfo[index]
                index=index+1
                if self:ShouldShowAura(candidate) then row=candidate; break end
            end
            if self.auraInfo then button:SetShown(row~=nil) else button:Hide() end
            if row then button.hasValidInfo=true; button:Update(row) end
        end
    end
    if not era and InputUtil.IsGamepadUIEnabled() and SmartNavigation:GetActiveFrame()==self then
        if not self:HasActiveAura() then
            local other=self==BuffFrame and DebuffFrame or BuffFrame
            if not other:SetGamepadFocus() then self:ClearGamepadFocus() end
            return
        end
        local button=SmartNavigation:GetCurrentButton()
        if button and not button:IsShown() then SmartNavigation:SelectButton(self:GetLastActiveAuraFrame()) end
    end
end
function frame:UpdateGridLayout()
    self.AuraContainer:UpdateGridLayout(self.auraFrames,self.doNotAnchorDisabledFrames)
    self:UpdateAuraContainerAnchor()
end
function frame:UpdateAuraContainerAnchor() self.AuraContainer:ClearAllPoints() end
function frame:UpdateSize(w,h,n,pad,scale,horizontal,enabled)
    local visible=self.ignoreDisabledAurasForSize
    local across=visible and math.min(n,enabled) or n
    local down=math.ceil((visible and enabled or self.maxAuras)/n)
    local width=(w+pad)*(horizontal and across or down)
    local height=(h+pad)*(horizontal and down or across)
    local toggle=self.CollapseAndExpandButton
    if toggle then
        if horizontal then width=width+toggle:GetWidth() else height=height+toggle:GetHeight() end
    end
    self:SetSize(width*scale,height*scale)
end
function listener:AuraFrameEventListener_OnLoad()
    self:RegisterUnitEvent("UNIT_AURA","player","vehicle")
    for _,name in ipairs({"GROUP_ROSTER_UPDATE","PLAYER_SPECIALIZATION_CHANGED","PLAYER_ENTERING_WORLD","PLAYER_IN_COMBAT_CHANGED"}) do
        self:RegisterEvent(name)
    end
end
function listener:AuraFrameEventListener_OnEvent(event,unit,delta)
    if event=="UNIT_AURA" then
        if unit==PlayerFrame.unit and delta and (delta.isFullUpdate or #(delta.addedAuras or {})>0 or
            #(delta.updatedAuraInstanceIDs or {})>0 or #(delta.removedAuraInstanceIDs or {})>0) then
            if era then self:Update() else self:Update(delta) end
        end
    elseif event=="PLAYER_IN_COMBAT_CHANGED" then self:UpdateShownState()
    elseif event=="PLAYER_ENTERING_WORLD" or event=="GROUP_ROSTER_UPDATE" or event=="PLAYER_SPECIALIZATION_CHANGED" then self:Update() end
end
function base:GetIconLimitSettingEnum() return Enum.EditModeAuraFrameSetting.IconLimitBuffFrame end
function base:UpdateAuraContainerAnchor()
    AuraFrameMixin.UpdateAuraContainerAnchor(self)
    self.AuraContainer:SetPoint(corner(self.AuraContainer))
end
function base:UpdateGridLayout(icons)
    self.AuraContainer:UpdateGridLayout(icons or self.auraFrames,self.doNotAnchorDisabledFrames)
    self:UpdateAuraContainerAnchor()
end
bind("AuraFrameMixin",frame)
bind("AuraFrameEventListenerMixin",listener)
bind("BaseAuraFrameMixin",base)
local edit={}
function edit:IsEditing() return self.isInEditMode end
function edit:SetIsEditing(value)
    if value~=self.isInEditMode then self.isInEditMode=value; self:UpdateShownState() end
end
function edit:ShouldBeShown()
    if self:IsEditing() then return true end
    if self.visibleSetting then
        local settings=Enum.CooldownViewerVisibleSetting
        if self.visibleSetting==settings.Hidden then return false end
        if self.visibleSetting==settings.InCombat then return UnitAffectingCombat("player") end
        if self.visibleSetting~=settings.Always then assertsafe(false,"Unknown value for visible setting: %s",tostring(self.visibleSetting)) end
    end
    return true
end
function edit:UpdateShownState()
    local shown=self:ShouldBeShown()
    if shown~=self:IsShown() then
        self:SetShown(shown)
        if shown then self:Update() end
    end
end
function edit:UpdateAuraButtons()
    if not self:TryEditModeUpdateAuraButtons() then AuraFrameMixin.UpdateAuraButtons(self) end
end
bind("AuraFrameEditModeMixin",edit)
bind("AuraFrameEditModeMixin",frame)
local button={}
function button:OnLoad()
    self:RegisterForClicks("LeftButtonUp","RightButtonUp")
    self:UpdateAuraType(nil)
    self:SetupDebuffBorderTexture()
end
function button:GetID()
    if self.isExample then return nil end
    return self.buttonInfo.ID
end
function button:GetFilter()
    if self.isExample then return nil end
    if self.auraType=="Buff" or self.auraType=="TempEnchant" then return "HELPFUL" end
    if self.auraType=="Debuff" or self.auraType=="DeadlyDebuff" then return "HARMFUL" end
    return nil
end
function button:UpdateAuraType(kind)
    self.auraType=kind
    self.Symbol:Hide()
    if kind=="Buff" or kind=="TempEnchant" then
        self.DebuffBorder:Hide()
        self.TempEnchantBorder:SetShown(kind=="TempEnchant")
    elseif kind=="Debuff" or kind=="DeadlyDebuff" then
        AuraUtil.SetAuraBorderAtlas(self.DebuffBorder)
        self.DebuffBorder:Show()
        self.TempEnchantBorder:Hide()
    end
end
local function remaining(info)
    local t=(info.expirationTime or 0)-GetTime()
    if info.timeMod and info.timeMod>0 then t=t/info.timeMod end
    return t
end
function button:CalculateTimeLeft() self.timeLeft=math.max(remaining(self.buttonInfo),0) end
function button:UpdateExpirationTime(info)
    if self.isExample then return end
    if info.expirationTime and info.expirationTime>0 then
        self.Duration:SetShown(GetCVarBool("buffDurations"))
        if info.timeMod and info.timeMod>0 then self.timeMod=info.timeMod end
        if not self.timeLeft then self:SetScript("OnUpdate",self.OnUpdate) end
        self.timeLeft=remaining(info)
    else
        self.Duration:Hide()
        self:SetScript("OnUpdate",nil)
        self.timeLeft=nil
        self:SetAlpha(1)
    end
end
function button:UpdateDuration(time)
    if self.isExample then return end
    local shown=time and GetCVarBool("buffDurations")
    self.Duration:SetShown(shown)
    if shown then
        self.Duration:SetFormattedText(SecondsToTimeAbbrev(time))
        local c=time<BUFF_DURATION_WARNING_TIME and HIGHLIGHT_FONT_COLOR or NORMAL_FONT_COLOR
        self.Duration:SetVertexColor(c.r,c.g,c.b)
    end
end
local function tooltip(self,unit)
    if self.deadlyInstanceID then GameTooltip:SetUnitDebuffByAuraInstanceID(unit,self.deadlyInstanceID,self:GetFilter())
    elseif self.buttonInfo.auraInstanceID then GameTooltip:SetUnitAuraByAuraInstanceID(PlayerFrame.unit,self.buttonInfo.auraInstanceID)
    else GameTooltip:SetUnitAura(unit,self.buttonInfo.index,self:GetFilter()) end
end
function button:OnEnter()
    if self.isExample then return end
    if not era and InputUtil.IsGamepadUIEnabled() and BuffFrame then BuffFrame:ClearAuraTooltipQueue() end
    GameTooltip:SetOwner(self,"ANCHOR_BOTTOMLEFT")
    if self.auraType=="TempEnchant" then GameTooltip:SetInventoryItem("player",self:GetID()); return end
    GameTooltip:SetFrameLevel(self:GetFrameLevel()+2)
    tooltip(self,PlayerFrame.unit)
end
function button:OnLeave() if not self.isExample then GameTooltip:Hide() end end
function button:Update(info)
    if self.isExample then return end
    self:UpdateAuraType(info.auraType)
    self.buttonInfo,self.unit=info,PlayerFrame.unit
    if self:GetFilter()=="HARMFUL" then
        AuraUtil.SetAuraBorderAtlas(self.DebuffBorder,info.debuffType,self:GetParent().showDispelType)
        AuraUtil.SetAuraSymbol(self.Symbol,info.debuffType)
    end
    self:UpdateExpirationTime(info)
    self.Icon:SetTexture(info.texture)
    if info.count>1 then self.Count:SetText(info.count); self.Count:Show() else self.Count:Hide() end
    if self.auraType=="TempEnchant" then return end
    local tip=info.helpTipInfo
    if tip and not GetCVarBitfield(tip.cvarBitfield,tip.bitfieldFlag) then HelpTip:Show(self,tip,self) end
    if GameTooltip:IsOwned(self) then tooltip(self,self.unit) end
end
function button:OnUpdate()
    if self.isExample or not self.buttonInfo then return end
    if self.auraType=="TempEnchant" then
        if PlayerFrame.unit~="player" then self:Hide(); return end
        if GameTooltip:IsOwned(self) then self:OnEnter() end
    end
    local parent=self:GetParent()
    if parent and parent.GetAuraWarningAlphaForDuration then self:SetAlpha(parent:GetAuraWarningAlphaForDuration(self.timeLeft)) end
    self:CalculateTimeLeft()
    securecall(self.UpdateDuration,self,self.timeLeft)
    if SMALLER_AURA_DURATION_FONT_MIN_THRESHOLD then
        local small=self.timeLeft>SMALLER_AURA_DURATION_FONT_MIN_THRESHOLD and
            (not SMALLER_AURA_DURATION_FONT_MAX_THRESHOLD or self.timeLeft<SMALLER_AURA_DURATION_FONT_MAX_THRESHOLD)
        self.Duration:SetFontObject(small and SMALLER_AURA_DURATION_FONT or DEFAULT_AURA_DURATION_FONT)
        self.Duration:SetPoint("TOP",self,"BOTTOM",0,small and SMALLER_AURA_DURATION_OFFSET_Y or 0)
    end
    if GameTooltip:IsOwned(self) and not self:GetID() then tooltip(self,PlayerFrame.unit) end
end
function button:OnClick(mouse)
    if self.isExample then return end
    if self.auraType=="TempEnchant" then
        if mouse=="RightButton" then
            if era then
                local id=self:GetID()
                if id==16 or id==17 or id==18 then CancelItemTempEnchantment(id-15) end
            elseif self.buttonInfo.OnCancel then self.buttonInfo.OnCancel() end
        end
    elseif self:GetFilter() then
        EventRegistry:TriggerEvent("BuffButton.OnClick",self,mouse)
        if mouse=="RightButton" and self.auraType=="Buff" then CancelUnitBuff(PlayerFrame.unit,self.buttonInfo.index,self:GetFilter()) end
    end
end
bind("AuraButtonMixin",button)

local buff,debuff={},{}
local function aura(data,kind,index)
    local row={auraType=kind,index=index,debuffType=data.dispelName,texture=data.icon,count=data.applications,
        duration=data.duration,expirationTime=data.expirationTime,timeMod=data.timeMod}
    if not era or kind=="DeadlyDebuff" then row.auraInstanceID=data.auraInstanceID end
    return row
end
local function add(self,row,hidden)
    if hidden then self.numHideableBuffs=self.numHideableBuffs+1 end
    row.hideUnlessExpanded=hidden
    table.insert(self.auraInfo,row)
end
function buff:UpdatePlayerBuffs()
    local index=0
    AuraUtil.ForEachAura(PlayerFrame.unit,"HELPFUL",self.maxAuras,function(data)
        index=index+1
        local row=aura(data,"Buff",index)
        if data.spellId==440393 then
            row.helpTipInfo={text=TIMERUNNING_TIMERUNNERS_ADVANTAGE_TUTORIAL,buttonStyle=HelpTip.ButtonStyle.Close,
                cvarBitfield="closedInfoFramesAccountWide",bitfieldFlag=Enum.FrameTutorialAccount.TimerunnersAdvantage,
                targetPoint=HelpTip.Point.BottomEdge,alignment=HelpTip.Alignment.Center}
        end
        add(self,row,data.duration==0 or data.expirationTime==0 or data.expirationTime-GetTime()>BUFF_DURATION_WARNING_TIME)
        return #self.auraInfo>self.maxAuras
    end,true)
end
local function enchant(self,slot,ms,count,data)
    local id=slot+16
    local texture=GetInventoryItemTexture("player",id)
    local row={auraType="TempEnchant",ID=id,count=count,texture=texture,expirationTime=GetTime()+ms/1000}
    if data then
        row.OnCancel=GenerateClosure(C_Spell.CancelItemTempEnchantment,slot,data.enchantType or 0)
        if GetCVarBool("displayTemporaryEnchantIcon") then row.texture=data.enchantIconID end
    end
    add(self,row,ms/1000>BUFF_DURATION_WARNING_TIME)
end
function buff:UpdateTemporaryEnchantmentBuffs(...)
    if era then
        for i=select("#",...)/4,1,-1 do
            if #self.auraInfo>self.maxAuras then break end
            local active,ms,count=select(4*(i-1)+1,...)
            if active and ms then enchant(self,i-1,ms,count) end
        end
    else
        for _,slot in pairs(Enum.WeaponSlot) do
            for _,data in pairs(C_Item.GetWeaponEnchantInfo(slot)) do
                if #self.auraInfo>self.maxAuras then break end
                if data.hasEnchant then enchant(self,slot,data.timeLeft,data.charges,data) end
            end
        end
    end
end
function buff:IsExpanded()
    if self.CollapseAndExpandButton:IsEnabled() then return self.isExpanded end
    return not self.ConsolidatedBuffs:IsEnabled()
end
function buff:HasHiddenBuffs() return not self:IsExpanded() and self.numHideableBuffs>0 end
function buff:ResetHiddenBuffUpdateTimer() self.hiddenBuffUpdateTimer=self.hiddenBuffUpdatePeriod end
function buff:SyncToConsolidatedBuffs()
    local group=self.ConsolidatedBuffs
    if group:IsEnabled() then
        if group:UpdateConsolidatedAuraCount(self.numHideableBuffs) then self:UpdateGridLayout() end
        group:UpdateConsolidatedAuras(self.auraInfo)
    end
end
function buff:UpdateAuras()
    AuraFrameEditModeMixin.UpdateAuras(self)
    self.numHideableBuffs=0
    if era then self:UpdateTemporaryEnchantmentBuffs(GetWeaponEnchantInfo()) else self:UpdateTemporaryEnchantmentBuffs() end
    self:UpdatePlayerBuffs()
    self:SyncToConsolidatedBuffs()
    self:SetScript("OnUpdate",self:HasHiddenBuffs() and self.OnUpdate or nil)
    self:ResetHiddenBuffUpdateTimer()
    if not era and self.footer then self.footer:Refresh() end
end
function buff:OnUpdate(elapsed)
    self.hiddenBuffUpdateTimer=self.hiddenBuffUpdateTimer-elapsed
    if self.hiddenBuffUpdateTimer>0 then return end
    local changed=false
    for _,row in ipairs(self.auraInfo) do
        if row.hideUnlessExpanded and row.expirationTime and row.expirationTime>0 and row.expirationTime-GetTime()<=BUFF_DURATION_WARNING_TIME then
            row.hideUnlessExpanded=false
            self.numHideableBuffs=self.numHideableBuffs-1
            changed=true
        end
    end
    if changed then self:SyncToConsolidatedBuffs(); self:UpdateAuraButtons() end
    if not self:HasHiddenBuffs() then self:SetScript("OnUpdate",nil) end
    self:ResetHiddenBuffUpdateTimer()
    if not era and self.footer then self.footer:Refresh() end
end
function debuff:UpdateAuras()
    AuraFrameEditModeMixin.UpdateAuras(self)
    self.deadlyDebuffInfo={}
    AuraUtil.ForEachAura(PlayerFrame.unit,"HARMFUL",self.maxAuras,function(data)
        table.insert(self.auraInfo,aura(data,"Debuff",#self.auraInfo+1))
        local details=C_Spell.GetDeadlyDebuffInfo and C_Spell.GetDeadlyDebuffInfo(data.spellId)
        if details then
            local row=aura(data,"DeadlyDebuff")
            row.spellID=data.spellId
            for _,k in ipairs({"soundKitID","warningText","priority","criticalTimeRemainingMs","criticalStacks"}) do row[k]=details[k] end
            table.insert(self.deadlyDebuffInfo,row)
        end
    end,true)
    self:UpdateDeadlyDebuffs()
    self:SetScript("OnUpdate",#self.deadlyDebuffInfo>0 and self.UpdateDeadlyDebuffs or nil)
end
function debuff:UpdateDeadlyDebuffs()
    local best
    for _,row in ipairs(self.deadlyDebuffInfo) do
        local ms,stacks=row.criticalTimeRemainingMs,row.criticalStacks
        if (not ms and not stacks) or (stacks and stacks<=row.count)
            or (ms and row.duration>0 and row.expirationTime>0 and row.expirationTime-GetTime()<=ms/1000) then
            if not best or row.priority<best.priority or row.expirationTime<best.expirationTime then best=row end
        end
    end
    if not best then DeadlyDebuffFrame:Hide(); return end
    DeadlyDebuffFrame:Setup(best)
    if era then
        local anchor=RaidBossEmoteFrame and RaidBossEmoteFrame:IsShown() and RaidBossEmoteFrame or RaidWarningFrame or UIErrorsFrame
        DeadlyDebuffFrame:SetPoint("TOP",anchor,"BOTTOM")
    else RaidWarningUtil.UpdateCenterScreenAnchors() end
end
function buff:OnLoad()
    self:RegisterEvent("WEAPON_ENCHANT_CHANGED")
    self:RegisterEvent("WEAPON_SLOT_CHANGED")
    for _,key in ipairs({"consolidateBuffs","collapseExpandBuffs"}) do
        CVarCallbackRegistry:RegisterCallback(key,self.OnConsolidationSettingsChanged,self)
    end
    self.isExpanded,self.numHideableBuffs=true,0
    self.hiddenBuffUpdateTimer,self.hiddenBuffUpdatePeriod=0,.2
    if not era then
        if InputUtil.IsGamepadUIEnabled() then self.auraTooltipQueue={} end
        self:RegisterForTransitions()
    end
end
function buff:OnEvent(event)
    if event=="WEAPON_ENCHANT_CHANGED" or event=="WEAPON_SLOT_CHANGED" then self:Update() end
end
function buff:OnConsolidationSettingsChanged()
    self:UpdateGridLayout()
    self:Update()
end
function buff:SetBuffsExpandedState(value)
    self.isExpanded=value
    self:Update()
end
function buff:UpdateGridLayout()
    local rows=self.auraFrames
    if self.ConsolidatedBuffs:ShouldShow() then rows={self.ConsolidatedBuffs,unpack(rows)} end
    BaseAuraFrameMixin.UpdateGridLayout(self,rows)
end
function buff:UpdateAuraContainerAnchor()
    local c,toggle=self.AuraContainer,self.CollapseAndExpandButton
    AuraFrameMixin.UpdateAuraContainerAnchor(self)
    toggle:ClearAllPoints()
    local point=corner(c)
    local relative
    if c.isHorizontal then
        toggle.orientation,toggle.expandDirection=0,c.addIconsToRight and 1 or 0
        relative=(c.addIconsToTop and "BOTTOM" or "TOP")..(c.addIconsToRight and "RIGHT" or "LEFT")
    else
        toggle.orientation,toggle.expandDirection=1,c.addIconsToTop and 1 or 0
        relative=(c.addIconsToTop and "TOP" or "BOTTOM")..(c.addIconsToRight and "LEFT" or "RIGHT")
    end
    c:SetPoint(point,toggle,relative)
    toggle:SetPoint(point,self,point)
    toggle:SetScale(c.iconScale or 1)
    toggle:UpdateOrientation()
end
function buff:RefreshConsolidationFrameVisibility()
    local toggle=self.CollapseAndExpandButton
    self.ConsolidatedBuffs:SetShown(self.ConsolidatedBuffs:ShouldShow())
    toggle:SetShown(self.numHideableBuffs>0 and toggle:IsEnabled() and (era or not InputUtil.IsGamepadUIEnabled()))
    if toggle:IsEnabled() then
        toggle:SetChecked(self.isExpanded)
        toggle:UpdateOrientation()
    end
end
function buff:UpdateAuraButtons()
    AuraFrameEditModeMixin.UpdateAuraButtons(self)
    if self:IsEditing() then
        local toggle=self.CollapseAndExpandButton
        toggle:SetShown(toggle:IsEnabled())
        toggle:SetChecked(true)
        toggle:UpdateOrientation()
    else self:RefreshConsolidationFrameVisibility() end
end
function buff:Update(delta)
    if not era and self.auraTooltipQueue and delta and not delta.isFullUpdate and GetCVarBool("GamepadShowAutoAuraTooltip") then
        for _,a in ipairs(delta.addedAuras or {}) do self:AddAuraForTooltip(a.auraInstanceID,a.isHarmful) end
        for _,id in ipairs(delta.updatedAuraInstanceIDs or {}) do self:AddAuraForTooltip(id) end
        for _,id in ipairs(delta.removedAuraInstanceIDs or {}) do self:RemoveAuraForTooltip(id) end
        self:ShowNextAuraForTooltip()
    end
    AuraFrameEditModeMixin.Update(self)
    self:RefreshConsolidationFrameVisibility()
    if not era and self.footer then self.footer:Refresh() end
end
function debuff:OnLoad()
    self.maxAuras=DEBUFF_MAX_DISPLAY
    if not era then self:RegisterForTransitions() end
end
function debuff:UpdatePrivateAuraAnchors(unit)
    for _,anchor in ipairs(self.PrivateAuraAnchors) do anchor:SetUnit(unit or PlayerFrame.unit,self.AuraContainer.showDispelType) end
end
function debuff:Update()
    AuraFrameEditModeMixin.Update(self)
    local unit=PlayerFrame.unit
    if unit~=self.unit then
        if era then
            for _,anchor in ipairs(self.PrivateAuraAnchors) do anchor:SetUnit(unit) end
        else self:UpdatePrivateAuraAnchors(unit) end
        self.unit=unit
    end
end
function debuff:UpdateAuraButtons()
    AuraFrameEditModeMixin.UpdateAuraButtons(self)
    self:UpdateGridLayout()
end
function debuff:GetIconLimitSettingEnum() return Enum.EditModeAuraFrameSetting.IconLimitDebuffFrame end

local group,toggle={},{}
function group:IsEnabled() return GetCVarBool("consolidateBuffs") end
function group:ShouldShow() return self:IsEnabled() and self.consolidatedAuraCount>0 end
function group:OnLoad()
    self:UpdateAuraType("Buff")
    self.Icon:SetTexture("Interface\\Buttons\\BuffConsolidation")
    self.Icon:SetTexCoord(.109375,.390625,.21875,.78125)
    self.consolidatedAuraCount=0
end
function group:OnEnter()
    self.Tooltip.Auras:UpdateAuraButtons()
    self.Tooltip.Auras:UpdateGridLayout()
    self.Tooltip:Show()
end
function group:OnHide() self.Tooltip:Hide() end
function group:UpdateConsolidatedAuras(rows)
    self.Tooltip.Auras.auraInfo=rows
    self.Tooltip:UpdateAurasAndLayout()
end
function group:UpdateConsolidatedAuraCount(count)
    self.consolidatedAuraCount=count
    self.Count:SetText(count)
    local visible=self:ShouldShow()
    self:SetShown(visible)
    -- Both trees reference the global here, not the local in UpdateConsolidatedAuras.
    return rawget(_G,"prevShownStatus")~=visible
end
function toggle:IsEnabled() return GetCVarBool("collapseExpandBuffs") and not GetCVarBool("consolidateBuffs") end
function toggle:OnLoad()
    self.orientation,self.expandDirection=0,0
    self:SetChecked(true)
    self:UpdateOrientation()
end
function toggle:OnClick()
    self:GetParent():SetBuffsExpandedState(self:GetChecked())
    self:UpdateOrientation()
end
function toggle:UpdateOrientation()
    local reverse=(not not self:GetChecked())==(self.expandDirection==0)
    local rotation=reverse and math.pi or 0
    if self.orientation==0 then self:SetSize(15,30)
    else rotation=rotation+math.pi/2; self:SetSize(30,15) end
    self:GetNormalTexture():SetRotation(rotation)
    self:GetHighlightTexture():SetRotation(rotation)
    self:GetPushedTexture():SetRotation(rotation)
end
bind("CollapseAndExpandButtonMixin",toggle)
bind("ConsolidatedBuffsMixin",group)
bind("BuffFrameMixin",buff)
bind("BuffFrameMixin",base)
bind("DebuffFrameMixin",debuff)
