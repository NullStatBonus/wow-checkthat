-- Forever Blizzard_CooldownViewer/CooldownViewerSettings{Constants,LayoutManager}.lua
local st,installed,era=...
if era or not rawget(_G,"CooldownViewerLayoutManagerMixin") then return end
Enum.CDMLayoutMode=Enum.CDMLayoutMode or {AccessOnly=false,AllowCreate=true}
Enum.CooldownLayoutType=Enum.CooldownLayoutType or {Character=1,Account=2}
Enum.CooldownLayoutStatus=Enum.CooldownLayoutStatus or {Success=0,InvalidLayoutName=1,TooManyLayouts=2,
    AttemptToModifyDefaultLayoutWouldCreateTooManyLayouts=3,TooManyAlerts=4,InvalidOrderChange=5,NoValidAlerts=6}
local S,mode=Enum.CooldownLayoutStatus,Enum.CDMLayoutMode
local L,M={},{}
function L.Create(id,name,spec)
    assertsafe(type(id)=="number" and id~=0,"Illegal use of default layout id")
    return {layoutID=id,layoutName=name,classAndSpecTag=spec}
end
function L.GetID(a) return a.layoutID end
function L.GetType() return Enum.CooldownLayoutType.Character end
function L.GetNameExplicit(a) return a.layoutName and a.layoutName~="" and a.layoutName or nil end
function L.GetName(a) return L.GetNameExplicit(a) or CooldownViewerUtil.GetClassAndSpecTagText(a.classAndSpecTag) or UNKNOWN end
function L.SetName(a,v) a.layoutName=v end
function L.GetClassAndSpecTag(a) return a.classAndSpecTag end
function L.GetCooldownInfo(a,create)
    if create and not a.cooldownInfo then a.cooldownInfo={} end
    return a.cooldownInfo
end
function L.IsDefaultLayout(a) return a.isDefault end
function L.SetIsDefault(a,v) a.isDefault=v end
function M:Init(provider,serializer)
    self.dataProvider,self.serializer=provider,serializer
    self:InitMemberVariables()
end
function M:InitMemberVariables() self.layouts,self.lastActiveLayoutIDsPerSpec={},{} end
function M:GetDataProvider() return self.dataProvider end
function M:GetSerializer() return self.serializer end
function M:IsLoaded()
    if not self.layouts then return false end
    local s=self:GetSerializer()
    return s and s:IsLoaded()
end
function M:SaveLayouts()
    local dirty=self:HasPendingChanges()
    if dirty then self:GetSerializer():WriteData() end
    self:SetHasPendingChanges(false)
    local verbose=self.isVerboseChange
    self.isVerboseChange=nil
    return dirty,verbose
end
function M:ResetToDefaults()
    self:GetSerializer():ResetToDefaults()
    self:ClearActiveLayout()
    self:InitMemberVariables()
end
function M:ResetCurrentToDefaults()
    local id=self:GetActiveLayoutID()
    if id then self:RemoveLayout(id) end
end
function M:UseDefaultLayout()
    if self:GetActiveLayoutID() then self:ClearActiveLayout() end
    local spec=self:GetCurrentSpecTag()
    if spec and not self:IsPreviouslyActiveLayoutForSpecDefault(spec) then
        self:SetPreviouslyActiveLayoutForSpecToDefault(spec)
        self:SetHasPendingChanges(true,false)
    end
end
function M:IsUsingDefaultLayout() return self:GetActiveLayout(mode.AccessOnly)==nil end
function M:IsDefaultLayoutID(id) return id==self:GetDefaultLayoutID() end
function M:GetDefaultLayoutID() return 0 end
function M:GetActiveLayout(access)
    local id=self:GetActiveLayoutID()
    if id then
        local a=self:GetLayout(id)
        assertsafe(a~=nil,"Missing active layout")
        if a then return a end
    end
    if access==mode.AllowCreate and self:AreChangesAllowed(true) then
        local a=self:AddLayout(nil,self:GetCurrentSpecTag())
        self:SetActiveLayout(a)
        return a
    end
    return nil
end
function M:GetActiveLayoutID() return self.activeLayoutID end
function M:SetActiveLayout(a)
    if not self:CanActivateLayout(a) or self:GetActiveLayoutID()==a.layoutID then return false end
    self.activeLayoutID=a.layoutID
    self:SetPreviouslyActiveLayout(a)
    self:SetHasPendingChanges(true,false)
    return true
