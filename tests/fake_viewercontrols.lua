-- Forever Blizzard_CooldownViewer/CooldownViewerItemData.lua and CooldownViewer.lua.
local st,installed,era=...
if era then return end
local function hook() end
local function bind(name,methods)
    local owner=rawget(_G,name)
    if not owner then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and owner[key]==st.generated[path] then
            owner[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_viewercontrols.lua"
            installed[#installed+1]=path
            if fn==hook then
                st.clientHooks=st.clientHooks or {}
                st.clientHooks[path]=true
            end
        end
    end
end
local data={ClearEditModeData=hook,OnAuraInstanceInfoCleared=hook,OnAuraInstanceInfoSet=hook,UpdateShownState=hook}
function data:GetFallbackSpellTexture() return nil end
function data:RefreshData() assertsafe(false,"RefreshData must be overridden by a derived mixin.") end
function data:SetTooltipAnchor(t) GameTooltip_SetDefaultAnchor(t,self) end
function data:OnEnter() self:SetTooltipAnchor(GetAppropriateTooltip()) self:RefreshTooltip() end
function data:OnLeave() self:CancelSpellDataLoad() GetAppropriateTooltip():Hide() end
function data:CancelSpellDataLoad()
    if self.continuableSpellContainer then
        self.continuableSpellContainer:Cancel()
        self.continuableSpellContainer=nil
    end
end
function data:RequestSpellDataLoad(spells)
    self:CancelSpellDataLoad()
    if #spells==0 then return end
    local container=ContinuableContainer:Create()
    self.continuableSpellContainer=container
    for _,spell in ipairs(spells) do container:AddContinuable(spell) end
    container:ContinueOnLoad(function()
        self.continuableSpellContainer=nil
        self:RefreshTooltip()
    end)
end
function data:BuildEquipSlotSpellContainer()
    local info,spells,loaded=self:GetCooldownInfo(),{},true
    for i,id in ipairs(info and info.linkedSpellIDs or {}) do
        spells[i]=Spell:CreateFromSpellID(id)
        if not spells[i]:IsSpellDataCached() then loaded=false end
    end
    return spells,loaded
end
function data:DisplayEquipSlotEssentialTooltip(t,slot)
    ItemUtil.DisplayEquipSlotTooltip(self,t,slot,true)
    return true
end
function data:DisplayEquipSlotTrackedTooltip(t,slot)
    local loc=ItemUtil.GetValidatedItemLocation(slot)
    if not loc then return data.DisplayEquipSlotEssentialTooltip(self,t,slot) end
    local name=C_Item.GetItemName(loc)
    if not name then return false end
    local quality=C_Item.GetItemQuality(loc) or Enum.ItemQuality.Common
    GameTooltip_SetTitle(t,name,ColorManager.GetColorDataForItemQuality(quality).color)
    local spells,loaded=self:BuildEquipSlotSpellContainer()
    if not loaded then self:RequestSpellDataLoad(spells) return true end
    local index=self:GetEquipSlotTrackedBuffIndex()
    if #spells==0 then GameTooltip_AddErrorLine(t,COOLDOWN_VIEWER_TRINKET_NO_AURA_TOOLTIP_LABEL:format(index)) end
    for i,spell in ipairs(spells) do
        if i>1 then GameTooltip_AddBlankLineToTooltip(t) end
        GameTooltip_AddHighlightLine(t,spell:GetSpellName())
        t:AddTexture(spell:GetSpellTexture(),{width=32,height=32,region=Enum.TooltipTextureRelativeRegion.LeftLine,
            anchor=Enum.TooltipTextureAnchor.LeftTop,margin={left=0,right=8,top=0,bottom=-20}})
        GameTooltip_AddHighlightLine(t,COOLDOWN_VIEWER_TRINKET_AURA_TOOLTIP_LABEL:format(index),false,40)
        GameTooltip_AddBlankLineToTooltip(t)
        GameTooltip_AddInstructionLine(t,spell:GetSpellDescriptionForItemLocation(loc))
    end
    return true
end
function data:CheckDisplayEquipSlotTooltip(t)
    local show,slot,cat=self:GetEquipSlotTooltipTypes()
    if show and cat==Enum.CooldownViewerCategory.EquipSlotEssential then return self:DisplayEquipSlotEssentialTooltip(t,slot) end
    if show and cat==Enum.CooldownViewerCategory.EquipSlotTracked then return self:DisplayEquipSlotTrackedTooltip(t,slot) end
    return false
end
function data:CheckDisplaySpellCategoryTooltip(t)
    local loc=self:GetSpellCategoryTooltipItemLocation()
    local guid=loc and Item:CreateFromItemLocation(loc):GetItemGUID()
    if guid then t:SetItemByGUID(guid) return true end
    local id=self:GetSpellCategoryTooltipItemID()
    if id then t:SetItemByID(id) return t end
    local title,desc=self:GetSpellCategoryTooltipTitle(),self:GetSpellCategoryTooltipDescription()
    if not title or not desc then return false end
    GameTooltip_SetTitle(t,title)
    GameTooltip_AddNormalLine(t,desc)
    return true
end
function data:RefreshTooltipInternal()
    local t=GetAppropriateTooltip()
    if self:GetCooldownDataSource(3)==2 and self:CheckDisplaySpellCategoryTooltip(t) then return t end
    if self:UsesDynamicAppearance() then
        local id,unit=self:GetAuraSpellInstanceID(),self:GetAuraDataUnit()
        if id and unit then t:SetUnitAuraByAuraInstanceID(unit,id,"INCLUDE_NAME_PLATE_ONLY") return t end
    end
    if self:CheckDisplayEquipSlotTooltip(t) then return t end
    local id=self:GetSpellID()
    if id then t:SetSpellByID(id,false) return t end
end
function data:RefreshTooltip()
    local t=self:RefreshTooltipInternal()
    if t then t:Show() end
end
bind("CooldownViewerItemDataMixin",data)
local provider
local item={}
function item:GetFallbackSpellTexture()
    if self:HasEditModeData() then
        provider=provider or CreateAndInitFromMixin(IconDataProviderMixin,IconDataProviderExtraType.Spellbook,true)
        return provider:GetIconByWrappedIndex(self.editModeIndex)
    end
    return nil
end
bind("CooldownViewerItemMixin",item)
bind("CooldownViewerItemDebuffBorderMixin",{UpdateFromAuraData=function(self,aura)
    if aura then self:Show() AuraUtil.SetAuraBorderAtlasFromAura(self.Texture,aura) else self:Hide() end
end})

local colors=rawget(_G,"CooldownViewerConstants") or {}
local normal=colors.ITEM_COOLDOWN_COLOR or CreateColor(0,0,0,.7)
local auraColor=colors.ITEM_AURA_COLOR or CreateColor(1,.95,.57,.7)
local function preview(index) return GetTime()-index*(index%2==1 and 4 or 2),index*5 end
local function pause(frame,paused) if paused then frame:Pause() else frame:Resume() end end
local cast={}
function cast:OnLoad()
    CooldownViewerItemMixin.OnLoad(self)
    self:GetCooldownFrame():SetScript("OnCooldownDone",GenerateClosure(self.OnCooldownDone,self))
end
function cast:OnEvent(event)
    if event=="ITEM_LOCK_CHANGED" or event=="ITEM_PUSH" then self:ClearCachedItemLocation() end
end
function cast:OnCooldownIDSet()
    CooldownViewerItemMixin.OnCooldownIDSet(self)
    self:RefreshOverlayGlow()
    local id=self:GetBaseSpellID()
    self.needsRangeCheck=id and C_Spell.SpellHasRange(id)
    if self.needsRangeCheck then
        self.rangeCheckSpellID=id
        C_Spell.EnableSpellRangeCheck(id,true)
        self.spellOutOfRange=C_Spell.IsSpellInRange(id)==false
        self:RefreshIconColor()
    end
    if self:IsBagItem() then self:RegisterEvent("ITEM_LOCK_CHANGED") self:RegisterEvent("ITEM_PUSH") end
    self:RefreshTargetUpdateRegistration()
end
function cast:ResetCooldownData()
    CooldownViewerItemMixin.ResetCooldownData(self)
    self.previousCooldownChargesCount,self.cooldownChargesCount,self.cooldownChargesShown=nil,nil,nil
    self.preferredTotemUpdateSlot,self.cachedSpellChargeInfo=nil,nil
    if self.needsRangeCheck then
        C_Spell.EnableSpellRangeCheck(self.rangeCheckSpellID,false)
        self.rangeCheckSpellID,self.spellOutOfRange,self.needsRangeCheck=nil,nil,nil
    end
    if self:IsBagItem() then self:UnregisterEvent("ITEM_LOCK_CHANGED") self:UnregisterEvent("ITEM_PUSH") end
    self:RefreshTargetUpdateRegistration()
end
function cast:OnCooldownDone()
    local t=self:GetTotemData()
    if t and t.expirationTime<GetTime() then self:ClearTotemData() self:RefreshData()
    else self:RefreshIconDesaturation() end
end
function cast:NeedSpellActivationUpdate(id) return id==self:GetSpellID() end
function cast:NeedSpellUseUpdate(id,base) return id==self:GetSpellID() or base and base==self:GetBaseSpellID() or false end
function cast:NeedsSpellRangeUpdate(id) return id==self.rangeCheckSpellID end
function cast:OnSpellActivationOverlayGlowShowEvent(id)
    if self:NeedSpellActivationUpdate(id) then self:RefreshOverlayGlow(true) end
end
function cast:OnSpellActivationOverlayGlowHideEvent(id)
    if self:NeedSpellActivationUpdate(id) then self:RefreshOverlayGlow(false) end
end
function cast:OnSpellUpdateUsesEvent(id,base)
    if self:NeedSpellUseUpdate(id,base) then self:RefreshSpellChargeInfo() end
end
function cast:OnSpellUpdateUsableEvent() self:RefreshIconColor() end
function cast:OnSpellRangeCheckUpdateEvent(id,inRange,checks)
    if self:NeedsSpellRangeUpdate(id) then
        self.spellOutOfRange=checks==true and inRange==false
        self:RefreshIconColor()
    end
end
local function timer(self,start,duration,rate,enabled,edge,swipe,aura,flash,paused)
    self.cooldownStartTime,self.cooldownDuration,self.cooldownModRate=start,duration,rate
    self.cooldownEnabled,self.cooldownShowDrawEdge,self.cooldownShowSwipe=enabled,edge,swipe
    self.cooldownUseAuraDisplayTime,self.cooldownPlayFlash,self.cooldownPaused=aura,flash,paused
    self.cooldownSwipeColor=aura and auraColor or normal
end
function cast:CheckCacheCooldownValuesFromAura(now)
    self:RefreshTotemData()
    if not self:CanUseAuraForDisplay() then return end
    local totem=self:GetTotemData()
    local a=totem or self:GetAuraDataCached()
    if not a then return end
    self:AddVisualDataSource_Aura()
    timer(self,a.expirationTime-a.duration,a.duration,totem and a.modRate or a.timeMod,true,false,true,true,false,false)
    if totem or not self:IsActivelyCast() or self:GetAuraDataUnit()=="player" then self.cooldownDesaturated=false end
    if not totem then self:CheckSetPandemicAlertTriggerTime(a,now) end
end
function cast:CheckCacheCooldownValuesFromCharges(now)
    local c=self.cachedSpellChargeInfo
    if not c or (c.cooldownStartTime or 0)<=0 or (c.currentCharges or 0)<=0 then return end
    self:AddVisualDataSource_Charges()
    timer(self,c.cooldownStartTime,c.cooldownDuration,c.chargeModRate,true,true,false,false,true,false)
    self.cooldownDesaturated=false
    if c.cooldownDuration>0 and c.currentCharges<c.maxCharges and c.cooldownStartTime+c.cooldownDuration>now then
        self:AddChargeGainedAlertTime(c.currentCharges+1,c.cooldownStartTime+c.cooldownDuration)
    end
end
local spells,slots={},{}
local function recovery(self,now,cache,id,start,duration,enabled,gcd,rate)
    local active=start+duration>now
    self.cooldownIsActive,self.isOnGCD,self.isOnActualCooldown=active,gcd,not gcd and active
    if active and enabled then
        if cache==slots then self:AddVisualDataSource_Item() else self:AddVisualDataSource_Cooldown() end
    end
    self.allowOnCooldownAlert=cache[id] and not gcd and duration>(self.cooldownDuration or 0) and duration>0
    cache[id]=gcd or duration<.75
    self.allowAvailableAlert=self.allowAvailableAlert or (not gcd and duration>.75 and enabled)
    self.availableAlertTriggerTime=self.allowAvailableAlert and start+duration or nil
    self.cooldownDesaturated=self.isOnActualCooldown
    timer(self,start,duration,rate,enabled,false,true,false,self.isOnActualCooldown,false)
end
function cast:ShouldDisplaySpellCooldown(c)
    return c~=nil and c.activeCategory~=1141 and not (c.isOnGCD and self:GetEquipSlot())
end
function cast:CheckCacheCooldownValuesFromSpellCooldown(now)
    if self:HasVisualDataSource_Charges() then return end
    local c,id=self:GetSpellCooldownInfo()
    if self:ShouldDisplaySpellCooldown(c) then recovery(self,now,spells,id,c.startTime,c.duration,c.isEnabled,c.isOnGCD,c.modRate) end
end
function cast:CheckCacheCooldownValuesFromEquippedItem(now)
    if self:IsUsingVisualDataSource_Any() then return end
    local slot=self:GetEquipSlot()
    if slot then
        local start,duration,enabled,gcd=GetInventoryItemCooldown("player",slot)
        recovery(self,now,slots,slot,start,duration,enabled==1,gcd,1)
    end
end
function cast:CheckCacheCooldownValuesFromEditMode()
    if self:HasEditModeData() and not self:IsUsingVisualDataSource_Spell() then
        self:AddVisualDataSource_EditMode()
        local start,duration=preview(self.editModeIndex)
        timer(self,start,duration,1,true,false,true,false,false,true)
        self.cooldownDesaturated=false
    end
end
function cast:CacheCooldownValues()
    local now=GetTime()
    self:CheckCacheCooldownValuesFromCharges(now)
    self:CheckCacheCooldownValuesFromSpellCooldown(now)
    self:CheckCacheCooldownValuesFromAura(now)
    self:CheckCacheCooldownValuesFromEquippedItem(now)
    self:CheckCacheCooldownValuesFromEditMode()
    if not self:IsUsingVisualDataSource_Any() then
        timer(self,0,0,1,false,false,false,false,false,false)
        self.cooldownDesaturated,self.isOnGCD,self.cooldownIsActive=false,false,false
        self.allowOnCooldownAlert,self.isOnActualCooldown=false,false
    end
end
function cast:SetCachedChargeValues(count,shown)
    local compare=self.previousCooldownChargesCount~=nil and count~=nil
    self.previousCooldownChargesCount=self.cooldownChargesCount or count
    self.cooldownChargesCount,self.cooldownChargesShown=count,shown
    if compare and count>self.previousCooldownChargesCount then self:AddChargeGainedAlertTime(count,GetTime()) end
end
function cast:CacheChargeValues()
    local c=self:GetSpellChargeInfo()
    self.cachedSpellChargeInfo=c
    if c and c.maxCharges>1 then self:SetCachedChargeValues(c.currentCharges,true) return end
    local id=self:GetSpellID()
    if id then
        local count=C_Spell.GetSpellCastCount(id)
        self:SetCachedChargeValues(count,count>0)
    else self:SetCachedChargeValues(self.cooldownChargesCount,false) end
end
function cast:RefreshSpellCooldownInfo()
    self:CacheCooldownValues()
    local f,expired=self:GetCooldownFrame(),self:IsExpired()
    if expired then CooldownFrame_Clear(f) f:SetDrawEdge(false)
    else
        local c=self.cooldownSwipeColor
        f:SetSwipeColor(c.r,c.g,c.b,c.a)
        f:SetDrawSwipe(self.cooldownShowSwipe)
        f:SetUseAuraDisplayTime(self.cooldownUseAuraDisplayTime)
        CooldownFrame_Set(f,self.cooldownStartTime,self.cooldownDuration,self.cooldownEnabled,self.cooldownShowDrawEdge,self.cooldownModRate)
    end
    pause(f,self.cooldownPaused)
    local flash=self:GetCooldownFlashFrame()
    local anim=flash.FlashAnim
    if self.cooldownPlayFlash and not expired then
        local delay=self.cooldownStartTime+self.cooldownDuration-GetTime()-.75
        flash:Show()
        anim:Stop()
        anim.ShowAnim:SetStartDelay(delay)
        anim.PlayAnim:SetStartDelay(delay)
        anim:Play()
    else flash:Hide() anim:Stop() end
    if self.allowOnCooldownAlert then
        self:TriggerAlertEvent(Enum.CooldownViewerAlertEventType.OnCooldown)
        self.allowOnCooldownAlert=false
    end
end
function cast:RefreshSpellChargeInfo()
    self:CacheChargeValues()
    local f=self:GetChargeCountFrame()
    f:SetShown(self.cooldownChargesShown)
    if self.cooldownChargesShown then f.Current:SetText(self.cooldownChargesCount) end
end
function cast:RefreshIconDesaturation()
    self:GetIconTexture():SetDesaturated(self.cooldownDesaturated and not self:IsExpired())
end
function cast:RefreshIconColor()
    local icon,id=self:GetIconTexture(),self:GetSpellID()
    if not id then
        if self:GetSpellCategory() then icon:SetVertexColor(1,1,1,1) end
        return
    end
    local usable,mana=C_Spell.IsSpellUsable(id)
    if self.spellOutOfRange then icon:SetVertexColor(.64,.15,.15,1)
    elseif usable then icon:SetVertexColor(1,1,1,1)
    elseif mana then icon:SetVertexColor(.5,.5,1,1)
    else icon:SetVertexColor(.4,.4,.4,1) end
    self:GetOutOfRangeTexture():SetShown(not not self.spellOutOfRange)
end
function cast:RefreshOverlayGlow(show)
    local skip=show==nil
    if skip then
        local id=self:GetSpellID()
        show=id and C_SpellActivationOverlay.IsSpellOverlayed(id)
    end
    if show then ActionButtonSpellAlertManager:ShowAlert(self,skip)
    else ActionButtonSpellAlertManager:HideAlert(self) end
end
function cast:RefreshData()
    self:ClearVisualDataSource()
    self:RefreshAuraInstance()
    self:RefreshSpellChargeInfo()
    self:RefreshSpellCooldownInfo()
    self:RefreshSpellTexture()
    self:RefreshIconDesaturation()
    self:RefreshIconColor()
    self:RefreshIconBorder()
    self:RefreshOverlayGlow()
    self:RefreshActive()
end
function cast:RefreshCooldownOnly()
    self:ClearVisualDataSource()
    self:RefreshSpellCooldownInfo()
    self:RefreshIconDesaturation()
    self:RefreshActive()
end
bind("CooldownViewerCooldownItemMixin",cast)
local buff={}
function buff:NeedsTargetUpdateRegistration() return self:GetCooldownID()~=nil and self:GetAuraDataUnit()~="player" end
function buff:OnCooldownIDSet()
    CooldownViewerItemMixin.OnCooldownIDSet(self)
    self:RefreshTargetUpdateRegistration()
end
function buff:ResetCooldownData()
    CooldownViewerItemMixin.ResetCooldownData(self)
    self:RefreshTargetUpdateRegistration()
end
function buff:IsExpired()
    local t=self:GetTotemData()
    if t then return t.expirationTime<=GetTime() end
    local a=self:GetAuraDataCached()
    return not a or a.expirationTime~=0 and a.expirationTime<=GetTime()
end
function buff:ShouldBeActive()
    if not CooldownViewerItemMixin.ShouldBeActive(self) then return false end
    if not self:IsExpired() then return true end
    if self:RefreshLinkedSpell() then self:MarkDirty() end
    return self:GetLinkedSpell()~=nil
end
function buff:OnActiveStateChanged()
    CooldownViewerItemMixin.OnActiveStateChanged(self)
    self:CheckSetPandemicAlertTriggerTime()
end
function buff:GetCooldownValues()
    local t=self:GetTotemData()
    if t then return t.expirationTime,t.duration,t.modRate,false end
    local a=self:GetAuraDataCached()
    if a then return a.expirationTime,a.duration,a.timeMod,false end
    if self:HasEditModeData() then
        local start,duration=preview(self.editModeIndex)
        return start+duration,duration,1,true
    end
    return 0,0,1,false
end
function buff:GetApplicationsText()
    local a=self:GetAuraDataCached()
    return a and a.applications and a.applications>1 and a.applications or ""
end
bind("CooldownViewerBuffItemMixin",buff)
local icon={}
function icon:GetApplicationsFrame() return self.Applications end
function icon:GetApplicationsFontString() return self:GetApplicationsFrame().Applications end
function icon:OnLoad()
    CooldownViewerBuffItemMixin.OnLoad(self)
    self:GetCooldownFrame():SetUseAuraDisplayTime(true)
    self:GetCooldownFrame():SetScript("OnCooldownDone",GenerateClosure(self.OnCooldownDone,self))
end
function icon:OnCooldownDone() self:RefreshActive() end
function icon:GetCooldownSwipeColor() return normal end
function icon:RefreshCooldownInfo()
    local f=self:GetCooldownFrame()
    local expires,duration,rate,paused=self:GetCooldownValues()
    if expires>GetTime() then
        local c=self:GetCooldownSwipeColor()
        f:SetSwipeColor(c.r,c.g,c.b,c.a)
        CooldownFrame_Set(f,expires-duration,duration,1,false,rate)
    else CooldownFrame_Clear(f) end
    pause(f,paused)
end
function icon:RefreshApplications() self:GetApplicationsFontString():SetText(self:GetApplicationsText()) end
function icon:RefreshData()
    self:ClearVisualDataSource()
    self:RefreshTotemData()
    self:RefreshAuraInstance()
    self:RefreshCooldownInfo()
    self:RefreshSpellTexture()
    self:RefreshApplications()
    self:RefreshIconBorder()
    self:RefreshActive()
end
bind("CooldownViewerBuffIconItemMixin",icon)
local bar={RefreshApplications=icon.RefreshApplications}
function bar:GetIconFrame() return self.Icon end
function bar:GetIconTexture() return self:GetIconFrame().Icon end
function bar:GetBarFrame() return self.Bar end
function bar:GetPipTexture() return self:GetBarFrame().Pip end
function bar:GetNameFontString() return self.Bar.Name end
function bar:GetDurationFontString() return self.Bar.Duration end
function bar:GetApplicationsFontString() return self:GetIconFrame().Applications end
function bar:OnLoad()
    CooldownViewerBuffItemMixin.OnLoad(self)
    local pip=self:GetPipTexture()
    pip:ClearAllPoints()
    pip:SetPoint("CENTER",self:GetBarFrame():GetStatusBarTexture(),"RIGHT",0,-1)
end
function bar:NeedsOnUpdateRegistration() return self:IsActive() end
function bar:OnUpdate(elapsed,now)
    CooldownViewerItemMixin.OnUpdate(self,elapsed,now)
    self:RefreshActive()
    if self:IsDirty() then self:Clean() else self:RefreshCooldownInfo() end
end
function bar:SetBarContent(mode)
    local kinds=Enum.CooldownViewerBarContent
    local show=mode==kinds.IconOnly or mode==kinds.IconAndName
    if not show and mode~=kinds.NameOnly then assertsafe(false,"Unknown value for bar content: %d",mode) return end
    local image=self:GetIconFrame()
    image:SetShown(show)
    self:GetNameFontString():SetShown(mode~=kinds.IconOnly)
    self:GetBarFrame():SetPoint("LEFT",image,show and "RIGHT" or "LEFT",show and 2 or 0,0)
end
function bar:SetBarWidth(width) self:SetWidth(width) end
function bar:SetTimerShown(shown)
    local text=self:GetDurationFontString()
    if text then text:SetShown(shown) end
end
function bar:IsTimerShown()
    local text=self:GetDurationFontString()
    return text and text:IsShown() or false
end
function bar:RefreshCooldownInfo()
    local f,text=self:GetBarFrame(),self:GetDurationFontString()
    local expires,duration=self:GetCooldownValues()
    local left=expires-GetTime()
    f:SetMinMaxValues(0,left>0 and duration or 0)
    f:SetValue(math.max(0,left))
    if text:IsShown() then text:SetText(left>0 and string.format(COOLDOWN_DURATION_SEC,left) or "") end
    self:GetPipTexture():SetShown(left>0)
end
function bar:RefreshName()
    local text=self:GetNameFontString()
    if text:IsShown() then text:SetText(self:GetNameText()) end
end
function bar:OnActiveStateChanged()
    CooldownViewerBuffItemMixin.OnActiveStateChanged(self)
    self:RefreshOnUpdateRegistration()
    if self:IsActive() then self:RefreshName() end
end
function bar:RefreshData()
    self:RefreshAuraInstance()
    self:RefreshTotemData()
    self:RefreshSpellTexture()
    self:RefreshCooldownInfo()
    self:RefreshName()
    self:RefreshApplications()
    self:RefreshIconBorder()
    self:RefreshActive()
end
function bar:GetAlertTargetFrame() return self.Icon end
bind("CooldownViewerBuffBarItemMixin",bar)
