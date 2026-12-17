-- Blizzard_NamePlates, NamePlateBase, Component, ClassificationFrame,
-- RaidTarget and LevelFrame. UI source closures can see a private CVar cache.
local st,installed,era=...
local g,k=_G,NamePlateConstants
if not k or not NamePlateDriverMixin then return end
local function bind(name,methods,live)
    local owner=name=="" and g or rawget(g,name)
    if not owner then return end
    for key,fn in pairs(methods) do
        local path=name=="" and key or name.."."..key
        if st.generated[path] and owner[key]==st.generated[path]
            or live and live[key] and st.installedFrom[path]=="blizzard-ui" then
            owner[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_platedriver.lua"
            installed[#installed+1]=path
        end
    end
end
local component={}
for suffix,field in pairs({ShowOnlyName="showOnlyName",WidgetsOnlyMode="widgetsOnly"}) do
    component["Is"..suffix]=function(self) return self[field]==true end
    component["Set"..suffix]=function(self,value)
        if self[field]==value then return end
        self[field]=value
        self:UpdateShownState()
    end
end
bind("NamePlateComponentMixin",component)
local pvp={}
for kind,icon in pairs({FlagCarrier="flag",CartRunner="cart",Assassin="bounty",OrbCarrier="orb"}) do
    for _,side in ipairs({"Horde","Alliance","Neutral","Blue","Green","Orange","Purple"}) do
        local id=g.Enum.PvPUnitClassification[kind..side]
        if id then pvp[id]="nameplates-icon-"..icon.."-"..side:lower() end
    end
end
local pve={elite="nameplates-icon-elite-gold",worldboss="nameplates-icon-elite-gold",
    rare="UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Star",rareelite="nameplates-icon-elite-silver"}
local class={}
function class:OnLoad()
    g.EventRegistry:RegisterFrameEventAndCallback("CVAR_UPDATE",function(frame,name)
        if name==k.INFO_DISPLAY_CVAR then frame:OnInfoDisplayCVarChanged() end
    end,self)
    self:UpdateShownState()
end
function class:OnEvent(event)
    if event=="UNIT_CLASSIFICATION_CHANGED" then self:UpdateClassificationIndicator() end
end
function class:OnInfoDisplayCVarChanged() self:UpdateClassificationIndicator() end
function class:SetOptions(options)
    self.showPvPClassificationIndicator=options.showPvPClassificationIndicator
    self.showPvEClassificationIndicator=options.showClassificationIndicator
end
function class:SetUnit(unit)
    self.unitToken=unit
    if unit~=nil then self:RegisterUnitEvent("UNIT_CLASSIFICATION_CHANGED",unit)
    else self:UnregisterEvent("UNIT_CLASSIFICATION_CHANGED") end
    self:UpdatePvPClassificationEnabled()
    self:UpdateClassificationIndicator()
end
function class:UpdatePvPClassificationEnabled() self.enablePvPClassification=g.C_PvP.IsPVPMap() end
function class:ShouldShowPvPClassificationIndicator()
    return self.enablePvPClassification==true and self.showPvPClassificationIndicator
end
function class:ShouldShowPvEClassificationIndicator()
    return g.C_CVar.GetCVarBitfield(k.INFO_DISPLAY_CVAR,g.Enum.NamePlateInfoDisplay.RarityIcon)~=false
        and self.showPvEClassificationIndicator
end
function class:GetClassification()
    if self.explicitClassification~=nil then return self.explicitClassification end
    if self.unitToken then return g.UnitClassification(self.unitToken) end
end
function class:GetClassificationAtlasElement()
    if not self.unitToken or self.raidTargetIndex~=nil or self:IsShowOnlyName() or self:IsWidgetsOnlyMode() then return end
    if self:ShouldShowPvPClassificationIndicator() then
        local atlas=pvp[g.UnitPvpClassification(self.unitToken)]
        if atlas then return atlas end
    end
    if self:ShouldShowPvEClassificationIndicator() then return pve[self:GetClassification()] end
end
function class:UpdateClassificationIndicator()
    local atlas=self:GetClassificationAtlasElement()
    if atlas==self.classificationAtlasElement then return end
    self.classificationAtlasElement=atlas
    if atlas then self.classificationIndicator:SetAtlas(atlas) end
    self:UpdateShownState()
end
function class:ShouldBeShown() return self.classificationAtlasElement~=nil end
function class:UpdateShownState()
    self:UpdateClassificationIndicator()
    self:SetShown(self:ShouldBeShown())
end
function class:SetRaidTargetIndex(index) self.raidTargetIndex=index self:UpdateClassificationIndicator() end
function class:SetExplicitValues(values) self.explicitClassification=values.classification self:UpdateClassificationIndicator() end
bind("NamePlateClassificationFrameMixin",class,{OnLoad=true,ShouldShowPvEClassificationIndicator=true})
local raid={}
function raid:SetRaidTargetIndex(index)
    if self.raidTargetIndex==index then return end
    self.raidTargetIndex=index
    if index~=nil then g.SetRaidTargetIconTexture(self.RaidTargetIcon,index) end
    self:UpdateShownState()
end
function raid:ShouldBeShown()
    return self.raidTargetIndex~=nil and (self:IsShowOnlyName() or not self:IsWidgetsOnlyMode())
end
function raid:UpdateShownState() self:SetShown(self:ShouldBeShown()) end
bind("NamePlateRaidTargetMixin",raid)

bind("",{CompactUnitFrame_SetUpFrame=function(frame,setup,...)
    setup(frame,...)
    g.CompactUnitFrame_UpdateAll(frame)
end})
if not era then
    local lvl={}
    function lvl:ShouldDisplay(unit)
        if not unit or g.UnitIsGameObject(unit) then return false end
        return not (g.UnitIsFriend("player",unit) and g.UnitIsPlayer(unit)
            and g.GetCVarBool(k.SHOW_ONLY_NAME_FOR_FRIENDLY_PLAYER_UNITS_CVAR))
    end
    function lvl:GetDifficultyColor(diff)
        if diff < -g.C_QuestLog.GetTrivialRange() then return g.TRIVIAL_DIFFICULTY_COLOR end
        if diff<=-3 then return g.EASY_DIFFICULTY_COLOR end
        if diff<=2 then return g.FAIR_DIFFICULTY_COLOR end
        if diff<=4 then return g.DIFFICULT_DIFFICULTY_COLOR end
        return g.IMPOSSIBLE_DIFFICULTY_COLOR
    end
    function lvl:IsTarget() return self.isTarget end
    function lvl:IsFocus() return self.isFocus end
    function lvl:SetIsTarget(value) self.isTarget=value self:UpdateSelectionBorder() end
    function lvl:SetIsFocus(value) self.isFocus=value self:UpdateSelectionBorder() end
    function lvl:UpdateSelectionBorder()
        local target,focus=self:IsTarget(),self:IsFocus()
        self.selectedBorder:SetShown(target or focus)
        local color
        if target then color=k.TARGET_BORDER_COLOR elseif focus then color=k.FOCUS_TARGET_BORDER_COLOR end
        if color then self.selectedBorder:SetVertexColor(color.r,color.g,color.b) end
    end
    bind("NameplateLevelFrameMixin",lvl,{ShouldDisplay=true})
end
local base={}
function base:Init(template,driver)
    self:SetScript("OnSizeChanged",self.OnSizeChanged)
    self.unitFrameTemplate,self.driverFrame=template,driver
end
function base:GetUnitFrameTemplate() return self.unitFrameTemplate end
function base:AcquireUnitFrame()
    local f=self.driverFrame:AcquireUnitFrame(self)
    self.UnitFrame=f
    f:SetParent(self)
    f:SetAllPoints(self)
    f:SetNamePlateFrame(self)
end
function st.frames.bindPlateLevel(f)
    -- Camelot NameplateLevelFrame.xml uses anchors on an inherited
    -- template. The packaged child record does not retain these anchors.
    if not era and f.PlayerLevelDiffFrame then
        local level,bar=f.PlayerLevelDiffFrame,f.HealthBarsContainer.healthBar
        if level:GetNumPoints()==0 then
            level:SetPoint("TOPLEFT",bar,"TOPRIGHT",5,3)
            level:SetPoint("BOTTOMLEFT",bar,"BOTTOMRIGHT",5,-2)
        end
        if not rawget(level,"selectedBorder") then
            local border=level:CreateTexture(nil,"OVERLAY")
            border:SetAtlas("ui-hud-nameplates-levelindicator-rectangle-selected")
            border:SetPoint("TOPLEFT",level,"TOPLEFT",-3,3)
            border:SetPoint("BOTTOMRIGHT",level,"BOTTOMRIGHT",3,-4)
            border:Hide()
            level.selectedBorder=border
        end
        if not rawget(level,"highLevelTexture") then
            local skull=level:CreateTexture(nil,"OVERLAY")
            skull:SetAtlas("ui-hud-nameplates-levelindicator-skull")
            skull:SetSize(18,18)
            skull:SetPoint("CENTER",level.playerLevelDiffIcon,"CENTER")
            level.highLevelTexture=skull
        end
    end
end
function base:ReleaseUnitFrame()
    self.driverFrame:ReleaseUnitFrame(self)
    self.UnitFrame=nil
end
function base:SetUnit(unit)
    self.unitToken=self.explicitUnitToken or unit
    self:ApplyFrameOptions()
    self.UnitFrame:OnUnitSet()
end
function base:GetUnit() return self.unitToken end
function base:ClearUnit()
    self.unitToken=nil
    g.CompactUnitFrame_SetUnit(self.UnitFrame,nil)
    self.UnitFrame:OnUnitCleared()
end
function base:OnSizeChanged()
    if self.unitToken and self:IsVisible() then self.driverFrame:OnNamePlateResized(self) end
end
function base:GetFrameOptions()
    if g.UnitIsFriend("player",self.unitToken) and self.explicitEnemyFrameOptions~=true then return g.NamePlateFriendlyFrameOptions end
    return g.NamePlateEnemyFrameOptions
end
function base:ApplyFrameOptions()
    g.CompactUnitFrame_SetUpFrame(self.UnitFrame,function()
        self.UnitFrame:ApplyFrameOptions(g.NamePlateSetupOptions,self:GetFrameOptions())
    end)
    g.CompactUnitFrame_SetUnit(self.UnitFrame,self.unitToken)
end
bind("NamePlateBaseMixin",base,{ApplyFrameOptions=true})
local d={}
local standard,forbidden="NamePlateUnitFrameTemplate","ForbiddenNamePlateUnitFrameTemplate"
local events={NAME_PLATE_CREATED="OnNamePlateCreated",FORBIDDEN_NAME_PLATE_CREATED="OnForbiddenNamePlateCreated",
    NAME_PLATE_UNIT_ADDED="OnNamePlateAdded",FORBIDDEN_NAME_PLATE_UNIT_ADDED="OnNamePlateAdded",
    NAME_PLATE_UNIT_REMOVED="OnNamePlateRemoved",FORBIDDEN_NAME_PLATE_UNIT_REMOVED="OnNamePlateRemoved",
    PLAYER_TARGET_CHANGED="OnTargetChanged",PLAYER_SOFT_INTERACT_CHANGED="OnSoftTargetUpdate",
    PLAYER_SOFT_FRIEND_CHANGED="OnSoftTargetUpdate",PLAYER_SOFT_ENEMY_CHANGED="OnSoftTargetUpdate",
    DISPLAY_SIZE_CHANGED="UpdateNamePlateOptions",VARIABLES_LOADED="UpdateNamePlateOptions"}
function d:OnLoad()
    for event in pairs(events) do self:RegisterEvent(event) end
    self:RegisterEvent("CVAR_UPDATE")
    g.EventRegistry:RegisterFrameEventAndCallback("CVAR_UPDATE",function(driver,name)
        if name==k.DEBUFF_PADDING_CVAR then driver:OnDebuffPaddingCVarChanged()
        elseif name==k.AURA_SCALE_CVAR then driver:OnAuraScaleCVarChanged() end
    end,self)
    if not era then g.EventRegistry:RegisterCallback("Gamepad.PreferredGamepadInteractTargetChanged",self.OnSoftTargetUpdate,self) end
    self.pools=g.CreateFramePoolCollection()
    self.pools:CreatePool("BUTTON",self,forbidden,nil,true)
    self.pools:CreatePool("BUTTON",self,standard)
    self.scriptNamePlates={}
    self.optionCVars={nameplateShowFriendlyClassColor=true,nameplateShowClassColor=true,[k.SIZE_CVAR]=true,[k.STYLE_CVAR]=true}
end
function d:OnEvent(event,unit)
    if events[event] then self[events[event]](self,unit)
    elseif event=="CVAR_UPDATE" and self.optionCVars[unit] then self:UpdateNamePlateOptions() end
end
function d:RegisterScriptNamePlate(frame,unit) self.scriptNamePlates[unit]=frame end
function d:UnregisterScriptNamePlate(unit) self.scriptNamePlates[unit]=nil end
function d:IsScriptNamePlateRegistered(unit) return self.scriptNamePlates[unit]~=nil end
function d:GetNamePlateForUnit(unit)
    return self.scriptNamePlates and self.scriptNamePlates[unit] or g.C_NamePlate.GetNamePlateForUnit(unit,g.issecure())
end
function d:ForEachScriptNamePlate(fn)
    if self.scriptNamePlates then for _,frame in pairs(self.scriptNamePlates) do fn(frame) end end
end
function d:ForEachNamePlate(fn)
    for _,frame in pairs(g.C_NamePlate.GetNamePlates(g.issecure())) do fn(frame) end
    self:ForEachScriptNamePlate(fn)
end
function d:OnNamePlateCreated(frame) self:OnNamePlateCreatedInternal(frame,standard) end
function d:OnForbiddenNamePlateCreated(frame) self:OnNamePlateCreatedInternal(frame,forbidden) end
function d:OnNamePlateCreatedInternal(frame,template)
    g.Mixin(frame,g.NamePlateBaseMixin)
    frame:Init(template,self)
end
function d:GetPool(template)
    if g.Commentator and g.C_Commentator.IsSpectating() then
        return self.pools:GetOrCreatePool("BUTTON",self,g.Commentator:GetNameplateTemplate())
    end
    return self.pools:GetPool(template)
end
function d:AcquireUnitFrame(frame) return self:GetPool(frame:GetUnitFrameTemplate()):Acquire() end
function d:ReleaseUnitFrame(frame) self:GetPool(frame:GetUnitFrameTemplate()):Release(frame.UnitFrame) end
function d:OnNamePlateAdded(unit)
    local frame=self:GetNamePlateForUnit(unit)
    frame:AcquireUnitFrame()
    frame:SetUnit(unit)
    self:SetupClassNameplateBars()
    self:UpdateSoftTargetIcon(frame)
end
function d:OnNamePlateRemoved(unit)
    local frame=self:GetNamePlateForUnit(unit)
    frame:ClearUnit()
    frame:ReleaseUnitFrame()
end
function d:OnTargetChanged() self:SetupClassNameplateBars() end
function d:UpdateSoftTargetIconInternal(frame,size,enemy,friend,interact)
    local icon=frame.UnitFrame.SoftTargetFrame.Icon
    local unit=frame:GetUnit()
    local show=false
    if size>0 and ((enemy and g.UnitIsUnit(unit,"softenemy")) or (friend and g.UnitIsUnit(unit,"softfriend"))
        or (interact and g.UnitIsUnit(unit,"softinteract"))) then
        if era then show=g.SetUnitCursorTexture(icon,unit)
        else show=g.SetUnitCursorTexture(icon,unit,nil,nil,true) end
    end
    icon:SetShown(not not show)
end
local function softOptions()
    return g.GetCVarNumberOrDefault(k.SOFT_TARGET_NAMEPLATE_SIZE_CVAR),g.GetCVarBool(k.SOFT_TARGET_ICON_ENEMY_CVAR),
        g.GetCVarBool(k.SOFT_TARGET_ICON_FRIEND_CVAR),g.GetCVarBool(k.SOFT_TARGET_ICON_INTERACT_CVAR)
end
function d:UpdateSoftTargetIcon(frame) self:UpdateSoftTargetIconInternal(frame,softOptions()) end
function d:OnSoftTargetUpdate()
    local size,enemy,friend,interact=softOptions()
    self:ForEachNamePlate(function(frame) self:UpdateSoftTargetIconInternal(frame,size,enemy,friend,interact) end)
end
local bars={Bar="classNamePlateMechanicFrame",ManaBar="classNamePlatePowerBar",AlternatePowerBar="classNamePlateAlternatePowerBar"}
for key,field in pairs(bars) do
    d["GetClassNameplate"..key]=function(self) return self[field] end
    d["SetClassNameplate"..key]=function(self,bar) self[field]=bar self:SetupClassNameplateBars() end
end
function d:OnNamePlateResized(frame)
    for _,key in pairs(bars) do
        local bar=self[key]
        if bar and bar:GetParent()==frame then bar:OnSizeChanged() end
    end
end
function d:SetupClassNameplateBars()
    local plate=self:GetNamePlateForUnit("player")
    local below=plate and plate.UnitFrame.HealthBarsContainer
    for _,key in ipairs({bars.ManaBar,bars.AlternatePowerBar,bars.Bar}) do
        local bar=self[key]
        if bar then
            if below then
                bar:SetParent(plate)
                bar:ClearAllPoints()
                if key==bars.Bar then
                    bar:SetPoint("TOP",below,"BOTTOM",0,bar.paddingOverride or -4)
                else
                    bar:SetPoint("TOPLEFT",below,"BOTTOMLEFT",0,0)
                    bar:SetPoint("TOPRIGHT",below,"BOTTOMRIGHT",0,0)
                end
                bar:Show()
                below=bar
            else bar:Hide() end
        end
    end
end

local style,size=g.Enum.NamePlateStyle,g.Enum.NamePlateSize
local function number(key) return tonumber(g.GetCVar(key)) or tonumber(g.GetCVarDefault(key)) end
for id,scale in pairs(k.NAME_PLATE_SCALES) do
    if type(scale)=="table" and scale.horizontal then
        local classic=g.CreateFromMixins(scale)
        classic.horizontal,classic.aura=classic.vertical,classic.vertical
        k.NAME_PLATE_SCALES_CLASSIC_STYLE[id]=classic
    end
end
function d:GetNamePlateScale(which)
    local options=which==style.Classic and k.NAME_PLATE_SCALES_CLASSIC_STYLE or k.NAME_PLATE_SCALES
    return options[number(k.SIZE_CVAR)] or options[size.Medium]
end
function d:IsUsingLargerNamePlateStyle() return number(k.SIZE_CVAR)>size.Medium end
function d:SetBaseNamePlateSize(w,h)
    if self.baseNamePlateWidth~=w or self.baseNamePlateHeight~=h then
        self.baseNamePlateWidth,self.baseNamePlateHeight=w,h
        self:UpdateNamePlateOptions()
    end
end
function d:GetBaseNamePlateWidth() return self.baseNamePlateWidth end
function d:GetBaseNamePlateHeight() return self.baseNamePlateHeight end
local function dimensions(which,s)
    local classic=which==style.Classic
    local inside=which==style.Modern or which==style.Block
    local largeCast=which==style.Block or which==style.CastFocus
    local health=classic and k.CLASSIC_HEALTH_BAR_HEIGHT or
        (inside or which==style.HealthFocus) and k.LARGE_HEALTH_BAR_HEIGHT or k.SMALL_HEALTH_BAR_HEIGHT
    local cast=classic and k.CLASSIC_CAST_BAR_HEIGHT or largeCast and k.LARGE_CAST_BAR_HEIGHT or k.SMALL_CAST_BAR_HEIGHT
    local font=classic and k.CLASSIC_HEALTH_BAR_FONT_HEIGHT or k.HEALTH_BAR_FONT_HEIGHT
    return health*s.vertical,cast*s.vertical,font*s.vertical,inside,classic or largeCast
end
function d:GetNamePlateHeight(which,s)
    if self.baseNamePlateHeight then return self.baseNamePlateHeight end
    local health,cast,font,inside,spellInside=dimensions(which,s)
    return k.AURA_ITEM_HEIGHT*number(k.AURA_SCALE_CVAR)*s.aura+number(k.DEBUFF_PADDING_CVAR)
        +(inside and 0 or font)+health+cast+(spellInside and 0 or k.CAST_BAR_FONT_HEIGHT*s.vertical)
end
function d:GetNamePlateWidth(which,s)
    if self.baseNamePlateWidth then return self.baseNamePlateWidth end
    local width=which==style.Classic and (k.CLASSIC_NAMEPLATE_WIDTH or k.CLASSIC_NAME_PLATE_WIDTH)
        or (k.NAMEPLATE_WIDTH or k.NAME_PLATE_WIDTH)
    return width*s.horizontal
end
function d:UpdateNamePlateSize(which,s)
    local w,h=self:GetNamePlateWidth(which,s),self:GetNamePlateHeight(which,s)
    g.C_NamePlate.SetNamePlateSize(w,h)
    self:ForEachScriptNamePlate(function(f) f:SetSize(w,h) end)
end
function d:OnDebuffPaddingCVarChanged()
    local which=number(k.STYLE_CVAR)
    self:UpdateNamePlateSize(which,self:GetNamePlateScale(which))
end
d.OnAuraScaleCVarChanged=d.OnDebuffPaddingCVarChanged
function d:UpdateNamePlateOptions()
    local which=number(k.STYLE_CVAR)
    local s,o=self:GetNamePlateScale(which),g.NamePlateSetupOptions
    local classic=which==style.Classic
    local health,cast,font,inside,spellInside=dimensions(which,s)
    local v,h=s.vertical,s.horizontal
    o.verticalScale,o.horizontalScale,o.classificationScale=v,h,s.classification
    o.healthBarHeight,o.castBarHeight,o.healthBarFontHeight=health,cast,font
    o.castBarFontHeight=k.CAST_BAR_FONT_HEIGHT*v
    o.useClassicHealthBar,o.useClassicCastBar=classic,classic
    o.healthBarToNameAboveSpacing=(classic and k.CLASSIC_HEALTH_BAR_TO_NAME_ABOVE_SPACING or k.HEALTH_BAR_TO_NAME_ABOVE_SPACING)*v
    o.castBarToHealthBarSpacing=(classic and k.CLASSIC_CAST_BAR_TO_HEALTH_BAR_SPACING or k.CAST_BAR_TO_HEALTH_BAR_SPACING)*v
    o.castBarShieldWidth,o.castBarShieldHeight=10*v,12*v
    o.castIconWidth=(era and classic and k.CLASSIC_CAST_BAR_ICON_HEIGHT or k.CAST_BAR_ICON_HEIGHT)*v
    o.castIconHeight=o.castIconWidth
    o.hideIconWhenNotInterruptible=not classic
    if not era then
        o.playerLevelDiffHeight=(inside and k.LARGE_LEVEL_INDICATOR_HEIGHT or k.SMALL_LEVEL_INDICATOR_HEIGHT)*s.classification
        o.playerLevelDiffWidth=k.LEVEL_INDICATOR_WIDTH*s.classification
    end
    local anchor=k.NAME_ANCHOR_STYLES
    o.unitNameAnchorStyle=inside and anchor.InsideHealthBar or classic and anchor.CenteredAboveHealthBar or anchor.AboveHealthBar
    o.spellNameInsideCastBar=spellInside
    o.levelFontHeight=k.LEVEL_FONT_HEIGHT*v
    o.levelIconWidth,o.levelIconHeight=k.LEVEL_ICON_WIDTH*h,k.LEVEL_ICON_HEIGHT*v
    o.insetWidth=k.HORIZONTAL_INSET*h
    o.healthBarBorderWidth,o.healthBarBorderHeight=classic and k.CLASSIC_BORDER_WIDTH*h or 0,classic and k.CLASSIC_BORDER_HEIGHT*v or 0
    o.castBarBorderWidth,o.castBarBorderHeight=o.healthBarBorderWidth,o.healthBarBorderHeight
    local function apply(options,cvar)
        options.useClassColors=g.GetCVarBool(cvar)
        options.colorNameBySelection=which==style.Legacy
        options.nameMouseoverColor=classic and g.YELLOW_FONT_COLOR or nil
        options.showLevel=classic
        options.colorHealthWithExtendedColors=not classic
        options.displaySelectionHighlight,options.displaySelectionHighlightOnMouseover=classic,classic
    end
    apply(g.NamePlateEnemyFrameOptions,"nameplateShowClassColor")
    apply(g.NamePlateFriendlyFrameOptions,"nameplateShowFriendlyClassColor")
    self:UpdateNamePlateSize(which,s)
    self:ForEachNamePlate(function(frame) frame:ApplyFrameOptions() end)
    for _,key in ipairs({bars.Bar,bars.ManaBar,bars.AlternatePowerBar}) do
        if self[key] then self[key]:OnOptionsUpdated() end
    end
    self:SetupClassNameplateBars()
end
bind("NamePlateDriverMixin",d,{OnLoad=true,OnNamePlateCreatedInternal=true,OnAuraScaleCVarChanged=true,OnDebuffPaddingCVarChanged=true,
    GetNamePlateScale=true,IsUsingLargerNamePlateStyle=true,GetNamePlateHeight=true,UpdateNamePlateOptions=true,
    OnSoftTargetUpdate=true,UpdateSoftTargetIcon=true})

-- The script-only preview frame has no native hit-test region. The empty
-- setters in Blizzard_NamePlates.lua stay empty and receive no model credit.
local script={CanChangeHitTestPoints=function() return true end,GetHitTestPoints=function() return {} end}
for _,key in ipairs({"ClearAllHitTestPoints","SetHitTestPoints","SetAllHitTestPoints","SetStackingBoundsFrame"}) do
    script[key]=function() end
    st.clientHooks["NamePlateScriptBaseMixin."..key]=true
end
bind("NamePlateScriptBaseMixin",script)
local driver=g.NamePlateDriverFrame
if driver then
    g.Mixin(driver,g.NamePlateDriverMixin)
    driver:OnLoad()
    -- The initial size is measured. The character fixture applies plate
    -- lifecycle changes before notifying addons, so do not replay them.
    driver:SetScript("OnEvent",function(self,event,...)
        if event=="CVAR_UPDATE" or event=="DISPLAY_SIZE_CHANGED" or event:match("^PLAYER_") then
            self:OnEvent(event,...)
        end
    end)
    -- Character fixtures install the new list before dispatching events.
    -- Release through the old frame directly, even after its token vanished.
    function st.attachNamePlate(frame,unit,created)
        if created then
            g.Mixin(frame,g.NamePlateScriptBaseMixin)
            driver:OnNamePlateCreated(frame)
        end
        frame:AcquireUnitFrame()
        frame:SetUnit(unit)
        driver:SetupClassNameplateBars()
        driver:UpdateSoftTargetIcon(frame)
    end
    function st.detachNamePlate(frame)
        frame:ClearUnit()
        frame:ReleaseUnitFrame()
    end
end

local border={}
function border:SetVertexColor(r,g,b,a)
    for _,texture in ipairs(self.Textures) do texture:SetVertexColor(r,g,b,a) end
end
function border:SetUnderlineColor(r,green,b,a)
    if not self.Top then return end
    self.Top:SetVertexColor(0,0,0,0)
    self.Bottom:SetVertexColor(r,green,b,a)
    for _,side in ipairs({self.Left,self.Right}) do
        side:SetGradient("VERTICAL",g.CreateColor(r,green,b,a),g.CreateColor(r,green,b,0))
    end
end
function border:SetBorderSizes(width,min,up,minUp)
    self.borderSize,self.borderSizeMinPixels=width,min
    self.upwardExtendHeightPixels,self.upwardExtendHeightMinPixels=up,minUp
end
function border:UpdateSizes()
    local width,min=self.borderSize or 1,self.borderSizeMinPixels or 2
    local up,minUp=self.upwardExtendHeightPixels or width,self.upwardExtendHeightMinPixels or min
    local function set(texture,method,...)
        if era then g.PixelUtil[method](texture,...) else texture[method](texture,...) end
    end
    for _,side in ipairs({"Left","Right"}) do
        local a,b=side=="Left" and "RIGHT" or "LEFT",side:upper()
        set(self[side],"SetWidth",width,min)
        set(self[side],"SetPoint","TOP"..a,self,"TOP"..b,0,up,0,minUp)
        set(self[side],"SetPoint","BOTTOM"..a,self,"BOTTOM"..b,0,-width,0,min)
    end
    for _,side in ipairs({"Bottom","Top"}) do
        local a,b=side=="Bottom" and "TOP" or "BOTTOM",side:upper()
        if self[side] then
            set(self[side],"SetHeight",width,min)
            set(self[side],"SetPoint",a.."LEFT",self,b.."LEFT",0,0)
            set(self[side],"SetPoint",a.."RIGHT",self,b.."RIGHT",0,0)
        end
    end
end
bind("NamePlateBorderTemplateMixin",border)