end
function M:SetActiveLayoutByID(id) return self:SetActiveLayout(self:GetLayout(id)) end
function M:ClearActiveLayout()
    local changed=self.activeLayoutID~=nil
    self.activeLayoutID=nil
    if changed then self:SetHasPendingChanges(true,false) end
end
function M:CanActivateLayout(a)
    local existing=self:GetLayout(a.layoutID)
    assertsafe(existing~=nil,"Missing layout")
    return existing~=nil and existing.classAndSpecTag==CooldownViewerUtil.GetCurrentClassAndSpecTag()
end
function M:GetCurrentSpecTag()
    self.currentSpecTag=self.currentSpecTag or CooldownViewerUtil.GetCurrentClassAndSpecTag()
    return self.currentSpecTag
end
function M:GetBestLayoutForSpec()
    self.currentSpecTag=nil
    local spec=self:GetCurrentSpecTag()
    if not spec or self:IsPreviouslyActiveLayoutForSpecDefault(spec) then return nil end
    local id=self:GetPreviouslyActiveLayoutIDForSpec(spec)
    if id and self:GetLayout(id) then return self:GetLayout(id) end
    for _,a in self:EnumerateLayouts() do if a.classAndSpecTag==spec then return a end end
    return nil
end
function M:SwitchToBestLayoutForSpec()
    local a=self:GetBestLayoutForSpec()
    if a then self:SetActiveLayout(a) else self:ClearActiveLayout() end
end
function M:SetPreviouslyActiveLayout(a)
    self.lastActiveLayoutIDsPerSpec=self.lastActiveLayoutIDsPerSpec or {}
    self.lastActiveLayoutIDsPerSpec[a.classAndSpecTag]=a.layoutID
end
function M:SetPreviouslyActiveLayoutByName(name,spec)
    local a=self:GetLayoutByName(name,spec)
    if a then self:SetPreviouslyActiveLayout(a) end
end
function M:SetPreviouslyActiveLayoutForSpecToDefault(spec)
    if spec and self.lastActiveLayoutIDsPerSpec then self.lastActiveLayoutIDsPerSpec[spec]=0 end
end
function M:RemovePreviouslyActiveLayout(a)
    local ids=self.lastActiveLayoutIDsPerSpec
    if ids and ids[a.classAndSpecTag]==a.layoutID then ids[a.classAndSpecTag]=nil end
end
function M:GetPreviouslyActiveLayoutIDForSpec(spec) return self.lastActiveLayoutIDsPerSpec and self.lastActiveLayoutIDsPerSpec[spec] end
function M:IsPreviouslyActiveLayoutForSpecDefault(spec) return self:GetPreviouslyActiveLayoutIDForSpec(spec)==0 end
function M:EnumeratePreviouslyActiveLayoutIDs()
    if self.lastActiveLayoutIDsPerSpec then return pairs(self.lastActiveLayoutIDsPerSpec) end
    return nop
end
function M:CheckGetLayoutID(id)
    if type(id)=="number" and not self:GetLayout(id) then return id end
    local highest=-math.huge
    for key in pairs(self.layouts or {}) do highest=math.max(key,highest) end
    return highest==-math.huge and 1 or highest+1
end
function M:SetShouldCheckAddLayoutStatus(value) self.shouldCheckAddLayoutStatus=value end
function M:ShouldCheckAddLayoutStatus() return self.shouldCheckAddLayoutStatus end
function M:AddLayout(name,spec,id)
    assertsafe(spec~=nil,"Unable to add layout without valid class and spec")
    local status=self:GetAddLayoutStatus(name)
    if status~=S.Success then return nil,status end
    return self:CheckAddFullLayout(L.Create(self:CheckGetLayoutID(id),name,spec),id)
end
function M:CheckAddFullLayout(a,id)
    assertsafe(self:GetLayout(a.layoutID)==nil,"LayoutID already exists")
    self.layouts[a.layoutID]=a
    self:SetHasPendingChanges(true,false)
    a.isDefault=not L.GetNameExplicit(a) and not id
    return a,S.Success
end
function M:ImportLayout(name,a)
    if not self:IsValidLayoutName(name) then return nil,S.InvalidLayoutName end
    a=self:EnsureLayoutHasUniqueID(a)
    a.layoutName=name
    return self:CheckAddFullLayout(a,a.layoutID)
