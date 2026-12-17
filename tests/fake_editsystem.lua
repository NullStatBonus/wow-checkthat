-- Blizzard_EditMode/Shared/EditModeSystemTemplates.lua on Era and Forever.
local st,installed,era=...
local g=_G
local manager,dialog=g.EditModeManagerFrame,g.EditModeSystemSettingsDialog
if not (g.EditModeSystemMixin and manager and dialog) then return end
local function hook() end
local function install(name,methods,instance)
    local t=g[name]
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if fn==hook then
            st.clientHooks=st.clientHooks or {}
            st.clientHooks[path]=true
        end
        -- Source closures use private magnetism and UIParent tables. Registered
        -- frames and layout resets need the simulator's live frame managers.
        local live=path=="EditModeSystemMixin.UpdateMagnetismRegistration" or path=="EditModeSystemMixin.OnDragStop"
            or path=="EditModeManagerFrameMixin.RevertAllChanges"
            or path=="EditModeUnitFrameSystemMixin.UpdateSystemSettingRaidGroupDisplayType"
        if st.generated[path] and t[key]==st.generated[path] or live and st.installedFrom[path]=="blizzard-ui" then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_editsystem.lua"
            installed[#installed+1]=path
        end
        if instance then instance[key]=t[key] or fn end
    end
end

-- EditModeSettingDisplayInfo.lua. Numeric setting maps are absent in the
-- census. Restore known conversions and keep other settings in raw units.
local display=g.EditModeSettingDisplayInfoManager
local enum=g.Enum
for _,system in pairs(enum.EditModeSystem) do
    display.displayInfoMap[system]=display.displayInfoMap[system] or {}
end
local cast,chat=enum.EditModeSystem.CastBar,enum.EditModeSystem.ChatFrame
local ckeys,parts=enum.EditModeCastBarSetting,enum.EditModeChatFrameSetting
local slider=enum.EditModeSettingDisplayType.Slider
local function info(system,setting,name,min,max,step,axis)
    local row={setting=setting,name=name,type=min and slider or enum.EditModeSettingDisplayType.Checkbox,
        minValue=min,maxValue=max,stepSize=step}
    if axis then
        row.isCompositeNumberSetting=true
        row.compositeNumberHundredsSetting=parts[axis.."Hundreds"]
        row.compositeNumberTensAndOnesSetting=parts[axis.."TensAndOnes"]
    end
    local percent=step==10
    if percent then row.formatter=function(value) return g.FormatPercentage(value/100,true) end end
    function row:ClampValue(v)
        if self.options then return g.Clamp(v,0,#self.options-1) end
        return g.Clamp(v,self.minValue or 0,self.maxValue or 1)
    end
    function row:ConvertValue(v,forDisplay)
        if not percent then return forDisplay and self:ClampValue(v) or v end
        if forDisplay then return self:ClampValue(v*step+min) end
        return (v-min)/step
    end
    function row:ConvertValueForDisplay(v) return self:ConvertValue(v,true) end
    local map,list=display.displayInfoMap,display.systemSettingDisplayInfo
    map[system],list[system]=map[system] or {},list[system] or {}
    if not map[system][setting] then
        map[system][setting]=row
        list[system][#list[system]+1]=row
    end
    return map[system][setting]
end
local function dropdown(key,name,options)
    local row=info(enum.EditModeSystem.ActionBar,key,name)
    row.type=enum.EditModeSettingDisplayType.Dropdown
    row.options=options
end
local action,ak=enum.EditModeSystem.ActionBar,enum.EditModeActionBarSetting
dropdown(ak.Orientation,g.HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION,{
    {value=enum.ActionBarOrientation.Horizontal,text=g.HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION_HORIZONTAL},
    {value=enum.ActionBarOrientation.Vertical,text=g.HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION_VERTICAL}})
local rows=info(action,ak.NumRows,g.HUD_EDIT_MODE_SETTING_ACTION_BAR_NUM_ROWS,1,4)
rows.altName=g.HUD_EDIT_MODE_SETTING_ACTION_BAR_NUM_COLUMNS
info(action,ak.NumIcons,g.HUD_EDIT_MODE_SETTING_ACTION_BAR_NUM_ICONS,6,12)
info(action,ak.IconSize,g.HUD_EDIT_MODE_SETTING_ACTION_BAR_ICON_SIZE,50,200,10)
info(action,ak.IconPadding,g.HUD_EDIT_MODE_SETTING_ACTION_BAR_ICON_PADDING,2,10,1)
dropdown(ak.VisibleSetting,g.HUD_EDIT_MODE_SETTING_ACTION_BAR_VISIBLE_SETTING,{
    {value=enum.ActionBarVisibleSetting.Always,text=g.HUD_EDIT_MODE_SETTING_ACTION_BAR_VISIBLE_SETTING_ALWAYS},
    {value=enum.ActionBarVisibleSetting.InCombat,text=g.HUD_EDIT_MODE_SETTING_ACTION_BAR_VISIBLE_SETTING_IN_COMBAT},
    {value=enum.ActionBarVisibleSetting.OutOfCombat,text=g.HUD_EDIT_MODE_SETTING_ACTION_BAR_VISIBLE_SETTING_OUT_OF_COMBAT},
    {value=enum.ActionBarVisibleSetting.Hidden,text=g.HUD_EDIT_MODE_SETTING_ACTION_BAR_VISIBLE_SETTING_HIDDEN}})
info(action,ak.AlwaysShowButtons,g.HUD_EDIT_MODE_SETTING_ACTION_BAR_ALWAYS_SHOW_BUTTONS)
info(action,ak.HideBarArt,g.HUD_EDIT_MODE_SETTING_ACTION_BAR_HIDE_BAR_ART)
info(action,ak.HideBarScrolling,g.HUD_EDIT_MODE_SETTING_ACTION_BAR_HIDE_BAR_SCROLLING)
local mini,mk=enum.EditModeSystem.Minimap,enum.EditModeMinimapSetting
info(mini,mk.HeaderUnderneath,g.HUD_EDIT_MODE_SETTING_MINIMAP_HEADER_UNDERNEATH)
info(mini,mk.RotateMinimap,g.HUD_EDIT_MODE_SETTING_MINIMAP_ROTATE_MINIMAP)
info(mini,mk.Size,g.HUD_EDIT_MODE_SETTING_MINIMAP_SIZE,50,200,10)
if not era then info(mini,mk.IconScale,g.HUD_EDIT_MODE_SETTING_MINIMAP_ICON_SCALE,50,200,10) end
info(enum.EditModeSystem.UnitFrame,enum.EditModeUnitFrameSetting.CastBarUnderneath,g.HUD_EDIT_MODE_SETTING_CAST_BAR_UNDERNEATH)
info(cast,ckeys.BarSize,g.HUD_EDIT_MODE_SETTING_CAST_BAR_SIZE,100,150,10)
info(cast,ckeys.LockToPlayerFrame,g.HUD_EDIT_MODE_SETTING_CAST_BAR_LOCK_TO_PLAYER_FRAME)
info(cast,ckeys.ShowCastTime,g.HUD_EDIT_MODE_SETTING_CAST_BAR_SHOW_CAST_TIME)
for _,axis in ipairs({"Width","Height"}) do
    info(chat,enum.EditModeChatFrameDisplayOnlySetting[axis],g["HUD_EDIT_MODE_SETTING_CHAT_FRAME_"..axis:upper()],
        axis=="Width" and 250 or 120,800,1,axis)
end
-- EditModeSettingDisplayInfo.lua stores meter slider values as offsets.
if not era and enum.EditModeDamageMeterSetting then
    local id,key=enum.EditModeSystem.DamageMeter,enum.EditModeDamageMeterSetting
    local function meterInfo(name,label,min,max,step)
        local row=info(id,key[name],g["HUD_EDIT_MODE_SETTING_DAMAGE_METER_"..label],min,max,step)
        if min then
            function row:ConvertValue(value,show)
                if show then return self:ClampValue(value*self.stepSize+self.minValue) end
                return (value-self.minValue)/self.stepSize
            end
        end
        return row
    end
    local function choice(name,label,values)
        local row=meterInfo(name,label)
        row.type=enum.EditModeSettingDisplayType.Dropdown
        row.options={}
        for i,value in ipairs(values) do
            row.options[i]={value=enum["DamageMeter"..name][value],
                text=g["HUD_EDIT_MODE_SETTING_DAMAGE_METER_"..label.."_"..value:upper()]}
        end
    end
    choice("Style","STYLE",{"Default","Bordered","Thin"})
    choice("Numbers","NUMBERS",{"Minimal","Compact","Complete"})
    meterInfo("FrameWidth","FRAME_WIDTH",200,600,1)
    meterInfo("FrameHeight","FRAME_HEIGHT",120,400,1)
    meterInfo("BarHeight","BAR_HEIGHT",15,40,1)
    meterInfo("Padding","PADDING",2,10,1)
    meterInfo("Transparency","TRANSPARENCY",50,100,1)
    meterInfo("BackgroundTransparency","BACKGROUND",0,100,1)
    meterInfo("TextSize","TEXT_SIZE",50,150,10)
    choice("Visibility","VISIBILITY",{"Always","InCombat","Hidden","InGroup"})
    meterInfo("ShowSpecIcon","SHOW_SPEC_ICON")
    meterInfo("ShowClassColor","SHOW_CLASS_COLOR")
end
local mirrors=display.mirroredSettingsMap
local unit,player,under=enum.EditModeSystem.UnitFrame,enum.EditModeUnitFrameSystemIndices.Player,enum.EditModeUnitFrameSetting.CastBarUnderneath
mirrors[cast]={[ckeys.LockToPlayerFrame]={{system=unit,systemIndex=player,setting=under}}}
mirrors[unit]={[player]={[under]={{system=cast,setting=ckeys.LockToPlayerFrame}}}}
install("EditModeSettingDisplayInfoManager",{
    GetSystemSettingDisplayInfo=function(self,system) return self.systemSettingDisplayInfo[system] end,
    GetSystemSettingDisplayInfoMap=function(self,system) return self.displayInfoMap[system] end,
    GetMirroredSettings=function(self,system,index,setting)
        local map=self.mirroredSettingsMap[system]
        if map and index then map=map[index] end
        return map and map[setting]
    end,
})
local util={}
function util:GetSettingMapFromSettings(settings,map)
    local result={}
    for _,row in ipairs(settings) do
        local item={value=row.value}
        result[row.setting]=item
        if map and map[row.setting] then item.displayValue=map[row.setting]:ConvertValueForDisplay(row.value) end
    end
    return result
end
function util:IsRightAnchoredActionBar(frame) return frame==g.MultiBarRight or frame==g.MultiBarLeft end
function util.GetBottomActionBars()
    local active=manager:GetActiveLayoutInfo()
    if active and active.interfaceStyle==enum.InputDeviceInterfaceType.Gamepad then return {} end
    return {g.MainActionBar,g.SecondaryStatusTrackingBarContainer,g.MainStatusTrackingBarContainer,g.MultiBarBottomRight,
        g.MultiBarBottomLeft,g.StanceBar,g.PetActionBar,g.PossessActionBar,g.MainMenuBarVehicleLeaveButton,g.MultiCastActionBarFrame}
end
function util:IsBottomAnchoredActionBar(frame)
    if era then
        return frame==g.MultiBarBottomRight or frame==g.MultiBarBottomLeft or frame==g.MainActionBar or frame==g.StanceBar
            or frame==g.PetActionBar or frame==g.PossessActionBar or frame==g.MainMenuBarVehicleLeaveButton
    end
    for _,bar in ipairs(self:GetBottomActionBars()) do if frame==bar then return true end end
    return false
end
function util.CreateLinePool(owner,template)
    return g.CreateObjectPool(function() return owner:CreateLine(nil,nil,template) end,
        function(_,line) line:Hide(); line:ClearAllPoints() end)
end
if not era then
    function util.GetCenterManagedSystems() return {g.MainActionBar,g.MicroMenu,g.BagsBar} end
    function util:IsCenterManagedFrame(frame)
        for _,bar in ipairs(self:GetCenterManagedSystems()) do if bar==frame then return true end end
        return false
    end
    function util:CalculateCenterManagedSystemWidth()
        local width=0
        for _,bar in ipairs(self:GetCenterManagedSystems()) do width=width+bar:GetWidth() end
        return width
    end
end
install("EditModeUtil",util)

-- EditModeManager.lua. Bind the manager methods that system frames call to
-- the captured singleton, whose XML mixin methods are otherwise placeholders.
local mgr={}
function mgr:RegisterSystemFrame(frame) table.insert(self.registeredSystemFrames,frame) end
function mgr:GetRegisteredSystemFrame(system,index)
    for _,frame in ipairs(self.registeredSystemFrames) do
        if frame.system==system and frame.systemIndex==index then return frame end
    end
end
function mgr:GetActiveLayoutInfo() return self.overrideLayoutInfo or self.layoutInfo and self.layoutInfo.layouts[self.layoutInfo.activeLayout] end
function mgr:GetActiveLayoutSystemInfo(system,index)
    local layout=self:GetActiveLayoutInfo()
    if layout then
        for _,row in ipairs(layout.systems) do if row.system==system and row.systemIndex==index then return row end end
    end
end
function mgr:SetHasActiveChanges(changes)
    self.hasActiveChanges=not not changes
    self.SaveChangesButton:SetEnabled(changes)
    self.RevertAllChangesButton:SetEnabled(changes)
end
function mgr:OnSystemSettingChange(frame,setting,value)
    if self:GetActiveLayoutSystemInfo(frame.system,frame.systemIndex) then frame:UpdateSystemSettingValue(setting,value) end
end
function mgr:MirrorSetting(system,index,setting,value)
    local targets=display:GetMirroredSettings(system,index,setting)
    if not targets then return end
    for _,target in ipairs(targets) do
        local frame=self:GetRegisteredSystemFrame(target.system,target.systemIndex)
        if frame then frame:UpdateSystemSettingValue(setting,value) end
    end
end
for _,key in ipairs({"GetSettingValue","GetSettingValueBool","DoesSettingValueEqual","DoesSettingDisplayValueEqual"}) do
    mgr[key]=function(self,system,index,setting,raw)
        local frame=self:GetRegisteredSystemFrame(system,index)
        if frame then return frame[key](frame,setting,raw) end
    end
end
function mgr:IsEditModeLocked() return self.editModeLockState~=nil end
function mgr:SelectSystem(frame)
    if self:IsEditModeLocked() then return end
    for _,other in ipairs(self.registeredSystemFrames) do
        if other==frame then other:SelectSystem()
        elseif other.isHighlighted then other:HighlightSystem() end
    end
end
function mgr:ClearSelectedSystem()
    for _,frame in ipairs(self.registeredSystemFrames) do if frame.isHighlighted then frame:HighlightSystem() end end
    dialog:Hide()
end
function mgr:IsSnapEnabled() return self.snapEnabled end
function mgr:SetSnapPreviewFrame(frame) self.snapPreviewFrame=frame end
function mgr:HideSnapPreviewLines()
    if self.magnetismPreviewLinePool then self.magnetismPreviewLinePool:ReleaseAll() end
end
function mgr:ClearSnapPreviewFrame() self.snapPreviewFrame=nil; self:HideSnapPreviewLines() end
function mgr:OnEditModeSystemAnchorChanged() self.editModeSystemAnchorDirty=true end
function mgr:InvokeOnAnyEditModeSystemAnchorChanged(force)
    if not force and not self.editModeSystemAnchorDirty then return end
    for _,frame in ipairs(self.registeredSystemFrames) do frame:OnAnyEditModeSystemAnchorChanged() end
    self.editModeSystemAnchorDirty=nil
end
function mgr:UpdateActionBarLayout(frame)
    if g.EditModeUtil:IsBottomAnchoredActionBar(frame) then self:UpdateBottomActionBarPositions()
    elseif g.EditModeUtil:IsRightAnchoredActionBar(frame) or frame==g.MinimapCluster then self:UpdateRightActionBarPositions() end
end
local function reposition()
    if era then g.UIParent_ManageFramePositions() else g.ManageFramePositions() end
end
function mgr:UpdateSystemAnchorInfo(frame)
    local data=self:GetActiveLayoutSystemInfo(frame.system,frame.systemIndex)
    if not data then return false end
    local changed=false
    for i=1,2 do
        local a=data[i==1 and "anchorInfo" or "anchorInfo2"]
        local p,relative,rp,x,y=frame:GetPoint(i)
        if not relative and i==1 then
            relative=g.UIParent
            local top=frame:GetTop()
            frame:SetPoint(p,relative,rp,x,y)
            y=y+top-frame:GetTop()
            frame:SetPoint(p,relative,rp,x,y)
        end
        if a and p then
            local name=relative and relative:GetName() or "UIParent"
            x,y=x*frame:GetScale(),y*frame:GetScale()
            if a.point~=p or a.relativeTo~=name or a.relativePoint~=rp
                or not g.ApproximatelyEqual(a.offsetX,x,.1) or not g.ApproximatelyEqual(a.offsetY,y,.1) then
                a.point,a.relativeTo,a.relativePoint,a.offsetX,a.offsetY=p,name,rp,x,y
                changed=true
            end
        elseif a or p then changed=true end
    end
    if changed then data.isInDefaultPosition=false end
    return changed
end
function mgr:OnSystemPositionChange(frame)
    if self:UpdateSystemAnchorInfo(frame) then
        frame:SetHasActiveChanges(true)
        self:UpdateActionBarLayout(frame)
        if frame.isBottomManagedFrame or frame.isRightManagedFrame then reposition() end
        dialog:UpdateDialog(frame)
    end
    self:OnEditModeSystemAnchorChanged()
end
local presets,types,account=g.EditModePresetLayoutManager,enum.EditModeLayoutType,enum.EditModeAccountSetting
if era then manager.modernSystemMap,manager.modernSystems=presets:GetModernSystemMap(),presets:GetModernSystems() end
local limit=g.Constants.EditModeConsts.EditModeMaxLayoutsPerType
function mgr:IsInitialized() return self.layoutInfo~=nil end
function mgr:IsEditModeActive() return self.editModeActive end
function mgr:OnDragStart() self:StartMoving() end
function mgr:OnDragStop() self:StopMovingOrSizing() end
function mgr:SetEditModeLockState(state) self.editModeLockState=state end
function mgr:IsEditModeInLockState(state) return self.editModeLockState==state end
function mgr:ClearEditModeLockState() self.editModeLockState=nil end
function mgr:BlockEnteringEditMode(frame) self.FramesBlockingEditMode[frame]=true end
function mgr:UnblockEnteringEditMode(frame) self.FramesBlockingEditMode[frame]=nil end
function mgr:CanEnterEditMode()
    return not g.C_GameRules.IsGameRuleActive(enum.GameRule.EditModeDisabled) and not g.C_PlayerInfo.IsPlayerNPERestricted()
        and self:HasAccountSettings() and next(self.FramesBlockingEditMode)==nil
end
function mgr:CreateEnterEditModeMenuButton(description,text)
    local button=description:CreateButton(text,function() g.ShowUIPanel(self) end)
    button:SetEnabled(self:CanEnterEditMode())
    return button
end
function mgr:CheckHideAndLockEditMode(state)
    if self:IsEditModeActive() then
        self:ClearSelectedSystem()
        self:SetEditModeLockState(state or "hideSelections")
        g.HideUIPanel(self)
    end
end
function mgr:ShowIfActive()
    if not self:IsEditModeActive() then return false end
    g.ShowUIPanel(self)
    return true
end
function mgr:HasAccountSettings() return self.accountSettings~=nil end
function mgr:UpdateAccountSettingMap() self.accountSettingMap=g.EditModeUtil:GetSettingMapFromSettings(self.accountSettings) end
function mgr:GetAccountSettingValue(setting) return self.accountSettingMap[setting].value end
function mgr:GetAccountSettingValueBool(setting) return self:GetAccountSettingValue(setting)==1 end
function mgr:OnAccountSettingChanged(setting,value)
    if type(value)=="boolean" then value=value and 1 or 0 end
    for _,row in pairs(self.accountSettings) do
        if row.setting==setting then
            if row.value~=value then
                row.value=value
                self:UpdateAccountSettingMap()
                g.C_EditMode.SetAccountSetting(setting,value)
            end
            return
        end
    end
end
function mgr:SetGridShown(show,user)
    self.Grid:SetShown(show)
    self.GridSpacingSlider:SetEnabled(show)
    if user then self:OnAccountSettingChanged(account.ShowGrid,show)
    else self.ShowGridCheckButton:SetControlChecked(show) end
end
function mgr:SetGridSpacing(spacing,user)
    self.Grid:SetGridSpacing(spacing)
    self.GridSpacingSlider:SetupSlider(spacing)
    if user then self:OnAccountSettingChanged(account.GridSpacing,spacing) end
end
function mgr:SetEnableSnap(enable,user)
    self.snapEnabled=enable
    if not enable then self:HideSnapPreviewLines() end
    if user then self:OnAccountSettingChanged(account.EnableSnap,enable)
    else self.EnableSnapCheckButton:SetControlChecked(enable) end
end
function mgr:ShouldShowSnapPreviewLines() return self:IsSnapEnabled() and self.snapPreviewFrame end
function mgr:SetEnableAdvancedOptions(enable,user)
    self.advancedOptionsEnabled=enable
    self.AccountSettings:LayoutSettings()
    if user then self:OnAccountSettingChanged(account.EnableAdvancedOptions,enable)
    else self.EnableAdvancedOptionsCheckButton:SetControlChecked(enable) end
end
function mgr:AreAdvancedOptionsEnabled() return self.advancedOptionsEnabled end

local unit,idx,keys=enum.EditModeSystem.UnitFrame,enum.EditModeUnitFrameSystemIndices,enum.EditModeUnitFrameSetting
function mgr:UpdateRaidContainerFlow()
    local mode=self:GetSettingValue(unit,idx.Raid,keys.RaidGroupDisplayType)
    local group=enum.RaidGroupDisplayType
    local vertical=mode==group.SeparateGroupsVertical or mode==group.CombineGroupsVertical
    local box=g.CompactRaidFrameContainer
    local limit
    if mode==group.SeparateGroupsVertical or mode==group.SeparateGroupsHorizontal then
        box:ApplyToFrames("group",g.CompactRaidGroup_UpdateBorder)
        limit=5
    else limit=self:GetSettingValue(unit,idx.Raid,keys.RowSize) end
    g.FlowContainer_SetOrientation(box,vertical and "vertical" or "horizontal")
    g.FlowContainer_SetMaxPerLine(box,limit)
    box:TryUpdate()
end
function mgr:ArePartyFramesForcedShown() return self:IsEditModeActive() and self:GetAccountSettingValueBool(account.ShowPartyFrames) end
function mgr:AreRaidFramesForcedShown() return self:IsEditModeActive() and self:GetAccountSettingValueBool(account.ShowRaidFrames) end
function mgr:GetNumArenaFramesForcedShown()
    if not (self:IsEditModeActive() and self:GetAccountSettingValueBool(account.ShowArenaFrames)) then return 0 end
    return self:GetSettingValue(unit,idx.Arena,keys.ViewArenaSize)==enum.ViewArenaSize.Two and 2 or 3
end
function mgr:UseRaidStylePartyFrames()
    return not era and g.InputUtil.IsGamepadUIEnabled() or self:GetSettingValueBool(unit,idx.Party,keys.UseRaidStylePartyFrames)
end
function mgr:ShouldShowPartyFrameBackground() return self:GetSettingValueBool(unit,idx.Party,keys.ShowPartyFrameBackground) end
function mgr:GetNumRaidMembersForcedShown()
    if not self:AreRaidFramesForcedShown() then return 0 end
    local size=self:GetSettingValue(unit,idx.Raid,keys.ViewRaidSize)
    return size==enum.ViewRaidSize.Ten and 10 or size==enum.ViewRaidSize.TwentyFive and 25 or size==enum.ViewRaidSize.Forty and 40 or 0
end
function mgr:GetNumRaidGroupsForcedShown() return self:GetNumRaidMembersForcedShown()/5 end
function mgr:GetRaidFrameWidth(index,default) return math.max(default,self:GetSettingValue(unit,index,keys.FrameWidth) or default) end
function mgr:GetRaidFrameHeight(index,default) return math.max(default,self:GetSettingValue(unit,index,keys.FrameHeight) or default) end
function mgr:GetRaidFrameAuraOrganizationType(index)
    local value=self:GetSettingValue(unit,index,keys.AuraOrganizationType)
    return value and value>0 and value or enum.RaidAuraOrganizationType.Legacy
end
function mgr:GetRaidFrameIconScale(index,default,key)
    local size=self:GetSettingValue(unit,index,key)
    return size and size>0 and size/100 or default
end
function mgr:ShouldRaidFrameUseHorizontalRaidGroups(index)
    if index==idx.Party then return self:GetSettingValueBool(unit,index,keys.UseHorizontalGroups) end
    if index==idx.Raid then return self:DoesSettingValueEqual(unit,index,keys.RaidGroupDisplayType,enum.RaidGroupDisplayType.SeparateGroupsHorizontal) end
    return false
end
function mgr:ShouldRaidFrameDisplayBorder(index) return self:GetSettingValueBool(unit,index,keys.DisplayBorder) end
function mgr:ShouldRaidFrameShowSeparateGroups()
    local mode=self:GetSettingValue(unit,idx.Raid,keys.RaidGroupDisplayType)
    return mode==enum.RaidGroupDisplayType.SeparateGroupsVertical or mode==enum.RaidGroupDisplayType.SeparateGroupsHorizontal
end

function mgr:GetLayouts() return self.layoutInfo.layouts end
function mgr:IsCharacterSpecificLayout(layout) return layout.layoutType==types.Character end
function mgr:GetLayoutName(layout) return layout.layoutName end
function mgr:IsLayoutSelected(index) return self.layoutInfo.activeLayout==index end
function mgr:IsActiveLayoutPreset()
    local active=self:GetActiveLayoutInfo()
    return active and active.layoutType==types.Preset
end
function mgr:CreateLayoutTbls()
    local rows,character={},false
    self.highestLayoutIndexByType={}
    for index,layout in ipairs(self.layoutInfo.layouts) do
        rows[index]={index=index,layoutInfo=layout}
        self.highestLayoutIndexByType[layout.layoutType]=index
        if layout.layoutType==types.Character then character=true end
    end
    table.sort(rows,function(a,b)
        local x,y=a.layoutInfo.layoutType,b.layoutInfo.layoutType
        return x>y or x==y and a.index<b.index
    end)
    return rows,character
end
function mgr:UpdateLayoutCounts(saved)
    self.numLayouts={[types.Account]=0,[types.Character]=0}
    for _,layout in ipairs(saved) do self.numLayouts[layout.layoutType]=self.numLayouts[layout.layoutType]+1 end
end
function mgr:AreLayoutsOfTypeMaxed(kind) return self.numLayouts[kind]>=limit end
function mgr:AreLayoutsFullyMaxed() return self:AreLayoutsOfTypeMaxed(types.Account) and self:AreLayoutsOfTypeMaxed(types.Character) end
function mgr:GetMaxLayoutsErrorText() return g.HUD_EDIT_MODE_ERROR_MAX_LAYOUTS:format(limit,limit) end
function mgr:ValidateLayoutNameFromDialog(d)
    local name=d:GetEditBoxText()
    for _,layout in ipairs(self:GetLayouts()) do
        if self:GetLayoutName(layout)==name then return false,g.HUD_EDIT_MODE_ERROR_DUPLICATE_NAME end
    end
    if not g.UserInputNonEmpty(name) or not g.C_EditMode.IsValidLayoutName(name) then return false,g.HUD_EDIT_MODE_ERROR_ENTER_NAME end
    return true
end
function mgr:CanRenameLayoutFromDialog(d) return self:ValidateLayoutNameFromDialog(d) end
function mgr:CanCreateNewLayoutFromDialog(d)
    if self:AreLayoutsFullyMaxed() then return false,self:GetMaxLayoutsErrorText() end
    local kind=d:GetDesiredLayoutType()
    if self:AreLayoutsOfTypeMaxed(kind) then
        local errorText=kind==types.Character and g.HUD_EDIT_MODE_ERROR_MAX_CHAR_LAYOUTS or g.HUD_EDIT_MODE_ERROR_MAX_ACCOUNT_LAYOUTS
        return false,errorText:format(limit)
    end
    return self:ValidateLayoutNameFromDialog(d)
end

-- Era uses the modern map captured on load. Forever passes a map per input style.
function mgr:RemoveOldSystemsAndSettings(map,layout)
    if era then layout,map=map,self.modernSystemMap or presets:GetModernSystemMap() end
    local changed,systems=false,{}
    for _,row in ipairs(layout.systems) do
        local match=map[row.system]
        if match and row.systemIndex then match=match[row.systemIndex] end
        if match then
            local keep={}
            for _,setting in ipairs(row.settings) do
                if match.settings[setting.setting] then keep[#keep+1]=setting end
            end
            if #keep<#row.settings then row.settings,changed=keep,true end
            systems[#systems+1]=row
        else changed=true end
    end
    if changed then layout.systems=systems end
    return changed
end
function mgr:AddNewSystemsAndSettings(defaults,layout)
    if era then layout,defaults=defaults,self.modernSystems or presets:GetModernSystems() end
    local changed,existing=false,{}
    for _,row in ipairs(layout.systems) do
        existing[row.system]=existing[row.system] or {}
        existing[row.system][row.systemIndex or false]=row.settings
    end
    for _,row in ipairs(defaults) do
        local settings=existing[row.system] and existing[row.system][row.systemIndex or false]
        if settings then
            local map=g.EditModeUtil:GetSettingMapFromSettings(settings)
            for _,setting in ipairs(row.settings) do
                if not map[setting.setting] then
                    settings[#settings+1]=g.CopyTable(setting)
                    changed=true
                end
            end
        else
            layout.systems[#layout.systems+1]=g.CopyTable(row)
            changed=true
        end
    end
    return changed
end
function mgr:ReconcileWith(layout,map,systems)
    local removed=self:RemoveOldSystemsAndSettings(map,layout)
    return self:AddNewSystemsAndSettings(systems,layout) or removed
end
function mgr:ReconcileWithModern(layout)
    if era then
        local removed=self:RemoveOldSystemsAndSettings(layout)
        return self:AddNewSystemsAndSettings(layout) or removed
    end
    return self:ReconcileWith(layout,presets:GetModernSystemMap(),presets:GetModernSystems())
end
function mgr:ReconcileWithGamepad(layout)
    return self:ReconcileWith(layout,presets:GetGamepadSystemMap(),presets:GetGamepadSystems())
end
mgr[era and "ReconcileLayoutsWithModern" or "ReconcileLayouts"]=function(self)
    local changed=false
    for _,layout in ipairs(self.layoutInfo.layouts) do
        if not era and layout.interfaceStyle==enum.InputDeviceInterfaceType.Gamepad then
            changed=self:ReconcileWithGamepad(layout) or changed
        else changed=self:ReconcileWithModern(layout) or changed end
    end
    if changed then g.C_EditMode.SaveLayouts(self.layoutInfo) end
end
function mgr:GetBestLayoutIndex(layout)
    if layout.layoutIndex then return layout.layoutIndex end
    if era then return g.Constants.EditModeLayoutConsts.EditModeDefaultLayout end
    return g.C_EditMode.GetEditModeDefaultLayout()
end
function mgr:GetDefaultAnchor(frame)
    local layout=self:GetActiveLayoutInfo()
    if layout.layoutType==types.Override then
        return presets:GetOverrideLayoutSystemAnchorInfo(self:GetBestLayoutIndex(layout),frame.system,frame.systemIndex)
    end
    return presets:GetPresetLayoutSystemAnchorInfo(self:GetBestLayoutIndex({}),frame.system,frame.systemIndex)
end
function mgr:SetToLayoutAnchor(frame,dx,dy)
    local layout=self:GetActiveLayoutInfo()
    local anchor
    if layout.layoutType==types.Preset then anchor=presets:GetPresetLayoutSystemAnchorInfo(layout.layoutIndex,frame.system,frame.systemIndex)
    else anchor=manager:GetDefaultAnchor(frame) end
    frame:SetPoint(anchor.point,anchor.relativeTo,anchor.relativePoint,anchor.offsetX+(dx or 0),anchor.offsetY+(dy or 0))
end
function mgr:InitSystemAnchors()
    for _,frame in ipairs(self.registeredSystemFrames) do
        if not ((frame.isBottomManagedFrame or frame.isRightManagedFrame) and frame:IsInDefaultPosition()) then
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT",g.UIParent,"TOPLEFT",0,0)
        end
    end
end
function mgr:UpdateSystem(frame,force)
    local info=self:GetActiveLayoutSystemInfo(frame.system,frame.systemIndex)
    if info then
        if force then frame:MarkAllSettingsDirty() end
        frame:UpdateSystem(info)
    end
end
function mgr:UpdateSystems()
    for _,frame in ipairs(self.registeredSystemFrames) do self:UpdateSystem(frame) end
end
function mgr:UpdateLayoutInfo(info,reconcile)
    self.layoutApplyInProgress=true
    self.layoutInfo=info
    if reconcile then
        if era then self:ReconcileLayoutsWithModern() else self:ReconcileLayouts() end
    end
    local saved=info.layouts
    info.layouts=presets:GetCopyOfPresetLayouts()
    for _,layout in ipairs(saved) do info.layouts[#info.layouts+1]=layout end
    self:UpdateLayoutCounts(saved)
    self:InitSystemAnchors()
    self:UpdateSystems()
    self:ClearActiveChangesFlags()
    if self:IsShown() then self:UpdateDropdownOptions() end
    self.layoutApplyInProgress=false
    self:UpdateActionBarPositions()
    self:InvokeOnAnyEditModeSystemAnchorChanged(true)
end
function mgr:SetOverrideLayout(index)
    local overrides=presets:GetCopyOfOverrideLayouts()
    self.overrideLayoutInfo=overrides and overrides[index] or nil
    if self.overrideLayoutInfo then self:UpdateLayoutInfo(g.C_EditMode.GetLayouts()) end
end
function mgr:ClearOverrideLayout()
    self.overrideLayoutInfo=nil
    self:UpdateLayoutInfo(g.C_EditMode.GetLayouts())
end
function mgr:UpdateActionBarPositions()
    self:UpdateBottomActionBarPositions()
    self:UpdateRightActionBarPositions()
end
function mgr:HasActiveChanges() return self.hasActiveChanges end
function mgr:CheckForSystemActiveChanges()
    for _,frame in ipairs(self.registeredSystemFrames) do
        if frame:HasActiveChanges() then self:SetHasActiveChanges(true); return end
    end
    self:SetHasActiveChanges(false)
end
function mgr:ClearActiveChangesFlags()
    for _,frame in ipairs(self.registeredSystemFrames) do frame:SetHasActiveChanges(false) end
    self:SetHasActiveChanges(false)
end
function mgr:RevertSystemChanges(frame)
    local layout=self:GetActiveLayoutInfo()
    if not layout then return end
    for i,row in ipairs(layout.systems) do
        if frame.system==row.system and frame.systemIndex==row.systemIndex then
            layout.systems[i]=frame.savedSystemInfo
            frame:BreakSnappedFrames()
            frame:UpdateSystem(frame.savedSystemInfo)
            self:CheckForSystemActiveChanges()
            return
        end
    end
end
function mgr:PrepareSystemsForSave()
    for _,frame in ipairs(self.registeredSystemFrames) do frame:PrepareForSave() end
end
function mgr:SaveLayouts()
    self:PrepareSystemsForSave()
    g.C_EditMode.SaveLayouts(self.layoutInfo)
    self:ClearActiveChangesFlags()
    g.EventRegistry:TriggerEvent("EditMode.SavedLayouts")
end
function mgr:SaveLayoutChanges()
    if self:IsActiveLayoutPreset() then self:ShowNewLayoutDialog() else self:SaveLayouts() end
end
function mgr:RevertAllChanges()
    self:ClearSelectedSystem()
    self:UpdateLayoutInfo(g.C_EditMode.GetLayouts())
    reposition()
end
function mgr:ShowSystemSelections()
    for _,frame in ipairs(self.registeredSystemFrames) do frame:OnEditModeEnter() end
end
function mgr:HideSystemSelections()
    for _,frame in ipairs(self.registeredSystemFrames) do frame:OnEditModeExit() end
end
function mgr:EnterEditMode()
    self.editModeActive=true
    g.C_UnitAuras.SwitchAuraDataProvider()
    self:ClearActiveChangesFlags()
    self:UpdateDropdownOptions()
    self:ShowSystemSelections()
    self.AccountSettings:OnEditModeEnter()
    g.EventRegistry:TriggerEvent("EditMode.Enter")
end
function mgr:ExitEditMode()
    self.editModeActive=false
    g.C_UnitAuras.ResetAuraDataProvider()
    self:RevertAllChanges()
    self:HideSystemSelections()
    self.AccountSettings:OnEditModeExit()
    self:InvokeOnAnyEditModeSystemAnchorChanged(true)
    g.C_EditMode.OnEditModeExit()
    g.EventRegistry:TriggerEvent("EditMode.Exit")
    g.PlaySound(g.SOUNDKIT.IG_MAINMENU_QUIT)
end
function mgr:OnShow()
    if not self:IsEditModeLocked() then self:EnterEditMode()
    elseif self:IsEditModeInLockState("hideSelections") then self:ShowSystemSelections(); self.AccountSettings:OnEditModeEnter() end
    self:ClearEditModeLockState()
    self:Layout()
end
function mgr:OnHide()
    if not self:IsEditModeLocked() then self:ExitEditMode()
    elseif self:IsEditModeInLockState("hideSelections") then self:HideSystemSelections(); self.AccountSettings:OnEditModeExit() end
end
function mgr:NotifyChatOfLayoutChange()
    local info=g.ChatTypeInfo.SYSTEM
    g.DEFAULT_CHAT_FRAME:AddMessage(g.HUD_EDIT_MODE_LAYOUT_APPLIED:format(self:GetActiveLayoutInfo().layoutName),info.r,info.g,info.b,info.id)
end
function mgr:SelectLayout(index)
    if index~=self.layoutInfo.activeLayout then
        self:ClearSelectedSystem()
        g.C_EditMode.SetActiveLayout(index)
        self:NotifyChatOfLayoutChange()
    end
end
function mgr:DeleteLayout(index)
    local layout=self.layoutInfo.layouts[index]
    if layout and layout.layoutType~=types.Preset then
        table.remove(self.layoutInfo.layouts,index)
        self:SaveLayouts()
        g.C_EditMode.OnLayoutDeleted(index)
    end
end
function mgr:DeleteAllLayouts()
    for i=#self.layoutInfo.layouts,1,-1 do self:DeleteLayout(i) end
    self:UpdateDropdownOptions()
end
function mgr:RenameLayout(index,name)
    if name=="" or not g.C_EditMode.IsValidLayoutName(name) then return end
    local layout=self.layoutInfo.layouts[index]
    if layout and layout.layoutType~=types.Preset then
        layout.layoutName=name
        self:SaveLayouts()
        self:UpdateDropdownOptions()
    end
end
function mgr:MakeNewLayout(layout,kind,name,imported)
    if not layout or not name or name=="" or not g.C_EditMode.IsValidLayoutName(name) then return end
    self:RevertAllChanges()
    layout.layoutType,layout.layoutName=kind,name
    local last=self.highestLayoutIndexByType[kind]
    if not last and kind==types.Character then last=self.highestLayoutIndexByType[types.Account] end
    local index=(last or enum.EditModePresetLayoutsMeta.NumValues)+1
    local activate=not g.EditModeUnsavedChangesDialog:HasPendingSelectedLayout()
    table.insert(self.layoutInfo.layouts,index,layout)
    self:SaveLayouts()
    g.C_EditMode.OnLayoutAdded(index,activate,imported)
end
function mgr:ImportLayout(layout,kind,name) self:MakeNewLayout(layout,kind,name,true) end
function mgr:CreateNewLayoutFromDialog(d) self:MakeNewLayout(g.CopyTable(d:GetLayoutInfo()),d:GetDesiredLayoutType(),d:GetEditBoxText(),false) end
function mgr:RenameLayoutFromDialog(d) self:RenameLayout(d:GetLayoutIndex(),d:GetEditBoxText()) end
function mgr:DeleteLayoutFromDialog(d) self:DeleteLayout(d:GetLayoutIndex()) end
function mgr:ImportLayoutFromDialog(d) self:ImportLayout(d:GetLayoutInfo(),d:GetDesiredLayoutType(),d:GetEditBoxText()) end
function mgr:CanImportFromDialog(d)
    local valid,reason=self:CanCreateNewLayoutFromDialog(d)
    if not valid then return valid,reason end
    if not d:GetLayoutInfo() then return false,g.HUD_EDIT_MODE_ERROR_ENTER_IMPORT_STRING_AND_NAME end
    return true
end
function mgr:ShowNewLayoutDialog(layout)
    self:ClearSelectedSystem()
    g.EditModeLayoutDialog:ShowNewLayoutDialog(layout or self:GetActiveLayoutInfo())
end
function mgr:ShowImportLayoutDialog()
    self:ClearSelectedSystem()
    g.EditModeImportLayoutDialog:ShowImportLayoutDialog()
end
function mgr:ShowRenameLayoutDialog(index,layout)
    self:ClearSelectedSystem()
    g.EditModeLayoutDialog:ShowRenameLayoutDialog(index,layout)
end
function mgr:ShowDeleteLayoutDialog(index,layout)
    self:ClearSelectedSystem()
    g.EditModeLayoutDialog:ShowDeleteLayoutDialog(index,layout)
end
function mgr:ShowRevertWarningDialog(index)
    self:ClearSelectedSystem()
    g.EditModeUnsavedChangesDialog:ShowDialog(index)
end
install("EditModeManagerFrameMixin",mgr,manager)

-- EditModeDialogs.lua. Control pools and refresh live in fake_editdialogs.
local dlg={}
function dlg:OnHide()
    if self.attachedToSystem then self.attachedToSystem:ClearDownKeys() end
    self.attachedToSystem=nil
end
function dlg:AttachToSystemFrame(frame)
    self.resetDialogAnchors=frame:ShouldResetSettingsDialogAnchors(self.attachedToSystem)
    self.attachedToSystem=frame
    self.Title:SetText(frame:GetSystemName())
    self:UpdateDialog(frame)
    self:Show()
end
function dlg:UpdateButtons(frame)
    if self.attachedToSystem==frame then self.Buttons.RevertChangesButton:SetEnabled(frame:HasActiveChanges()) end
end
install("EditModeSystemSettingsDialogMixin",dlg,dialog)
dialog:SetScript("OnHide",dialog.OnHide)
dialog:Hide()

local S={OnUpdateSystem=hook,OnAnyEditModeSystemAnchorChanged=hook}
function S:OnSystemLoad()
    if not self.system then return end
    self.SetScaleBase,self.SetScale=self.SetScale,self.SetScaleOverride
    self.SetPointBase,self.SetPoint=self.SetPoint,self.SetPointOverride
    self.ClearAllPointsBase,self.ClearAllPoints=self.ClearAllPoints,self.ClearAllPointsOverride
    self:SetupVisibilityFunctionOverrides()
    manager:RegisterSystemFrame(self)
    self:SetupSettingsDialogAnchor()
    self.snappedFrames,self.downKeys={},{}
    self.settingDisplayInfoMap=display:GetSystemSettingDisplayInfoMap(self.system)
    self.Selection:SetSystem(self)
end
function S:SetupVisibilityFunctionOverrides()
    self.SetShownBase,self.SetShown=self.SetShown,self.SetShownOverride
    self.HideBase,self.Hide=self.Hide,self.HideOverride
end
function S:OnSystemHide()
    if self.isSelected then manager:ClearSelectedSystem() end
    if self.isManagedFrame then (era and g.UIParentManagedFrameMixin or g.ManagedFrameMixin).OnHide(self) end
end
local arrows={UP={0,1},DOWN={0,-1},LEFT={-1,0},RIGHT={1,0}}
function S:ProcessMovementKey(key)
    if not self:CanBeMoved() then return end
    local step=self:IsShiftKeyDown() and 10 or 1
    local axis=arrows[key] or {0,0}
    if self.isManagedFrame and self:IsInDefaultPosition() then self:BreakFromFrameManager() end
    if self==g.PlayerCastingBarFrame then manager:OnSystemSettingChange(self,ckeys.LockToPlayerFrame,0) end
    self:ClearFrameSnap()
    self:StopMovingOrSizing()
    self:BreakFrameSnap(axis[1]*step,axis[2]*step)
end
function S:OnKeyDown(key)
    self.downKeys[key]=true
    if arrows[key] then self:ProcessMovementKey(key) end
end
function S:OnKeyUp(key) self.downKeys[key]=false end
function S:ClearDownKeys() self.downKeys={} end
function S:IsShiftKeyDown() return self.downKeys.LSHIFT or self.downKeys.RSHIFT end
function S:PrepareForSave()
    if self.breakSnappedFramesOnSave then self:BreakSnappedFrames() end
    if not self:IsInDefaultPosition() and (self.alwaysUseTopLeftAnchor or self.alwaysUseTopRightAnchor) then self:BreakFrameSnap() end
end
function S:SetScaleOverride(scale)
    local old=self:GetScale()
    self:SetScaleBase(scale)
    if old==scale then return end
    for i=1,self:GetNumPoints() do
        local p,r,rp,x,y=self:GetPoint(i)
        self:SetPoint(p,r,rp,x*old/scale,y*old/scale)
    end
    if self.isManagedFrame and self:IsInDefaultPosition() then
        reposition()
        local tracker=g.ObjectiveTrackerFrame
        if self.isRightManagedFrame and tracker and tracker:IsInDefaultPosition() then tracker:Update() end
    end
end
function S:SetPointOverride(point,relative,relativePoint,x,y)
    self:SetPointBase(point,relative,relativePoint,x,y)
    self:SetSnappedToFrame(relative)
    manager:OnEditModeSystemAnchorChanged()
end
function S:ClearAllPointsOverride() self:ClearAllPointsBase(); self:ClearFrameSnap() end
function S:HideOverride()
    if self:ShouldBreakSnappedFramesOnHide() then self:BreakSnappedFrames() end
    return self:HideBase()
end
function S:SetShownOverride(show) if show then return self:Show() else return self:Hide() end end
function S:UpdateClampOffsets()
    local s=self.Selection
    if not self:GetLeft() then self:SetClampRectInsets(0,0,0,0); return end
    self:SetClampRectInsets(s:GetLeft()-self:GetLeft(),s:GetRight()-self:GetRight(),s:GetTop()-self:GetTop(),s:GetBottom()-self:GetBottom())
end
function S:AnchorSelectionFrame() self:UpdateClampOffsets() end
function S:ShouldResetSettingsDialogAnchors(old) return not old or old.system~=self.system end
function S:SetupSettingsDialogAnchor() self.settingsDialogAnchor=g.AnchorUtil.CreateAnchor("BOTTOMRIGHT",g.UIParent,"BOTTOMRIGHT",-250,200) end
function S:GetSettingsDialogAnchor() return self.settingsDialogAnchor end
function S:SetHasActiveChanges(changes)
    self.hasActiveChanges=changes
    if changes then manager:SetHasActiveChanges(true) end
    dialog:UpdateButtons(self)
end
function S:HasActiveChanges() return self.hasActiveChanges end
function S:IsInitialized() return self.systemInfo~=nil end
function S:ConvertSettingDisplayValueToRawValue(key,value)
    local meta=self.settingDisplayInfoMap[key]
    if meta then return meta:ConvertValue(value) end
    return value
end
function S:UpdateSettingMap(mark)
    local old=self.settingMap
    self.settingMap=g.EditModeUtil:GetSettingMapFromSettings(self.systemInfo.settings,self.settingDisplayInfoMap)
    if mark then self:UpdateDirtySettings(old) end
end
function S:UpdateDirtySettings(old)
    self.dirtySettings={}
    for key,row in pairs(self.settingMap) do
        if not old or not old[key] or old[key].value~=row.value then self.dirtySettings[key]=true end
    end
end
function S:MarkAllSettingsDirty() self.settingMap=nil end
function S:IsSettingDirty(key) return self.dirtySettings[key] end
function S:ClearDirtySetting(key) self.dirtySettings[key]=nil end
function S:AnySettingsDirty() return next(self.dirtySettings)~=nil end
local function composite(s,key)
    local entry=s.settingDisplayInfoMap[key]
    if entry and entry.isCompositeNumberSetting then return entry end
end
function S:HasCompositeNumberSetting(key)
    local e=composite(self,key)
    if e then return self:HasSetting(e.compositeNumberHundredsSetting) and self:HasSetting(e.compositeNumberTensAndOnesSetting) end
end
function S:HasSetting(key)
    local has=self:HasCompositeNumberSetting(key)
    if has~=nil then return has end
    return self.settingMap and self.settingMap[key]~=nil
end
function S:GetCompositeNumberSettingValue(key,raw)
    local e=composite(self,key)
    if e then
        local hi=self:GetSettingValue(e.compositeNumberHundredsSetting,raw) or 0
        local lo=self:GetSettingValue(e.compositeNumberTensAndOnesSetting,raw) or 0
        return math.floor(hi*100+lo)
    end
end
function S:GetSettingValue(key,raw)
    if not self:IsInitialized() or not self:HasSetting(key) then return 0 end
    local n=self:GetCompositeNumberSettingValue(key,raw)
    if n~=nil then return n end
    local row=self.settingMap[key]
    return not raw and row.displayValue or row.value
end
function S:GetSettingValueBool(key,raw) return self:GetSettingValue(key,raw)==1 end
function S:DoesSettingValueEqual(key,value) return self:GetSettingValue(key,true)==value end
function S:DoesSettingDisplayValueEqual(key,value) return self:GetSettingValue(key,false)==value end
function S:UseSettingAltName() return false end
function S:UpdateDisplayInfoOptions(info) return info end
function S:ShouldShowSetting(key) return self:HasSetting(key) end
function S:TrySetCompositeNumberSettingValue(key,value)
    local e=composite(self,key)
    if not e then return false end
    if self:GetSettingValue(key,true)~=self:ConvertSettingDisplayValueToRawValue(key,value) then
        manager:OnSystemSettingChange(self,e.compositeNumberHundredsSetting,math.floor(value/100))
        manager:OnSystemSettingChange(self,e.compositeNumberTensAndOnesSetting,math.floor(value%100))
    end
    return true
end
function S:UpdateSystemSettingValue(key,value)
    if not self:IsInitialized() or self:TrySetCompositeNumberSettingValue(key,value) then return end
    for _,row in pairs(self.systemInfo.settings) do
        if row.setting==key then
            local raw=self:ConvertSettingDisplayValueToRawValue(key,value)
            if raw~=row.value then row.value=raw; self:UpdateSystemSetting(key) end
            return
        end
    end
end
function S:AreAllSystemSettingsDefault()
    local defaults=g.EditModePresetLayoutManager:GetAllDefaultSettingsForSystem(self.system,self.systemIndex)
    for key,value in pairs(defaults) do if value~=self:GetSettingValue(key,true) then return false end end
    return true
end
function S:IsSystemSettingDefault(key)
    local value=g.EditModePresetLayoutManager:GetDefaultSettingForSystem(self.system,self.systemIndex,key)
    return value~=nil and value==self:GetSettingValue(key,true)
end
function S:ResetToDefaultPosition()
    local info=self.systemInfo
    info.anchorInfo=g.EditModePresetLayoutManager:GetDefaultSystemAnchorInfo(self.system,self.systemIndex)
    info.anchorInfo2,info.isInDefaultPosition=nil,true
    self:BreakSnappedFrames()
    self:ApplySystemAnchor()
    dialog:UpdateDialog(self)
    self:SetHasActiveChanges(true)
end
function S:GetManagedFrameContainer()
    if not self.isManagedFrame then return nil end
    if self.isBottomManagedFrame then
        if era then return g.UIParentBottomManagedFrameContainer end
        return g.GetBottomManagedFrameContainer()
    elseif self.isRightManagedFrame then
        if era then return g.UIParentRightManagedFrameContainer end
        return g.GetRightManagedFrameContainer()
    end
    if era then return g.PlayerFrameBottomManagedFramesContainer end
    return g.GetPlayerBottomManagedFrameContainer()
end
function S:BreakFromFrameManager()
    local container=self:GetManagedFrameContainer()
    if not container then return end
    self.ignoreFramePositionManager=true
    container:RemoveManagedFrame(self)
    self:SetParent(g.UIParent)
    if self.isPlayerFrameBottomManagedFrame then self:UpdateSystemSettingFrameSize() end
end
function S:ApplySystemAnchor()
    local container=self:GetManagedFrameContainer()
    if container then
        if self:IsInDefaultPosition() then
            self.ignoreFramePositionManager=nil
            container:AddManagedFrame(self)
            if self.isPlayerFrameBottomManagedFrame then self:UpdateSystemSettingFrameSize() end
            return
        end
        self:BreakFromFrameManager()
    end
    self:ClearAllPoints()
    if self:IsInDefaultPosition() and (g.EditModeUtil:IsRightAnchoredActionBar(self) or g.EditModeUtil:IsBottomAnchoredActionBar(self)) then
        self:SetPoint("TOPLEFT",g.UIParent,"TOPLEFT",0,0)
    else
        local scale=self:GetScale()
        for _,a in ipairs({self.systemInfo.anchorInfo,self.systemInfo.anchorInfo2}) do
            self:SetPoint(a.point,a.relativeTo,a.relativePoint,a.offsetX/scale,a.offsetY/scale)
        end
    end
    manager:UpdateActionBarLayout(self)
end
function S:UpdateSystem(info)
    self.savedSystemInfo=g.CopyTable(info)
    self:SetHasActiveChanges(false)
    self.systemInfo=info
    self:UpdateSettingMap(true)
    self:ApplySystemAnchor()
    self:AnchorSelectionFrame()
    dialog:UpdateDialog(self)
    local dirty=self:AnySettingsDirty()
    for _,row in ipairs(info.settings) do self:UpdateSystemSetting(row.setting,true) end
    self:OnUpdateSystem(dirty)
end
function S:UpdateSystemSetting(key,entire)
    if not entire then
        self.dirtySettings[key]=true
        self:SetHasActiveChanges(true)
        self:UpdateSettingMap()
        self:AnchorSelectionFrame()
        dialog:UpdateDialog(self)
    end
    if self:IsSettingDirty(key) then manager:MirrorSetting(self.system,self.systemIndex,key,self:GetSettingValue(key)) end
end
function S:AddExtraButtons(pool)
    local b=pool:Acquire()
    self.resetToDefaultPositionButton=b
    b.layoutIndex=3
    b:SetText(g.HUD_EDIT_MODE_RESET_POSITION)
    b:SetOnClickHandler(g.GenerateClosure(self.ResetToDefaultPosition,self))
    b:SetEnabled(not self:IsInDefaultPosition())
    b:Show()
    return true
end

function S:HasValidSelectionRect() return self.Selection:GetRect()~=nil end
function S:GetScaledSelectionSides()
    local l,b,w,h=self.Selection:GetRect()
    local k=self:GetScale()
    return l*k,(l+w)*k,b*k,(b+h)*k
end
function S:GetScaledSelectionCenter()
    local x,y=self.Selection:GetCenter()
    return x*self:GetScale(),y*self:GetScale()
end
function S:GetScaledCenter()
    local x,y=self:GetCenter()
    return x*self:GetScale(),y*self:GetScale()
end
function S:IsToTheLeftOfFrame(other)
    local _,right=self:GetScaledSelectionSides()
    return right<other:GetScaledSelectionSides()
end
function S:IsToTheRightOfFrame(other)
    local _,right=other:GetScaledSelectionSides()
    return self:GetScaledSelectionSides()>right
end
function S:IsAboveFrame(other)
    local _,_,bottom=self:GetScaledSelectionSides()
    return bottom>select(4,other:GetScaledSelectionSides())
end
function S:IsBelowFrame(other)
    local _,_,bottom=other:GetScaledSelectionSides()
    return select(4,self:GetScaledSelectionSides())<bottom
end
function S:IsVerticallyAlignedWithFrame(other)
    local _,_,b,t=self:GetScaledSelectionSides()
    local _,_,low,high=other:GetScaledSelectionSides()
    return t>=low and b<=high
end
function S:IsHorizontallyAlignedWithFrame(other)
    local l,r=self:GetScaledSelectionSides()
    local left,right=other:GetScaledSelectionSides()
    return r>=left and l<=right
end
function S:GetLeftOffset() return select(4,self.Selection:GetPoint(1))-2 end
function S:GetRightOffset() return select(4,self.Selection:GetPoint(2))+2 end
function S:GetTopOffset() return select(5,self.Selection:GetPoint(1))+2 end
function S:GetBottomOffset() return select(5,self.Selection:GetPoint(2))-2 end
function S:GetSelectionOffset(point,y)
    local delta
    if point=="TOP" or y and (point=="TOPLEFT" or point=="TOPRIGHT") then delta=self:GetTopOffset()
    elseif point=="BOTTOM" or y and (point=="BOTTOMLEFT" or point=="BOTTOMRIGHT") then delta=self:GetBottomOffset()
    elseif point=="LEFT" or point=="TOPLEFT" or point=="BOTTOMLEFT" then delta=self:GetLeftOffset()
    elseif point=="RIGHT" or point=="TOPRIGHT" or point=="BOTTOMRIGHT" then delta=self:GetRightOffset()
    else
        local x1,y1=self.Selection:GetCenter()
        local x2,y2=self:GetCenter()
        delta=y and y1-y2 or x1-x2
    end
    return delta*self:GetScale()
end
function S:GetCombinedSelectionOffset(info,y)
    local their=info.frame.Selection and info.frame:GetSelectionOffset(info.relativePoint,y) or 0
    return (their-self:GetSelectionOffset(info.point,y)+info.offset)/self:GetScale()
end
function S:GetCombinedCenterOffset(frame)
    local x,y=self:GetScaledCenter()
    local fx,fy=(frame.GetScaledCenter or frame.GetCenter)(frame)
    return (x-fx)/self:GetScale(),(y-fy)/self:GetScale()
end
function S:GetSnapOffsets(info)
    if info.isCornerSnap then return self:GetCombinedSelectionOffset(info,false),self:GetCombinedSelectionOffset(info,true) end
    local x,y=self:GetCombinedCenterOffset(info.frame)
    if info.isHorizontal then x=self:GetCombinedSelectionOffset(info,false) else y=self:GetCombinedSelectionOffset(info,true) end
    return x,y
end
function S:AddSnappedFrame(frame) self.snappedFrames[frame]=true end
function S:RemoveSnappedFrame(frame) self.snappedFrames[frame]=nil end
function S:BreakSnappedFrames() for frame in pairs(self.snappedFrames) do frame:BreakFrameSnap() end end
function S:ShouldBreakSnappedFramesOnHide() return self.IsLayoutFrame and self:IsLayoutFrame() end
function S:SetSnappedToFrame(frame)
    if type(frame)=="string" then frame=g[frame] end
    if type(frame)=="table" and frame.AddSnappedFrame then
        frame:AddSnappedFrame(self)
        self.snappedToFrame=frame
    end
end
function S:ClearFrameSnap()
    if self.snappedToFrame then
        self.snappedToFrame:RemoveSnappedFrame(self)
        self.snappedToFrame=nil
    end
end
function S:BreakFrameSnap(dx,dy)
    local top=self:GetTop()
    if not top then return end
    local scale=self:GetScale()
    local point=self.alwaysUseTopRightAnchor and "TOPRIGHT" or "TOPLEFT"
    local x=self.alwaysUseTopRightAnchor and self:GetRight()-g.UIParent:GetWidth()/scale or self:GetLeft()
    local y=top-g.UIParent:GetHeight()/scale
    self:ClearAllPoints()
    self:SetPoint(point,g.UIParent,point,x+(dx or 0),y+(dy or 0))
    self:OnSystemPositionChange()
end
function S:SnapToFrame(info)
    local x,y=self:GetSnapOffsets(info)
    self:ClearAllPoints()
    self:SetPoint(info.point,info.frame,info.relativePoint,x,y)
end
function S:IsFrameAnchoredToMe(frame)
    for i=1,frame:GetNumPoints() do
        local _,relative=frame:GetPoint(i)
        if not relative then return false end
        if relative==self or self:IsFrameAnchoredToMe(relative) then return true end
    end
    return false
end
function S:GetFrameMagneticEligibility(frame)
    if frame==self or self:IsFrameAnchoredToMe(frame) or not frame:HasValidSelectionRect() then return nil end
    return self:IsVerticallyAlignedWithFrame(frame) and (self:IsToTheLeftOfFrame(frame) or self:IsToTheRightOfFrame(frame)),
        self:IsHorizontallyAlignedWithFrame(frame) and (self:IsAboveFrame(frame) or self:IsBelowFrame(frame))
end
function S:UpdateMagnetismRegistration()
    if self:IsVisible() and self.isHighlighted and not self.isSelected then g.EditModeMagnetismManager:RegisterFrame(self)
    else g.EditModeMagnetismManager:UnregisterFrame(self) end
end
function S:ClearHighlight()
    if self.isSelected then manager:ClearSelectedSystem(); self.isSelected=false end
    self.Selection:Hide()
    self.isHighlighted=false
    self:UpdateMagnetismRegistration()
end
function S:HighlightSystem()
    if self.isDragging then self:OnDragStop() end
    self:SetMovable(false)
    self:AnchorSelectionFrame()
    self.Selection:ShowHighlighted()
    self.isHighlighted,self.isSelected=true,false
    self:UpdateMagnetismRegistration()
end
function S:SelectSystem()
    if self.isSelected then return end
    self:SetMovable(true)
    self.Selection:ShowSelected()
    dialog:AttachToSystemFrame(self)
    self.isSelected=true
    self:UpdateMagnetismRegistration()
end
function S:SetSelectionShown(shown) self.Selection:SetShown(shown) end
function S:ShowEditInstructions(shown) self.Selection:ShowEditInstructions(shown) end
function S:OnEditModeEnter() if not self.defaultHideSelection then self:HighlightSystem() end end
function S:OnEditModeExit()
    self:ClearHighlight()
    self:StopMovingOrSizing()
    dialog:Hide()
end
function S:CanBeMoved() return self.isSelected and not self.isLocked end
function S:IsInDefaultPosition() return self:IsInitialized() and self.systemInfo.isInDefaultPosition end
function S:IsEditModeDragging() return self.Selection:IsDragging() end
function S:OnDragStart()
    if not self:CanBeMoved() then return end
    if self.isManagedFrame and self:IsInDefaultPosition() then self:BreakFromFrameManager() end
    self:ClearFrameSnap()
    self:StartMoving()
    manager:SetSnapPreviewFrame(self)
    self.isDragging=true
end
function S:OnDragStop()
    if not self:CanBeMoved() then return end
    manager:ClearSnapPreviewFrame()
    self:StopMovingOrSizing()
    self.isDragging=false
    if manager:IsSnapEnabled() then g.EditModeMagnetismManager:ApplyMagnetism(self) end
    self:OnSystemPositionChange()
end
function S:GetSystemName()
    return self.addSystemIndexToName and self.systemIndex and self.systemNameString:format(self.systemIndex) or self.systemNameString
end
function S:OnSystemPositionChange() manager:OnSystemPositionChange(self) end
install("EditModeSystemMixin",S)

-- Shared/MultiActionBars.xml starts these bars hidden. EditModeActionBarTemplate
-- inherits the layout guards that EditModeUtil calls before reading GetPoint.
for _,name in ipairs({"MultiBarBottomLeft","MultiBarBottomRight","MultiBarLeft","MultiBarRight","MultiBar5","MultiBar6","MultiBar7"}) do
    local frame=g[name]
    if frame then
        local vertical=name=="MultiBarLeft" or name=="MultiBarRight"
        frame:Hide()
        frame:SetSize(vertical and 35 or 454,vertical and 454 or 35)
        for _,key in ipairs({"IsInitialized","IsInDefaultPosition"}) do
            if not rawget(frame,key) then frame[key]=g.EditModeSystemMixin[key] end
        end
    end
end

local selectionLayout={Center={atlas="%s-NineSlice-Center",x=-8,y=8,x1=8,y1=-8}}
for _,vertical in ipairs({"Top","Bottom"}) do
    selectionLayout[vertical.."Edge"]={atlas="_%s-NineSlice-Edge"..vertical}
    for _,side in ipairs({"Left","Right"}) do
        selectionLayout[vertical..side.."Corner"]={atlas="%s-NineSlice-Corner",mirrorLayout=true,
            x=side=="Left" and -8 or 8,y=vertical=="Top" and 8 or -8}
        selectionLayout[side.."Edge"]={atlas="!%s-NineSlice-Edge"..side}
    end
end
local selection={}
function selection:OnLoad()
    self.parent=self:GetParent()
    local label=self.Label or self.HorizontalLabel
    if label then label:SetFontObjectsToTry("GameFontHighlightLarge","GameFontHighlightMedium","GameFontHighlightSmall") end
    g.NineSliceUtil.ApplyLayout(self.MouseOverHighlight,selectionLayout,self.highlightTextureKit)
    self.MouseOverHighlight:SetBlendMode("ADD")
end
function selection:SetSystem(system) self.system=system end
local function show(s,selected)
    local state=selected and "selected" or "highlight"
    if s.textureShown~=state then
        g.NineSliceUtil.ApplyLayout(s,selectionLayout,selected and s.selectedTextureKit or s.highlightTextureKit)
        s.textureShown=state
    end
    s.isSelected=selected
    s:UpdateLabelVisibility()
    if selected then s:CheckShowInstructionalTooltip() end
    s:Show()
end
function selection:ShowHighlighted() show(self,false) end
function selection:ShowSelected() show(self,true) end
function selection:IsSelected() return self.isSelected end
function selection:ShouldShowLabelText() return self:IsSelected() or self:IsShowingEditInstructions() end
function selection:OnDragStart() self.parent:OnDragStart() end
function selection:OnDragStop() self.parent:OnDragStop() end
function selection:OnMouseDown() manager:SelectSystem(self.parent) end
function selection:OnEnter() self:ShowEditInstructions(true); self:CheckShowInstructionalTooltip() end
function selection:OnLeave() self:ShowEditInstructions(false); self:HideInstructionalTooltip() end
function selection:ShowEditInstructions(shown)
    self.instructionsShown=shown
    self.MouseOverHighlight:SetShown(shown)
    self:UpdateLabelVisibility()
end
function selection:IsShowingEditInstructions() return self.instructionsShown end
function selection:CheckShowInstructionalTooltip()
    if self:IsSelected() then self:HideInstructionalTooltip(); return end
    local tip=g.GetAppropriateTooltip()
    tip:SetOwner(self,"ANCHOR_CURSOR")
    tip:SetText(self.system:GetSystemName())
    tip:Show()
end
function selection:HideInstructionalTooltip() g.GetAppropriateTooltip():Hide() end
function selection:GetLabelText()
    if self:IsSelected() then return self.system:GetSystemName() end
    return g.HUD_EDIT_MODE_INSTRUCTIONS_CLICK_TO_EDIT
end
install("EditModeSystemSelectionBaseMixin",selection)
function selection:UpdateLabelVisibility()
    self.Label:SetText(self:GetLabelText())
    self.Label:SetShown(self:ShouldShowLabelText())
end
install("EditModeSystemSelectionMixin",selection)
function selection:SetVerticalState(vertical) self.isVertical=vertical; self:UpdateLabelVisibility() end
function selection:UpdateLabelVisibility()
    local text=self:GetLabelText()
    self.HorizontalLabel:SetText(text)
    self.VerticalLabel:SetText(text)
    local visible=self:ShouldShowLabelText()
    self.HorizontalLabel:SetShown(visible and not self.isVertical)
    self.VerticalLabel:SetShown(visible and self.isVertical)
end
install("EditModeSystemSelectionDoubleLabelMixin",selection)

-- Blizzard_ActionBar/Shared/ActionBar.lua supplies the underlying grid.
local grid={}
function grid:CacheGridSettings()
    self.oldGridSettings={numLaidOutObjects=#self.shownButtonContainers,numRows=self.numRows,
        isHorizontal=self.isHorizontal,addButtonsToRight=self.addButtonsToRight,
        addButtonsToTop=self.addButtonsToTop,buttonPadding=self.buttonPadding}
end
function grid:ShouldUpdateGrid()
    local old=self.oldGridSettings
    return not old or old.numLaidOutObjects~=#self.shownButtonContainers or old.numRows~=self.numRows
        or old.isHorizontal~=self.isHorizontal or old.addButtonsToRight~=self.addButtonsToRight
        or old.addButtonsToTop~=self.addButtonsToTop or old.buttonPadding~=self.buttonPadding
end
function grid:UpdateGridLayout()
    if not self:ShouldUpdateGrid() then return end
    local stride=math.ceil(#self.shownButtonContainers/self.numRows)
    local pad=math.max(self.minButtonPadding,self.buttonPadding)
    local make=self.isHorizontal and g.GridLayoutUtil.CreateStandardGridLayout or g.GridLayoutUtil.CreateVerticalGridLayout
    local layout=make(stride,pad,pad,self.addButtonsToRight and 1 or -1,self.addButtonsToTop and 1 or -1)
    local point=self.addButtonsToLeft and "LEFT" or (self.addButtonsToTop and "BOTTOM" or "TOP")..(self.addButtonsToRight and "LEFT" or "RIGHT")
    g.GridLayoutUtil.ApplyGridLayout(self.shownButtonContainers,g.AnchorUtil.CreateAnchor(point,self,point),layout)
    self:Layout()
    self:UpdateSpellFlyoutDirection()
    self:CacheGridSettings()
end
install("ActionBarMixin",grid)

-- EditModeSystemTemplates.lua: action bar and unit frame settings.
local base=g.EditModeSystemMixin
local function extra(pool,index,text,callback)
    local b=pool:Acquire()
    b.layoutIndex=index
    b:SetText(text)
    b:SetOnClickHandler(callback)
    b:Show()
end
local function dispatch(settings,methods)
    local handlers={}
    for name,fn in pairs(methods) do
        local suffix=name:match("^UpdateSystemSetting(.+)$")
        if suffix and settings[suffix] then handlers[settings[suffix]]=name end
    end
    return function(self,key,entire)
        base.UpdateSystemSetting(self,key,entire)
        if not self:IsSettingDirty(key) then return end
        local method=handlers[key]
        if method and self:HasSetting(key) then self[method](self) end
        if settings==ak and not entire then
            self:RefreshGridLayout()
            self:RefreshDividers()
            self:RefreshBarArt()
        end
        self:ClearDirtySetting(key)
    end
end
local bar={}
function bar:UpdateSystem(info)
    base.UpdateSystem(self,info)
    self:RefreshGridLayout()
    self:RefreshDividers()
    self:RefreshBarArt()
end
function bar:OnEditModeEnter() base.OnEditModeEnter(self); self:UpdateVisibility() end
function bar:OnEditModeExit() base.OnEditModeExit(self); self:UpdateVisibility() end
function bar:OnSystemPositionChange() base.OnSystemPositionChange(self); self:RefreshBarArt(true) end
function bar:ApplySystemAnchor() base.ApplySystemAnchor(self); self:RefreshBarArt(true) end
function bar:OnAnyEditModeSystemAnchorChanged()
    base.OnAnyEditModeSystemAnchorChanged(self)
    self:UpdateSpellFlyoutDirection()
end
function bar:MarkGridLayoutDirty() self.gridLayoutDirty=true end
function bar:RefreshGridLayout()
    if self.gridLayoutDirty then self:UpdateGridLayout(); self.gridLayoutDirty=false end
end
function bar:UpdateGridLayout()
    g.ActionBarMixin.UpdateGridLayout(self)
    if self:IsInitialized() then manager:UpdateActionBarLayout(self) end
end
function bar:MarkDividersDirty() self.dividersDirty=true end
function bar:RefreshDividers()
    if not self.dividersDirty then return end
    if self.UpdateDividers then self:UpdateDividers() end
    self.dividersDirty=false
end
function bar:MarkBarArtDirty() self.barArtDirty=true end
function bar:RefreshBarArt(force)
    if not (self.barArtDirty or force) then return end
    if self[era and "dynamicEndCaps" or "manageEndCaps"] then self:UpdateEndCaps(self.hideBarArt) end
    if self.dynamicBackgroundArt then self:SetBackgroundArtShown(self:ShouldShowBackgroundArt()) end
    self.barArtDirty=false
end
local function dirtyBar(f)
    f:MarkGridLayoutDirty()
    f:MarkDividersDirty()
    f:MarkBarArtDirty()
end
function bar:UpdateSystemSettingOrientation()
    self.isHorizontal=self:DoesSettingValueEqual(ak.Orientation,enum.ActionBarOrientation.Horizontal)
    self.Selection:SetVerticalState(not self.isHorizontal)
    self.addButtonsToRight,self.addButtonsToTop=true,self.isHorizontal
    dirtyBar(self)
end
function bar:UpdateSystemSettingNumRows()
    self.numRows=self:GetSettingValue(ak.NumRows)
    dirtyBar(self)
end
function bar:UpdateSystemSettingNumIcons()
    self.numButtonsShowable=self:GetSettingValue(ak.NumIcons,g.GameRulesUtil.AllowBelowMinimumActionBarIcons())
    self:UpdateShownButtons()
    dirtyBar(self)
end
function bar:UpdateSystemSettingIconSize()
    local scale=self:GetSettingValue(ak.IconSize)/100
    if self.EditModeSetScale then self:EditModeSetScale(scale) end
    for _,b in pairs(self.actionButtons) do b.container:SetScale(scale) end
    self:Layout()
    manager:UpdateActionBarLayout(self)
    self:MarkBarArtDirty()
end
function bar:UpdateSystemSettingIconPadding()
    self.buttonPadding=self:GetSettingValue(ak.IconPadding)
    dirtyBar(self)
end
function bar:UpdateSystemSettingHideBarArt()
    self.hideBarArt=self:GetSettingValueBool(ak.HideBarArt)
    if self.BorderArt then self.BorderArt:SetShown(not self.hideBarArt) end
    for _,b in pairs(self.actionButtons) do b:UpdateButtonArt() end
    self:MarkDividersDirty()
    self:MarkBarArtDirty()
end
function bar:UpdateSystemSettingHideBarScrolling()
    if self.ActionBarPageNumber then self.ActionBarPageNumber:SetShown(not self:GetSettingValueBool(ak.HideBarScrolling)) end
    self:MarkBarArtDirty()
end
function bar:UpdateSystemSettingVisibleSetting()
    local v=enum.ActionBarVisibleSetting
    if self:DoesSettingValueEqual(ak.VisibleSetting,v.InCombat) then self.visibility="InCombat"
    elseif self:DoesSettingValueEqual(ak.VisibleSetting,v.OutOfCombat) then self.visibility="OutOfCombat"
    elseif self:DoesSettingValueEqual(ak.VisibleSetting,v.Hidden) then self.visibility="Hidden"
    else self.visibility="Always" end
    self:UpdateVisibility()
end
function bar:UpdateSystemSettingAlwaysShowButtons()
    self:SetShowGrid(self:GetSettingValueBool(ak.AlwaysShowButtons),g.ACTION_BUTTON_SHOW_GRID_REASON_CVAR)
    self:MarkDividersDirty()
end
function bar:UseSettingAltName(key)
    return key==ak.NumRows and self:DoesSettingValueEqual(ak.Orientation,enum.ActionBarOrientation.Vertical)
end
function bar:AddExtraButtons(pool)
    base.AddExtraButtons(self,pool)
    extra(pool,4,g.QUICK_KEYBIND_MODE,function()
        manager:CheckHideAndLockEditMode()
        g.QuickKeybindFrame:Show()
    end)
    local indices=enum.EditModeActionBarSystemIndices
    if self.systemIndex~=indices.StanceBar and self.systemIndex~=indices.PetActionBar and self.systemIndex~=indices.PossessActionBar then
        extra(pool,5,g.HUD_EDIT_MODE_ACTION_BAR_SETTINGS,function()
            manager:CheckHideAndLockEditMode()
            g.Settings.OpenToCategory(g.Settings.ACTION_BAR_CATEGORY_ID)
        end)
    end
    return true
end
bar.UpdateSystemSetting=dispatch(ak,bar)
install("EditModeActionBarSystemMixin",bar)

local frames={UpdateSystemSettingShowCastTime=hook}
local groups=enum.RaidGroupDisplayType
function frames:AddExtraButtons(pool)
    base.AddExtraButtons(self,pool)
    if self.systemIndex==idx.Raid or self:HasSetting(keys.UseRaidStylePartyFrames) and self:GetSettingValueBool(keys.UseRaidStylePartyFrames) then
        extra(pool,4,g.HUD_EDIT_MODE_RAID_FRAME_SETTINGS,function()
            manager:CheckHideAndLockEditMode()
            g.Settings.OpenToCategory(g.Settings.INTERFACE_CATEGORY_ID,g.RAID_FRAMES_LABEL)
        end)
        if not era then
            extra(pool,5,g.HUD_EDIT_MODE_GROUP_AURA_SETTINGS,function()
                g.CooldownViewerSettings:ShowUIPanel(true)
                g.CooldownViewerSettings:SetDisplayMode("groupBuffs")
            end)
        end
    end
    return true
end
function frames:ShouldResetSettingsDialogAnchors() return true end
function frames:UseCombinedGroups()
    if self.systemIndex~=idx.Raid then return false end
    local mode=self:GetSettingValue(keys.RaidGroupDisplayType)
    return mode==groups.CombineGroupsVertical or mode==groups.CombineGroupsHorizontal
end
function frames:UseSettingAltName(key)
    return key==keys.RowSize and self:DoesSettingValueEqual(keys.RaidGroupDisplayType,groups.CombineGroupsVertical)
end
local function small(f) return f:HasSetting(keys.UseLargerFrame) and not f:GetSettingValueBool(keys.UseLargerFrame) end
local function compactParty(f)
    return era and f:HasSetting(keys.UseRaidStylePartyFrames) and f:GetSettingValueBool(keys.UseRaidStylePartyFrames)
end
function frames:ShouldShowSetting(key)
    if not base.ShouldShowSetting(self,key) then return false end
    if key==keys.ShowPartyFrameBackground then return not self:GetSettingValueBool(keys.UseRaidStylePartyFrames) end
    if key==keys.Opacity and self.systemIndex==idx.Arena then return false end
    if key==keys.UseHorizontalGroups or self.systemIndex==idx.Party and
        (key==keys.FrameHeight or key==keys.FrameWidth or key==keys.AuraOrganizationType or key==keys.Opacity
        or key==keys.DisplayBorder or key==keys.SortPlayersBy or key==keys.BigDefensiveIconSize
        or key==keys.IconSize or key==keys.DebuffIconSize or key==keys.BuffIconSize) then
        return self:GetSettingValueBool(keys.UseRaidStylePartyFrames)
    end
    if key==keys.DisplayBorder then return not self:UseCombinedGroups() end
    if key==keys.SortPlayersBy or key==keys.RowSize then return self:UseCombinedGroups() end
    if key==keys.BuffsOnTop and self.systemIndex==idx.Focus then return self:GetSettingValueBool(keys.UseLargerFrame) end
    if key==keys.FrameSize then return not (small(self) or compactParty(self)) end
    return true
end
function frames:AnchorSelectionFrame()
    local i=self.systemIndex
    if i~=self.lastSystemIndex then
        self.lastSystemIndex=i
        self.Selection:ClearAllPoints()
        local x,y,bottom
        if i==idx.Player or i==idx.Target or i==idx.Focus then x,y,bottom=20,-16,18
        elseif i==idx.Pet then x,y,bottom=4,-3,6
        elseif i==idx.Party or i==idx.Raid or i==idx.Boss or i==idx.Arena then x,y,bottom=0,0,0 end
        if x then
            self.Selection:SetPoint("TOPLEFT",self,"TOPLEFT",x,y)
            self.Selection:SetPoint("BOTTOMRIGHT",self,"BOTTOMRIGHT",-x,bottom)
        end
    end
    self:UpdateClampOffsets()
end
function frames:SetupSettingsDialogAnchor()
    local i=self.systemIndex
    local point,x,y
    if i==idx.Player or i==idx.Pet then point,x="LEFT",250
    elseif i==idx.Target or i==idx.Focus then point,x="RIGHT",-250
    elseif i==idx.Party or i==idx.Raid then point,x,y="TOPLEFT",200,-200
    elseif i==idx.Boss or i==idx.Arena then point,x,y="TOPRIGHT",-400,-200 end
    if point then self.settingsDialogAnchor=g.AnchorUtil.CreateAnchor(point,g.UIParent,point,x,y) end
end
function frames:UpdateSystemSettingBuffsOnTop()
    self.buffsOnTop=self:GetSettingValueBool(keys.BuffsOnTop)
    self:UpdateAuras()
end
function frames:UpdateSystemSettingUseLargerFrame()
    if self.systemIndex==idx.Focus then g.FocusFrame:SetSmallSize(not self:GetSettingValueBool(keys.UseLargerFrame))
    elseif self.systemIndex==idx.Boss then g.BossTargetFrameContainer:SetSmallSize(not self:GetSettingValueBool(keys.UseLargerFrame)) end
    self:UpdateSystemSettingFrameSize()
end
function frames:UpdateSystemSettingUseRaidStylePartyFrames()
    g.UpdateRaidAndPartyFrames()
    g.CompactPartyFrame:RefreshMembers()
    self:UpdateSelectionVerticalState()
    self:UpdateSystemSettingFrameSize()
end
function frames:UpdateSystemSettingShowPartyFrameBackground() g.PartyFrame:UpdatePartyMemberBackground() end
function frames:UpdateSystemSettingUseHorizontalGroups()
    if self.systemIndex==idx.Party then
        if g.CompactPartyFrame then g.CompactRaidGroup_UpdateBorder(g.CompactPartyFrame) end
        g.UpdateRaidAndPartyFrames()
        self:UpdateSelectionVerticalState()
    elseif self.systemIndex==idx.Raid then manager:UpdateRaidContainerFlow() end
end
function frames:UpdateSystemSettingCastBarOnSide()
    if self.SetCastBarPosition then self:SetCastBarPosition(self:GetSettingValueBool(keys.CastBarOnSide)) end
end
function frames:UpdateSystemSettingViewRaidSize()
    g.CompactRaidFrameContainer:TryUpdate()
    g.CompactRaidFrameContainer:Layout()
end
function frames:UpdateCompactRaidFrameContainerSetting(...)
    g.CompactRaidFrameContainer:ApplyMultipleToFrames(...)
    if self.systemIndex==idx.Raid then manager:UpdateRaidContainerFlow()
    else g.PartyFrame:UpdatePaddingAndLayout() end
end
function frames:UpdateSystemSettingFrameWidth()
    self:UpdateCompactRaidFrameContainerSetting("mini",g.DefaultCompactMiniFrameSetup,
        "normal",g.CompactUnitFrame_UpdateAllFromEditMode,"group",g.CompactRaidGroup_UpdateBorder)
end
frames.UpdateSystemSettingFrameHeight=frames.UpdateSystemSettingFrameWidth
function frames:UpdateSystemSettingDisplayBorder()
    self:UpdateCompactRaidFrameContainerSetting("group",g.CompactRaidGroup_UpdateBorder)
end
function frames:UpdateSystemSettingAuraOrganizationType()
    self:UpdateCompactRaidFrameContainerSetting("normal",g.CompactUnitFrame_UpdateAllFromEditMode)
end
frames.UpdateSystemSettingBigDefensiveIconSize=frames.UpdateSystemSettingAuraOrganizationType
if era then frames.UpdateSystemSettingIconSize=frames.UpdateSystemSettingAuraOrganizationType
else
    frames.UpdateSystemSettingDebuffIconSize=frames.UpdateSystemSettingAuraOrganizationType
    frames.UpdateSystemSettingBuffIconSize=frames.UpdateSystemSettingAuraOrganizationType
end
function frames:UpdateSystemSettingOpacity()
    if self:ShouldShowSetting(keys.Opacity) then self:SetAlpha(self:GetSettingValue(keys.Opacity)/100) end
end
function frames:UpdateSystemSettingRaidGroupDisplayType()
    g.CompactRaidFrameContainer:SetGroupMode(self:UseCombinedGroups() and "flush" or "discrete")
    g.CompactRaidFrameManager_UpdateFilterInfo()
    manager:UpdateRaidContainerFlow()
end
function frames:UpdateSystemSettingSortPlayersBy()
    local mode=self:GetSettingValue(keys.SortPlayersBy)
    local sort=mode==enum.SortPlayersBy.Group and g.CRFSort_Group or
        mode==enum.SortPlayersBy.Alphabetical and g.CRFSort_Alphabetical or g.CRFSort_Role
    if self.systemIndex==idx.Raid then
        g.CompactRaidFrameContainer:SetFlowSortFunction(sort)
        manager:UpdateRaidContainerFlow()
    else g.CompactPartyFrame:SetFlowSortFunction(sort) end
end
function frames:UpdateSystemSettingRowSize() manager:UpdateRaidContainerFlow() end
function frames:UpdateSelectionVerticalState()
    self.Selection:SetVerticalState(self:GetSettingValueBool(keys.UseRaidStylePartyFrames) and not self:GetSettingValueBool(keys.UseHorizontalGroups))
end
function frames:UpdateSystemSettingFrameSize()
    if small(self) then
        if self.systemIndex==idx.Boss then self:SetScale(1) end
        return
    end
    self:SetScale(compactParty(self) and 1 or self:GetSettingValue(keys.FrameSize)/100)
end
function frames:UpdateSystemSettingViewArenaSize() self:RefreshMembers() end
frames.UpdateSystemSetting=dispatch(keys,frames)
install("EditModeUnitFrameSystemMixin",frames)
