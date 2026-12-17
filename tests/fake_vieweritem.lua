-- Forever Blizzard_CooldownViewer. Keep configured UI implementations intact.
local st,installed,era=...
if era then return end
local function bind(name,methods)
    local owner=name and _G[name] or _G
    if not owner then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and owner[key]==st.generated[path] then
            owner[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_vieweritem.lua"
            installed[#installed+1]=path
        end
    end
end
local m={}
local function provider()
    return CooldownViewerSettings and CooldownViewerSettings:GetDataProvider()
end
function m:GetCooldownID() return self.cooldownID end
function m:GetCooldownInfo() return self.cooldownInfo end
function m:SetCooldownID(id,force)
    if force or id~=self.cooldownID then
        self.cooldownID=id
        self:OnCooldownIDSet()
    end
end
function m:OnCooldownIDSet()
    local p,id=provider(),self:GetCooldownID()
    if p then self.cooldownInfo=p:GetCooldownInfoForID(id)
    else self.cooldownInfo=C_CooldownViewer.GetCooldownViewerCooldownInfo(id) end
    self.validAlertTypes=nil
    self:ClearEditModeData()
    self:RefreshLinkedSpell()
    self:RefreshSpellCategoryData()
    self:RefreshData()
    self:UpdateShownState()
end
function m:ClearCooldownID()
    if self.cooldownID~=nil then self:OnCooldownIDCleared() end
end
function m:OnCooldownIDCleared()
    self:ResetCooldownData()
    self:RefreshData()
    self:UpdateShownState()
end
function m:ResetCooldownData()
    self.cooldownID,self.cooldownInfo,self.validAlertTypes=nil,nil,nil
    self:ClearAuraInstanceInfo()
    self:ClearTotemData()
end
function m:GetDefaultCooldownCategory()
    local id=self:GetCooldownID()
    if id then
        local p,info=provider()
        if p then info=p:GetCooldownDefaults(id)
        else info=C_CooldownViewer.GetCooldownViewerCooldownInfo(id) end
        return info and info.category
    end
end
for key,field in pairs({GetBaseSpellID="spellID",GetSpellCategory="spellCategoryID",
    GetLinkedSpell="linkedSpellID",IsKnown="isKnown",GetEquipSlot="equipSlot"}) do
    m[key]=function(self)
        local info=self:GetCooldownInfo()
        return info and info[field]
    end
end
function m:IsBagItem() return self:GetSpellCategory()~=nil end
function m:IsEquippedItem() return self:GetEquipSlot()~=nil end
function m:IsItem() return self:IsEquippedItem() or self:IsBagItem() end
function m:GetEquipSlotTrackedBuffIndex()
    local info=self:GetCooldownInfo()
    return info and info.buffSlot or 1
end
function m:GetEquipSlotTooltipTypes()
    local slot,cat=self:GetEquipSlot(),self:GetDefaultCooldownCategory()
    local categories=Enum.CooldownViewerCategory
    return slot and cat and (cat==categories.EquipSlotEssential or cat==categories.EquipSlotTracked or nil),slot,cat
end
function m:ClearCachedItemLocation()
    local info=self:GetCooldownInfo()
    if info then info.lastItemLocationForCategory,info.hasScannedForItemLocation=nil,nil end
end
function m:SetOverrideSpell(id)
    local info=self:GetCooldownInfo()
    if not info or info.overrideSpellID==id then return false end
    if not id then info.previousOverrideSpellID=info.overrideSpellID end
    info.overrideSpellID=id
    return true
end
function m:SetLinkedSpell(id)
    local info=self:GetCooldownInfo()
    if not info or info.linkedSpellID==id then return false end
    info.linkedSpellID=id
    return true
end
local function linked(info,id)
    for _,candidate in ipairs(info.linkedSpellIDs or {}) do
        if candidate==id then return true end
    end
    return false
end
function m:UpdateLinkedSpell(id)
    local info=self:GetCooldownInfo()
    if not info then return false end
    if info.linkedSpellID and id==self:GetBaseSpellID() then return self:SetLinkedSpell(nil) end
    return linked(info,id) and self:SetLinkedSpell(id)
end
function m:GetAssociatedAuraSpellPriority(id)
    local info=self:GetCooldownInfo()
    if not info then return nil end
    if id==info.linkedSpellID or linked(info,id) then return 1 end
    if id==info.overrideTooltipSpellID then return 2 end
    if id==info.overrideSpellID then return 3 end
    if id==info.spellID then return 4 end
    return nil
end
function m:FindLinkedSpellForCurrentAuras(unit)
    local info=self:GetCooldownInfo()
    for _,id in ipairs(info and info.linkedSpellIDs or {}) do
        local aura=C_UnitAuras.GetUnitAuraBySpellID(unit,id)
        if aura and aura.sourceUnit=="player" then return id,aura end
    end
    return nil
end
function m:RefreshLinkedSpell()
    local changed
    for _,unit in ipairs({"player","target"}) do
        local id,aura=self:FindLinkedSpellForCurrentAuras(unit)
        changed=self:SetLinkedSpell(id) or changed
        if aura then self:SetAuraInstanceInfo(aura,unit) break end
    end
    return changed
end
function m:GetAuraSpellID() return self.auraSpellID end
function m:GetAuraSpellInstanceID() return self.auraInstanceID end
function m:GetAuraDataCached() return self.auraDataCached end
function m:GetAuraDataUnit() return self.auraDataUnit end
function m:ClearAuraInstanceInfo()
    local id,instance=self.auraSpellID,self.auraInstanceID
    if id or instance then
        self.auraSpellID,self.auraInstanceID,self.auraDataCached,self.auraDataUnit=nil,nil,nil,nil
        self:OnAuraInstanceInfoCleared(id,instance)
    end
end
function m:SetAuraInstanceInfo(aura,unit)
    local id,instance=aura.spellId,aura.auraInstanceID
    if id==self.auraSpellID and instance==self.auraInstanceID then return end
    self:ClearAuraInstanceInfo()
    self.auraSpellID,self.auraInstanceID,self.auraDataCached,self.auraDataUnit=id,instance,aura,unit
    self:OnAuraInstanceInfoSet(id,instance)
end
function m:CanUseAuraForDisplay()
    local info=self:GetCooldownInfo()
    return not (info and info.flags and bit.band(info.flags,Enum.CooldownSetSpellFlags.HideAura)~=0)
end
function m:PreferAuraDataOverSpellData()
    return self:UsesDynamicAppearance() and self:CanUseAuraForDisplay()
        and (not self:IsActivelyCast() or self:GetAuraDataUnit()=="target")
end
function m:GetSpellID(source)
    local aura=self:PreferAuraDataOverSpellData() and self:GetAuraSpellID()
    if aura then return aura end
    local info=self:GetCooldownInfo()
    if not info then return nil end
    return source==2 and (info.spellIDForCategory or info.overrideSpellIDForCategory)
        or self:UsesDynamicAppearance() and info.linkedSpellID
        or info.overrideTooltipSpellID or info.overrideSpellID or info.spellID
end
function m:RefreshSpellCategoryData()
    local info=self:GetCooldownInfo()
    if info and info.spellCategoryID then
        local id,item=C_Spell.GetLastCategoryCooldownSource(info.spellCategoryID)
        if id and item then self:UpdateFromSpellCategory(id,nil,info.spellCategoryID,item) end
    end
end
function m:UpdateFromSpellCategory(id,base,category,item)
    local info=self:GetCooldownInfo()
    if not item or not category or category==0 or not info or info.spellCategoryID~=category then return false end
    info.spellIDForCategory,info.overrideSpellIDForCategory=base or id,base
    info.lastItemIDForCategory,info.lastItemIDForCategoryIcon=item,C_Item.GetItemIconByID(item)
    return true
end
-- Local enums start at one. Only cooldown timing prefers category over spell.
function m:GetCooldownDataSource(kind)
    local info=self:GetCooldownInfo()
    if not info then return nil end
    if info.spellCategoryID==nil then return 1 end
    if info.spellID==nil or kind==4 then return 2 end
    if kind==1 or kind==2 or kind==3 then return 1 end
end
function m:GetSpellCooldownInfo()
    local source=self:GetCooldownDataSource(4)
    local id=self:GetSpellID(source)
    if source==2 then
        local info=self:GetCooldownInfo()
        local timer=info and info.lastItemIDForCategory and C_Spell.GetItemCooldown(info.lastItemIDForCategory)
        if timer then return timer,id end
    end
    if id then return C_Spell.GetSpellCooldown(id),id end
    return nil
end
function m:GetSpellChargeInfo()
    local info=self:GetCooldownInfo()
    local id=info and (info.overrideSpellID or info.spellID)
    if id then return C_Spell.GetSpellCharges(id) end
    return nil
end
function m:SetTotemData(data) self.totemData=data end
function m:GetTotemData() return self.totemData end
function m:GetTotemSlot() return self.totemData and self.totemData.slot end
function m:ClearTotemData() self.totemData=nil end
function m:CheckCreateValidAlertTypes()
    if self.validAlertTypes then return end
    self.validAlertTypes={}
    for index,id in ipairs(C_CooldownViewer.GetValidAlertTypes(self:GetCooldownID()) or {}) do
        self.validAlertTypes[id]=index
    end
end
function m:GetValidAlertTypes()
    self:CheckCreateValidAlertTypes()
    return self.validAlertTypes
end
function m:CanTriggerAlertType(id) return self:GetValidAlertTypes()[id]~=nil end
function m:GetFirstValidAlertType() return (next(self:GetValidAlertTypes())) end
function m:CanTriggerAnyAlertType() return self:GetFirstValidAlertType()~=nil end
function m:UsesDynamicAppearance() return true end
function m:IsActivelyCast() return false end
function m:HasEditModeData() return false end
function m:IsOnCooldown() return false end
-- CooldownViewerItemData.lua shares one scan per frame across items.
local auras,totems,totemTime={}
bind(nil,{
    CooldownViewer_MarkAuraCacheDirty=function() auras={} end,
    CooldownViewer_MarkTotemCacheDirty=function() totemTime=nil end,
})
function m:GetUnitRelatedAuraInfo(unit,now)
    local cache=auras[unit]
    if not cache or cache.time~=now then
        local helpful=UnitExists(unit) and UnitIsFriend("player",unit)
        local filter=helpful and "HELPFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY" or "HARMFUL|PLAYER"
        cache={time=now,rows=C_UnitAuras.GetUnitAuras(unit,filter) or {}}
        auras[unit]=cache
    end
    local best,rank
    for _,aura in ipairs(cache.rows) do
        local expires=aura.expirationTime
        if not expires or expires==0 or expires>now then
            local priority=self:GetAssociatedAuraSpellPriority(aura.spellId)
            if priority and (not rank or priority<rank) then best,rank=aura,priority end
        end
    end
    return best
end
function m:GetAuraData()
    local now=GetTime()
    for _,unit in ipairs({"player","target"}) do
        local aura=self:GetUnitRelatedAuraInfo(unit,now)
        if aura then
            self.auraDataCached,self.auraDataUnit=aura,unit
            return aura
        end
    end
    self.auraDataCached,self.auraDataUnit=nil,nil
    return nil
end
function m:RefreshAuraInstance()
    local aura=self:GetAuraData()
    if aura then self:SetAuraInstanceInfo(aura,self:GetAuraDataUnit())
    else self:ClearAuraInstanceInfo() end
end
function m:GetCurrentPlayerTotemCache()
    local now=GetTime()
    if totems and totemTime==now then return totems end
    local selected={}
    for slot=1,GetNumTotemSlots() do
        local has,name,start,duration,_,rate,spell=GetTotemInfo(slot)
        if has and spell then
            local expires=(start or 0)+(duration or 0)
            if not selected[spell] or selected[spell].expirationTime<expires then
                selected[spell]={slot=slot,spellID=spell,name=name,modRate=rate,duration=duration,expirationTime=expires}
            end
        end
    end
    totems,totemTime={},now
    for _,row in pairs(selected) do totems[row.slot]=row end
    return totems
end
-- CooldownViewerAlert.lua encodes a type, an event and a payload in order.
local alert={}
function alert.CooldownViewerAlert_Create(kind,event,payload) return {kind,event,payload} end
function alert.CooldownViewerAlert_Assign(dest,source)
    dest[1],dest[2],dest[3]=source[1],source[2],source[3]
    return dest
end
for i,field in ipairs({"Type","Event","Payload"}) do
    alert["CooldownViewerAlert_Set"..field]=function(row,value) row[i]=value end
    alert["CooldownViewerAlert_Get"..field]=function(row) return row[i] end
end
function alert.CooldownViewerAlert_GetValues(row) return unpack(row) end
function alert.CooldownViewerAlert_Matches(a,b) return tCompare(a,b) end
function alert.CooldownViewerAlert_GetAlertStatus(row)
    local types,status=Enum.CooldownViewerAlertType,Enum.CooldownViewerAddAlertStatus
    local limits=Enum.CooldownViewerAlertEventTypeMeta
    if row[1]~=types.Visual and row[1]~=types.Sound then return status.InvalidAlertType end
    if row[2]<limits.MinValue or row[2]>limits.MaxValue then return status.InvalidEventType end
    return status.Success
end
bind(nil,alert)
local categories={}
local function category(id,key,icon,fallback)
    local prefix="COOLDOWN_VIEWER_TOOLTIP_POTION_"..key
    categories[id]={icon="Interface/ICONS/"..icon,tooltipTitle=_G[prefix.."_TITLE"],
        tooltipItemIDFallback=fallback,tooltipDescription=not fallback and _G[prefix.."_DESCRIPTION"] or nil}
end
category(4,"COMBAT","INV_POTION_114")
category(30,"HEALTH","INV_POTION_54")
category(1711,"HEALTHSTONE","Warlock_ Healthstone",5512)
category(2566,"DEMONIC_HEALTHSTONE","Warlock_ Bloodstone",224464)
function m:GetSpellCategoryDataEntry() return categories[self:GetSpellCategory()] end
for key,field in pairs({GetSpellCategoryIcon="icon",GetSpellCategoryTooltipTitle="tooltipTitle",
    GetSpellCategoryTooltipDescription="tooltipDescription"}) do
    m[key]=function(self)
        local data=self:GetSpellCategoryDataEntry()
        return data and data[field]
    end
end
function m:GetSpellCategoryTooltipItemID()
    local data=self:GetSpellCategoryDataEntry()
    if data and (data.tooltipItemIDFallback or self:UsesDynamicAppearance() and self:IsOnCooldown()) then
        local info=self:GetCooldownInfo()
        return info and info.lastItemIDForCategory or data.tooltipItemIDFallback
    end
    return nil
end
function m:GetSpellCategoryTooltipItemLocation()
    local id,info=self:GetSpellCategoryTooltipItemID(),self:GetCooldownInfo()
    if id and info then
        if not info.hasScannedForItemLocation then
            info.lastItemLocationForCategory=nil
            ItemUtil.IteratePlayerInventory(function(loc)
                if C_Item.GetItemID(loc)==id then info.lastItemLocationForCategory=loc return true end
                return false
            end)
            info.hasScannedForItemLocation=true
        end
        local loc=info.lastItemLocationForCategory
        if loc and loc:IsValid() then return loc end
    end
    return nil
end
function m:GetItemLocation()
    local slot=self:GetEquipSlot()
    if slot then
        local loc=ItemLocation:CreateFromEquipmentSlot(slot)
        if loc:IsValid() then return loc end
    end
    return self:GetSpellCategoryTooltipItemLocation()
end
function m:GetSpellTexture()
    if self:GetCooldownDataSource(2)==2 then
        local icon=self:GetSpellCategoryIcon()
        if icon then return icon end
    end
    local aura=self:PreferAuraDataOverSpellData() and self:GetAuraDataCached()
    if aura then return aura.icon or QUESTION_MARK_ICON end
    local slot=ItemUtil.GetEquipSlotTexture(self:GetEquipSlot())
    if slot then return slot end
    local dynamic,info=self:UsesDynamicAppearance(),self:GetCooldownInfo()
    local id=dynamic and self:GetLinkedSpell() or info and info.overrideTooltipSpellID or self:GetBaseSpellID()
    if not id then return self:GetFallbackSpellTexture() end
    local icon,original,conditional=C_Spell.GetSpellTexture(id)
    if dynamic then return conditional or icon end
    return original
end
function m:GetNameText()
    if self:UsesDynamicAppearance() then
        local row=self:GetTotemData() or self:GetAuraDataCached()
        if row then return row.name end
    end
    local loc=self:GetItemLocation()
    if loc then return C_Item.GetItemName(loc) end
    local id=self:GetSpellID(self:GetCooldownDataSource(1))
    if id then return C_Spell.GetSpellName(id) end
    return self:GetSpellCategoryTooltipTitle() or self:HasEditModeData() and HUD_EDIT_MODE_COOLDOWN_VIEWER_EXAMPLE_BUFF_NAME or ""
end
function m:BuildFilterString()
    local tags={}
    local function add(text) if text then tags[#tags+1]=text end end
    local loc,slot,info=self:GetItemLocation(),self:GetEquipSlot(),self:GetCooldownInfo()
    if loc then add(C_Item.GetItemName(loc)) end
    if slot then add(ItemUtil.GetEmptyEquipSlotTooltip(slot)) end
    add(self:GetSpellCategoryTooltipTitle())
    if info then
        for _,key in ipairs({"spellID","overrideSpellID","overrideTooltipSpellID"}) do
            if info[key] then add(C_Spell.GetSpellName(info[key])) end
        end
    end
    return table.concat(tags," ")
end
bind("CooldownViewerItemDataMixin",m)
local v={}
function v:GetCooldownFrame() return self.Cooldown end
function v:GetIconTexture() return self.Icon end
function v:SetViewerFrame(frame) self.viewerFrame=frame end
function v:GetViewerFrame() return self.viewerFrame end
function v:MarkDirty() self.needsFullRefresh=true end
function v:IsDirty() return self.needsFullRefresh end
function v:Clean()
    if self:IsDirty() then self.needsFullRefresh=false self:RefreshData() end
end
function v:IsEditing() return self.isEditing end
function v:SetIsEditing(value) self.isEditing=value self:UpdateShownState() end
function v:HasEditModeData() return self.editModeIndex~=nil end
function v:SetEditModeData(index) self.editModeIndex=index self:RefreshData() end
function v:ClearEditModeData()
    if self:HasEditModeData() then self.editModeIndex=nil self:RefreshData() end
end
function v:ShouldBeActive() return self.cooldownID~=nil end
function v:RefreshActive() self:SetIsActive(self:ShouldBeActive()) end
function v:IsActive() return self.isActive end
function v:SetIsActive(value)
    local spell=self:GetSpellID()
    if self.isActive~=value or self.isActiveSpell~=spell then
        self.isActive,self.isActiveSpell=value,spell
        self:OnActiveStateChanged()
    end
end
function v:OnActiveStateChanged() self:UpdateShownState() end
function v:SetHideWhenInactive(value) self.hideWhenInactive=value self:UpdateShownState() end
function v:ShouldBeShown()
    if self:GetCooldownID() and (not self.allowHideWhenInactive or not self.hideWhenInactive
        or self:IsActive() or CooldownViewerSettings and CooldownViewerSettings:IsVisible()) then return true end
    return not not self:IsEditing()
end
function v:UpdateShownState() self:SetShown(self:ShouldBeShown()) end
function v:SetTimerShown(value)
    local frame=self:GetCooldownFrame()
    if frame then frame:SetHideCountdownNumbers(not value) end
end
function v:IsTimerShown()
    local frame=self:GetCooldownFrame()
    return frame and not frame:GetHideCountdownNumbers() or false
end
function v:SetTooltipsShown(value)
    self:SetMouseClickEnabled(false)
    self:SetMouseMotionEnabled(value)
end
function v:NeedsCooldownUpdate(id,base,category,_,item)
    if self:UpdateFromSpellCategory(id,base,category,item) or id==nil then return true end
    local own=self:GetBaseSpellID()
    if id==own or base==own or id==self:GetSpellID() then return true end
    local info=self:GetCooldownInfo()
    return info~=nil and info.previousOverrideSpellID==id
end
function v:NeedsTargetUpdateRegistration()
    return self:GetCooldownID()~=nil and self.needsRangeCheck==true or self:GetAuraDataUnit()=="target"
end
function v:RefreshTargetUpdateRegistration()
    local viewer=self.viewerFrame
    if not viewer then return end
    if self:NeedsTargetUpdateRegistration() then viewer:RegisterItemFrameForTargetUpdate(self)
    else viewer:UnregisterItemFrameForTargetUpdate(self) end
end
function v:OnAuraInstanceInfoSet(_,instance)
    if self.viewerFrame then self.viewerFrame:RegisterAuraInstanceIDItemFrame(instance,self) end
    self:RefreshTargetUpdateRegistration()
end
function v:OnAuraInstanceInfoCleared(_,instance)
    if self.viewerFrame then self.viewerFrame:UnregisterAuraInstanceIDItemFrame(instance,self) end
    self:RefreshTargetUpdateRegistration()
end
function v:RefreshIconBorder()
    if self.DebuffBorder then self.DebuffBorder:UpdateFromAuraData(self:GetAuraDataCached()) end
end
function v:ShouldTriggerAvailableAlert(now)
    return self.allowAvailableAlert and self.availableAlertTriggerTime and now>=self.availableAlertTriggerTime
end
function v:GetPandemicAlertTriggerTime() return self.pandemicAlertTriggerTime end
function v:ShouldTriggerPandemicAlert(now)
    return self.pandemicAlertTriggerTime and now>=self.pandemicAlertTriggerTime
        and (not self.nextAvailableTimeToPlayPandemicAlert or now>=self.nextAvailableTimeToPlayPandemicAlert)
end
function v:IsInPandemicTime(now)
    return self.pandemicStartTime and now>=self.pandemicStartTime and now<=self.pandemicEndTime
end
function v:AddChargeGainedAlertTime(count,deadline)
    self.chargeGainedAlertTimes=self.chargeGainedAlertTimes or {}
    self.chargeGainedAlertTimes[count]=deadline
end
function v:ShouldTriggerChargeGainedAlert(now)
    for count,deadline in pairs(self.chargeGainedAlertTimes or {}) do
        if now>=deadline then self.chargeGainedAlertTimes[count]=nil return true end
    end
end
function v:OnLoad()
    self:RefreshActive()
    local cooldown=self:GetCooldownFrame()
    if cooldown and self.cooldownFont then cooldown:SetCountdownFont(self.cooldownFont) end
end
function v:OnCooldownViewerSpellOverrideUpdatedEvent(base,id)
    if base==self:GetBaseSpellID() then self:SetOverrideSpell(id) self:RefreshData() end
end
function v:OnSpellUpdateCooldownEvent(id,base,category,recovery,item)
    if self:NeedsCooldownUpdate(id,base,category,recovery,item) then self:RefreshData()
    elseif recovery==Constants.SpellCooldownConsts.GLOBAL_RECOVERY_CATEGORY then self:RefreshCooldownOnly() end
end
function v:RefreshCooldownOnly() self:RefreshData() end
function v:OnBagUpdateCooldownEvent() if self:IsItem() then self:RefreshData() end end
function v:OnSpellUpdateIconEvent() self:RefreshSpellTexture() end
function v:RefreshSpellTexture()
    local texture=self:GetSpellTexture()
    self:GetIconTexture():SetTexture(texture)
end
function v:UpdateTooltip() if GameTooltip:IsOwned(self) then self:RefreshTooltip() end end
function v:NeedsAddedAuraUpdate(aura)
    return aura.sourceUnit=="player" and (self:UpdateLinkedSpell(aura.spellId) or aura.spellId==self:GetSpellID())
end
function v:OnUnitAuraAddedEvent(info)
    for _,aura in ipairs(info.addedAuras) do
        if self:NeedsAddedAuraUpdate(aura) then self:RefreshData() break end
    end
end
function v:OnUnitAuraRemovedEvent()
    if self:GetAuraSpellID()==self:GetLinkedSpell() then self:SetLinkedSpell(nil) end
    self:ClearAuraInstanceInfo()
    self:RefreshData()
end
function v:OnUnitAuraUpdatedEvent()
    self:RefreshData()
    self:CheckSetPandemicAlertTriggerTime()
end
function v:NeedsTotemUpdate(previous,slot,id)
    return self:UpdateLinkedSpell(id) or id==self:GetSpellID() or id==0 and slot~=nil and slot==previous
end
function v:GetPreferredTotemSlotInfo()
    local slot=self.preferredTotemUpdateSlot
    local row=slot and self:GetCurrentPlayerTotemCache()[slot]
    if row and row.spellID==self:GetSpellID() then return row end
end
function v:RefreshTotemData()
    local previous=self:GetTotemSlot()
    self:ClearTotemData()
    local preferred=self:GetPreferredTotemSlotInfo()
    if preferred then self:SetTotemData(preferred) return end
    for slot,row in pairs(self:GetCurrentPlayerTotemCache()) do
        if self:NeedsTotemUpdate(previous,slot,row.spellID) then self:SetTotemData(row) return end
    end
end
function v:OnPlayerTotemUpdateEvent(slot,id)
    if self:NeedsTotemUpdate(self:GetTotemSlot(),slot,id) then
        self.preferredTotemUpdateSlot=slot
        self:RefreshData()
    end
end
function v:OnCooldownIDSet()
    CooldownViewerItemDataMixin.OnCooldownIDSet(self)
    self:RefreshAlerts()
end
function v:ResetCooldownData()
    CooldownViewerItemDataMixin.ResetCooldownData(self)
    self.alertsByEvent={}
    self.allowAvailableAlert,self.availableAlertTriggerTime=nil,nil
    self.pandemicAlertTriggerTime,self.pandemicStartTime,self.pandemicEndTime=nil,nil,nil
    self.isActive=nil
    self:RefreshOnUpdateRegistration()
end
function v:NeedsOnUpdateRegistration()
    return self.pandemicAlertTriggerTime or (self.alertsByEvent and next(self.alertsByEvent))
end
function v:RefreshOnUpdateRegistration()
    local frame=self.viewerFrame
    if not frame then return end
    if self:NeedsOnUpdateRegistration() then frame:RegisterItemFrameForOnUpdate(self)
    else frame:UnregisterItemFrameForOnUpdate(self) end
end
function v:RefreshAlerts()
    self.alertsByEvent={}
    local manager=CooldownViewerSettings and CooldownViewerSettings.GetLayoutManager and CooldownViewerSettings:GetLayoutManager()
    local rows=manager and manager:GetAlerts(self:GetCooldownID())
    for _,row in ipairs(rows or {}) do
        local id=CooldownViewerAlert_GetEvent(row)
        local list=self.alertsByEvent[id] or {}
        self.alertsByEvent[id]=list
        list[#list+1]=row
    end
    self:RefreshOnUpdateRegistration()
end
function v:TriggerAlertEvent(id)
    local list=self.alertsByEvent and self.alertsByEvent[id]
    if list then
        local name=self:GetNameText()
        for _,row in ipairs(list) do CooldownViewerAlert_PlayAlert(self,name,row,"Gameplay SFX") end
    end
end
local events=Enum.CooldownViewerAlertEventType
function v:TriggerAvailableAlert()
    self:TriggerAlertEvent(events.Available)
    self:RefreshData()
    self.allowAvailableAlert,self.availableAlertTriggerTime=nil,nil
end
function v:TriggerChargeGainedAlert() self:TriggerAlertEvent(events.ChargeGained) end
function v:TriggerAuraAppliedAlert() self:TriggerAlertEvent(events.OnAuraApplied) end
function v:TriggerAuraRemovedAlert() self:TriggerAlertEvent(events.OnAuraRemoved) end
function v:CheckSetPandemicAlertTriggerTime(aura,now)
    if self:IsItem() or not self:CanUseAuraForDisplay() then return false end
    aura,now=aura or self:GetAuraDataCached(),now or GetTime()
    if not aura or aura.expirationTime<=now or not self:CanTriggerAlertType(events.PandemicTime) then return false end
    local carry=C_UnitAuras.GetRefreshCarryOverDuration(self:GetAuraDataUnit(),aura.auraInstanceID,self:GetSpellID()) or 0
    if carry<=0 then return false end
    self:SetPandemicAlertTriggerTime(now,aura.expirationTime-carry,aura.expirationTime)
    return true
end
function v:SetPandemicAlertTriggerTime(now,start,finish)
    self.pandemicAlertTriggerTime,self.pandemicStartTime,self.pandemicEndTime=start,start,finish
    self:CheckPandemicTimeDisplay(now)
    self:RefreshOnUpdateRegistration()
end
function v:TriggerPandemicAlert()
    assertsafe(self.pandemicEndTime,"Missing pandemic end time")
    self.pandemicAlertTriggerTime=nil
    self.nextAvailableTimeToPlayPandemicAlert=self.pandemicEndTime
    self:TriggerAlertEvent(events.PandemicTime)
end
function v:CheckPandemicTimeDisplay(now)
    if self:IsInPandemicTime(now) then self:ShowPandemicStateFrame()
    else self:HidePandemicStateFrame() end
end
function v:ShowPandemicStateFrame()
    if not self.PandemicIcon then self.PandemicIcon=self:GetViewerFrame():SetupPandemicStateFrameForItem(self) end
    self.PandemicIcon:Show()
end
function v:HidePandemicStateFrame()
    if self.PandemicIcon then
        self:GetViewerFrame():HidePandemicStateFrame(self.PandemicIcon)
        self.PandemicIcon=nil
    end
    self:RefreshOnUpdateRegistration()
end
function v:OnUpdate(_,now)
    if self:ShouldTriggerAvailableAlert(now) then self:TriggerAvailableAlert() end
    if self:ShouldTriggerPandemicAlert(now) then self:TriggerPandemicAlert(now) end
    self:CheckPandemicTimeDisplay(now)
    if self:ShouldTriggerChargeGainedAlert(now) then self:TriggerChargeGainedAlert() end
end
function v:OnNewTarget()
    self:SetIsActive(false)
    self:SetLinkedSpell(nil)
    self:SetPandemicAlertTriggerTime(GetTime(),nil,nil)
end
function v:IsUsingVisualDataSource_Spell() return self.wasSetFromCharges or self.wasSetFromCooldown or self.wasSetFromAura end
function v:IsUsingVisualDataSource_Any() return self:IsUsingVisualDataSource_Spell() or self.wasSetFromItem or self.wasSetFromEditMode end
function v:ClearVisualDataSource()
    self.wasSetFromCharges,self.wasSetFromCooldown,self.wasSetFromAura=false,false,false
    self.wasSetFromItem,self.wasSetFromEditMode=false,false
end
function v:AddVisualDataSource_Charges() self.wasSetFromCharges=true end
function v:HasVisualDataSource_Charges() return self.wasSetFromCharges end
function v:AddVisualDataSource_Cooldown() self.wasSetFromCooldown=true end
function v:AddVisualDataSource_Aura() self.wasSetFromAura=true end
function v:AddVisualDataSource_Item() self.wasSetFromItem=true end
function v:HasVisualDataSource_Item() return self.wasSetFromItem end
function v:AddVisualDataSource_EditMode()
    assertsafe(not self:IsUsingVisualDataSource_Spell(),"Edit mode conflicts with a spell source")
    self.wasSetFromEditMode=true
end
bind("CooldownViewerItemMixin",v)
local cast={}
function cast:IsActivelyCast() return true end
function cast:IsExpired()
    return self.cooldownStartTime==0 or self.cooldownStartTime+self.cooldownDuration<=GetTime()
end
function cast:IsOnCooldown() return self.isOnActualCooldown and not self:IsExpired() end
function cast:GetChargeCountFrame() return self.ChargeCount end
function cast:GetCooldownFlashFrame() return self.CooldownFlash end
function cast:GetOutOfRangeTexture() return self.OutOfRange end
bind("CooldownViewerCooldownItemMixin",cast)

-- CooldownViewerSettings.lua overrides the side tab's default tooltip callback.
bind("CooldownViewerSettingsTabMixin",{
    SetTooltipTextSetupFunction=function(self,fn) self.tooltipTextSetupFn=fn end,
    GetTooltipTextSetupFunction=function(self) return self.tooltipTextSetupFn end,
})