end
function M:CopyLayout(a)
    local copy=CopyTable(a)
    copy.layoutID=self:CheckGetLayoutID()
    return copy
end
function M:EnsureLayoutHasUniqueID(a)
    if self:GetLayout(a.layoutID) then return self:CopyLayout(a) end
    return a
end
function M:SetLayout(id,a)
    assertsafe(a.classAndSpecTag~=nil,"Unable to set layout without valid class and spec")
    self.layouts[id]=a
    return a
end
function M:RemoveLayout(id)
    if id==self:GetActiveLayoutID() then self:ClearActiveLayout() end
    local a=self:GetLayout(id)
    if a then
        self.layouts[id]=nil
        self:RemovePreviouslyActiveLayout(a)
        self:SetHasPendingChanges(true,false)
    end
end
function M:GetLayout(id) return self.layouts[id] or nil end
function M:GetLayoutByName(name,spec)
    for _,a in self:EnumerateLayouts() do
        if L.GetName(a)==name and (not spec or spec==a.classAndSpecTag) then return a end
    end
end
function M:EnumerateLayouts()
    if self.layouts then return pairs(self.layouts) end
    return nop
end
function M:GetCooldownIDDataBlockForLayout(a,id,access)
    local create=access==mode.AllowCreate
    local info=L.GetCooldownInfo(a,create)
    if create and not info[id] then info[id]={} end
    return info and info[id],S.Success
end
function M:GetCooldownInfoDataBlock(info,access) return self:GetCooldownIDDataBlock(info.cooldownID,access) end
function M:RemoveCooldownInfoDataBlock(info)
    assertsafe(self:GetCooldownInfoDataBlock(info,mode.AccessOnly)~=nil,"Missing cooldown block")
    local a,status=self:GetActiveLayout(mode.AccessOnly)
    if a and a.cooldownInfo then a.cooldownInfo[info.cooldownID]=nil end
    return status
end
function M:GetAlertsForLayout(a,id,access)
    local block,status=self:GetCooldownIDDataBlockForLayout(a,id,access)
    if block and not block.alerts and access==mode.AllowCreate then block.alerts={} end
    return block and block.alerts,status
end
for _,key in ipairs({"GetAlerts","GetCooldownIDDataBlock"}) do
    M[key]=function(self,id,access)
        local a,status=self:GetActiveLayout(access)
        if a then return self[key.."ForLayout"](self,a,id,access) end
        return nil,status
    end
end
function M:GetNumAlerts(id,access)
    local alerts,status=self:GetAlerts(id,access)
    return alerts and #alerts or 0,status
end
function M:SetHasPendingChanges(value,verbose)
    self.isVerboseChange=self.isVerboseChange or verbose
    if self.hasPendingChanges~=value then
        self.hasPendingChanges=value
        EventRegistry:TriggerEvent("CooldownViewerSettings.OnPendingChanges",self,value)
        self:NotifyListeners()
    elseif value then self:NotifyListeners() end
end
function M:HasPendingChanges() return not not self.hasPendingChanges end
for name,key in pairs({OrderedCooldownIDs="orderedCooldownIDs",HiddenGroupBuffs="hiddenGroupBuffs",GroupBuffVisualAlerts="groupBuffVisualAlerts"}) do
    L["Get"..name]=function(a) return a[key] end
    L["Set"..name]=function(a,v) a[key]=v end
    local write="Write"..(name=="OrderedCooldownIDs" and "CooldownOrder" or name).."To"
    M[write.."Layout"]=function(self,a,v)
        if not a[key] or not tCompare(a[key],v) then
            a[key]=CopyTable(v)
            self:SetHasPendingChanges(true,true)
        end
    end
    M[write.."ActiveLayout"]=function(self,v,access)
        if name=="OrderedCooldownIDs" then assertsafe(v~=nil,"Invalid orderedCooldownIDs") end
        local a=self:GetActiveLayout(access)
        if a then self[write.."Layout"](self,a,v) end
    end
end
function M:WriteCooldownInfo_KeyValue(info,key,value)
    local static=C_CooldownViewer.GetCooldownViewerCooldownInfo(info.cooldownID)
    local block=self:GetCooldownInfoDataBlock(info,mode.AccessOnly)
    if static and self:GetDataProvider():IsDefaultValue(info.cooldownID,key,value) then
        info[key]=value
        if block then block[key]=nil end
    elseif static then
        if not block then
            local status
            block,status=self:GetCooldownInfoDataBlock(info,mode.AllowCreate)
            if status~=S.Success then return status end
        end
        if block and block[key]~=value then
            block[key],info[key]=value,value
            self:SetHasPendingChanges(true,true)
        end
        return S.Success
    end
    if block and (not static or not next(block)) then
        self:RemoveCooldownInfoDataBlock(info)
        self:SetHasPendingChanges(true,true)
    end
    return S.Success
end
function M:WriteCooldownInfo_Category(info,value) return self:WriteCooldownInfo_KeyValue(info,"category",tonumber(value)) end
function M:CopyLayoutToClipboard(a)
    local data=a and self:GetSerializer():SerializeLayouts(a.layoutID)
    if not data then return false end
    CopyToClipboard(data)
    return true
end
function M:CreateLayoutsFromSerializedData(text)
    if type(text)=="string" and #text>0 then return self:GetSerializer():DeserializeLayouts(text,true) end
    return nil
end
function M:WriteCooldownCategoryToLayout(a,category,ids)
    for _,id in pairs(ids) do self:GetCooldownIDDataBlockForLayout(a,id,mode.AllowCreate).category=tonumber(category) end
end
function M:WriteCooldownAlertsToLayout(a,alerts)
    for id,list in pairs(alerts) do
        local rows=self:GetAlertsForLayout(a,id,mode.AllowCreate)
        assertsafe(#rows==0,"Alerts table should be empty when loading saved data")
        for _,alert in ipairs(list) do table.insert(rows,alert) end
    end
end
function M:DeserializeCooldownInfo(info)
    local block=self:GetCooldownInfoDataBlock(info,mode.AccessOnly)
    if block then info.category=tonumber(block.category or info.category) end
end
function M:FindExistingAlert(id,alert)
    for _,row in ipairs(self:GetAlerts(id,mode.AccessOnly) or {}) do
        if CooldownViewerAlert_Matches(row,alert) then return row end
    end
    return nil
end
function M:FindExactAlert(id,alert)
    for _,row in ipairs(self:GetAlerts(id,mode.AccessOnly) or {}) do if row==alert then return row end end
    return nil
end
function M:AddAlert(id,alert)
    local status=self:GetAddAlertStatus(id,alert)
    if status==Enum.CooldownViewerAddAlertStatus.Success then
        table.insert(self:GetAlerts(id,mode.AllowCreate),alert)
        self:SetHasPendingChanges(true,true)
    end
    return status
end
function M:UpdateAlert(id,alert,replacement)
    local row=self:FindExactAlert(id,alert)
    if row then
        CooldownViewerAlert_Assign(row,replacement)
        self:SetHasPendingChanges(true,true)
    end
end
function M:RemoveAlert(id,alert)
    local rows=self:GetAlerts(id,mode.AccessOnly)
    for i,row in ipairs(rows or {}) do
        if CooldownViewerAlert_Matches(row,alert) then
            table.remove(rows,i)
            self:SetHasPendingChanges(true,true)
            break
        end
    end
end
function M:RemoveAllAlerts(id)
    local rows=self:GetAlerts(id,mode.AccessOnly)
    if rows then wipe(rows) end
end
function M:CreateRestorePoint()
    local id=self:GetActiveLayoutID()
    local a=self:GetActiveLayout(mode.AccessOnly)
    self.restorePoint={layoutID=id,layout=a and CopyTable(a)}
end
function M:DestroyRestorePoint() self.restorePoint=nil end
function M:CanUseRestorePoint() return self.restorePoint~=nil and self:HasPendingChanges() end
function M:ResetToRestorePoint()
    local point=self.restorePoint
    if not point then return end
    local id=self:GetActiveLayoutID()
    if id then
        self:ClearActiveLayout()
        self:RemoveLayout(id)
    end
    if point.layoutID and point.layout then
        self:SetLayout(point.layoutID,point.layout)
        self:SetActiveLayoutByID(point.layoutID)
    end
end
function M:NotifyListeners()
    if self:AreNotificationsLocked() then
        self.needsNotificationAfterUnlock=true
        return
    end
    self.needsNotificationAfterUnlock=false
    if not self.notificationsCompletelyDisabled then
        assertsafe(not self.notifying,"This is not re-entrant")
        self.notifying=true
        EventRegistry:TriggerEvent("CooldownViewerSettings.OnDataChanged")
        self.notifying=false
    end
end
function M:LockNotifications() self.notificationLockCount=(self.notificationLockCount or 0)+1 end
function M:UnlockNotifications(force)
    self.notificationLockCount=(self.notificationLockCount or 0)-1
    assertsafe(self.notificationLockCount>=0,"CooldownLayoutManager notification lock count unbalanced")
    if self.notificationLockCount==0 and (force or self.needsNotificationAfterUnlock) then self:NotifyListeners() end
end
function M:AreNotificationsLocked() return self.notificationLockCount and self.notificationLockCount>0 end
function M:CheckDisableNotifications() if self.notifying then self.notificationsCompletelyDisabled=true end end
function M:EnableNotifications() self.notificationsCompletelyDisabled=false end
function M:IsValidLayoutName(name) return name and name~="" and C_EditMode.IsValidLayoutName(name) end
function M:RenameLayout(id,name)
    local a=self:GetLayout(id)
    if a and L.GetName(a)~=name and self:IsValidLayoutName(name) then
        a.layoutName=name
        self:SetHasPendingChanges(true,true)
    end
end
function M:GetMaxLayoutsForType() return 5 end
function M:GetLayoutCountOfType(kind)
    local n=0
    for _,a in self:EnumerateLayouts() do if L.GetType(a)==kind then n=n+1 end end
    return n
end
function M:AreLayoutsOfTypeMaxed(kind) return self:GetLayoutCountOfType(kind)>=self:GetMaxLayoutsForType(kind) end
function M:AreLayoutsFullyMaxed() return self:AreLayoutsOfTypeMaxed(Enum.CooldownLayoutType.Character) end
function M:HasActiveChanges() return self:HasPendingChanges() end
function M:GetMaxLayoutsErrorText() return COOLDOWN_VIEWER_SETTINGS_ADD_ALERT_TOOLTIP_DISABLED_MAXED_LAYOUTS end
function M:IsCharacterSpecificLayout() return true end
function M:GetLayoutName(a) return L.GetName(a) end
function M:AreChangesAllowed()
    if self:IsUsingDefaultLayout() and self:AreLayoutsFullyMaxed() then
        return S.AttemptToModifyDefaultLayoutWouldCreateTooManyLayouts
    end
    return S.Success
end
function M:GetAddLayoutStatus(name)
    if self:ShouldCheckAddLayoutStatus() then
        -- Forever reads MaxLayoutsReached here even though its constants define only TooManyLayouts.
        if self:AreLayoutsFullyMaxed() then return S.MaxLayoutsReached end
        if name and not self:IsValidLayoutName(name) then return S.InvalidLayoutName end
    end
    return S.Success
end
function M:GetCooldownOrderChangeStatus(src,dst,ids)
    local status=self:AreChangesAllowed()
    if status~=S.Success then return status end
    if src<=0 or src>#ids or dst<=0 or dst>#ids then return S.InvalidOrderChange end
    return S.Success
end
function M:GetCooldownCategoryChangeStatus() return self:AreChangesAllowed() end
function M:GetAddAlertStatus(id,alert)
    local status=self:AreChangesAllowed()
    if status~=S.Success then return status end
    if self:GetNumAlerts(id,mode.AccessOnly)>=self:GetMaxNumAlertsPerItem() then return S.TooManyAlerts end
    if alert then
        local code=CooldownViewerAlert_GetAlertStatus(alert)
        if code~=Enum.CooldownViewerAddAlertStatus.Success then return code end
        if self:FindExistingAlert(id,alert) then return Enum.CooldownViewerAddAlertStatus.AlertAlreadyExists end
    end
    return S.Success
end
function M:GetMaxNumAlertsPerItem() return 3 end
local function bind(t,key,path,fn)
    if st.generated[path] and t[key]==st.generated[path] then
        t[key]=fn
        st.generated[path],st.installedFrom[path]=nil,"fake_viewerlayout.lua"
        installed[#installed+1]=path
    end
end
for name,fn in pairs(L) do
    local path="CooldownManagerLayout_"..name
    bind(_G,path,path,fn)
end
for name,fn in pairs(M) do bind(CooldownViewerLayoutManagerMixin,name,"CooldownViewerLayoutManagerMixin."..name,fn) end
