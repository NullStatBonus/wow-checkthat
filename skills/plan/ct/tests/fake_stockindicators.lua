-- Blizzard_DurabilityFrame, Blizzard_Subtitles, SettingsDefinitions/Subtitles,
-- and the Classic/Shared UIPanelTemplates expanding button.
local st,installed,era=...
local function bind(name,methods)
    local owner=name and _G[name] or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and owner[key]==st.generated[path] then
            owner[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_stockindicators.lua"
            installed[#installed+1]=path
        end
    end
end
bind(nil,{SquareButton_SetIcon=function(self,name)
    local coords=SQUARE_BUTTON_TEXCOORDS[name:upper()]
    if coords then self.icon:SetTexCoord(unpack(coords)) end
end})
local button={}
function button:SetUp(expanded,direction)
    self.currentlyExpanded,self.expansionDirection=expanded,direction
    self:Update()
end
function button:SetLabel(text) self.Label:SetText(text) end
function button:SetExpanded(expanded) self.currentlyExpanded=expanded self:Update() end
function button:IsCurrentlyExpanded() return self.currentlyExpanded end
function button:RegisterCallback(fn) self.callback=fn end
function button:OnClick() self.currentlyExpanded=not self.currentlyExpanded self:Update() end
function button:Update(override)
    local direction=self.expansionDirection
    if self.currentlyExpanded==nil or not direction then error("The button must be set up before update.") end
    if override~=nil then self.currentlyExpanded=override end
    if self.currentlyExpanded then direction=direction=="RIGHT" and "LEFT" or "RIGHT" end
    SquareButton_SetIcon(self,direction)
    if self.callback then self.callback(self,self.currentlyExpanded) end
end
bind("UIExpandingButtonMixin",button)

local durability,edit={},{}
local function reposition()
    if era then UIParent_ManageFramePositions() else ManageFramePositions() end
end
function durability:OnLoad()
    self:SetFrameLevel(self:GetFrameLevel()-1)
    self:RegisterEvent("UPDATE_INVENTORY_ALERTS")
    self:RegisterEvent("PLAYER_ENTERING_WORLD")
end
function durability:OnEvent() self:SetAlerts() reposition() end
function durability:OnEnter()
    if self.anyItemBroken or self.anyItemBreaking then
        GameTooltip:SetOwner(self,"ANCHOR_BOTTOMLEFT")
        GameTooltip_SetTitle(GameTooltip,REPAIR_ARMOR_TOOLTIP_TITLE,WHITE_FONT_COLOR,true)
        GameTooltip_AddNormalLine(GameTooltip,self.anyItemBroken and REPAIR_ARMOR_TOOLTIP_BROKEN or REPAIR_ARMOR_TOOLTIP_BREAKING,true)
        GameTooltip:Show()
    end
end
function durability:OnLeave()
    if GameTooltip:GetOwner()==self then GameTooltip_Hide() end
end
function durability:SetAlerts()
    if C_GameRules.IsGameRuleActive(Enum.GameRule.RepairArmorDisabled) then self:Hide() return end
    local armor,left,right=false,false,false
    self.anyItemBroken=false
    for index,entry in pairs(INVENTORY_ALERT_STATUS_SLOTS) do
        local texture=_G["Durability"..entry.slot]
        if entry.slot=="Shield" then
            if C_PaperDollInfo.OffhandHasWeapon() then DurabilityShield:Hide() texture=DurabilityOffWeapon
            else DurabilityOffWeapon:Hide() end
        end
        local status=GetInventoryAlertStatus(index)
        local color=INVENTORY_ALERT_COLORS[status]
        if color then
            texture:SetVertexColor(color.r,color.g,color.b,1)
            if entry.showSeparate then
                if entry.slot=="Weapon" then left=true else right=true end
                texture:Show()
            else armor=true end
            if status==2 then self.anyItemBroken=true end
        else
            texture:SetVertexColor(1,1,1,.5)
            if entry.showSeparate then texture:Hide() end
        end
    end
    self.anyItemBreaking=armor or left or right
    for _,entry in pairs(INVENTORY_ALERT_STATUS_SLOTS) do
        if not entry.showSeparate then _G["Durability"..entry.slot]:SetShown(armor) end
    end
    DurabilityHead:SetPoint("TOPRIGHT",right and -40 or -20,0)
    self:SetWidth(58+(right and 20 or 0)+(left and 14 or 0))
    self.shouldShow=self.anyItemBreaking and not (VehicleSeatIndicator and VehicleSeatIndicator:IsShown())
        and not (CompactArenaFrame and CompactArenaFrame:IsShown())
    self:UpdateShownState()
end
function durability:UpdateShownState()
    if C_GameRules.IsGameRuleActive(Enum.GameRule.RepairArmorDisabled) then self:Hide() return end
    local shown=self:IsShown()
    self:SetShown((self.shouldShow or self.isInEditMode) and not Kiosk.IsEnabled())
    if self:IsShown()~=shown then reposition() end
end
bind("DurabilityFrameMixin",durability)
function edit:OnEditModeExit()
    EditModeSystemMixin.OnEditModeExit(self)
    self.isInEditMode=false
    self:UpdateShownState()
end
function edit:UpdateSystemSettingSize() self:SetScale(self:GetSettingValue(Enum.EditModeDurabilityFrameSetting.Size)/100) end
function edit:UpdateSystemSetting(setting,entire)
    EditModeSystemMixin.UpdateSystemSetting(self,setting,entire)
    if not self:IsSettingDirty(setting) then return end
    if setting==Enum.EditModeDurabilityFrameSetting.Size and self:HasSetting(setting) then self:UpdateSystemSettingSize() end
    self:ClearDirtySetting(setting)
end
bind("EditModeDurabilityFrameSystemMixin",edit)
local frame=DurabilityFrame
Mixin(frame,EditModeSystemMixin,EditModeDurabilityFrameSystemMixin,DurabilityFrameMixin)
frame.system=Enum.EditModeSystem.DurabilityFrame
frame.settingDisplayInfoMap,frame.dirtySettings={},{}
frame.layoutIndex=9
frame:SetSize(60,75)
frame:OnLoad()
for _,script in ipairs({"OnEvent","OnEnter","OnLeave"}) do frame:SetScript(script,frame[script]) end

local subtitles,preview={},{}
local background,opacity="movieSubtitleBackground","movieSubtitleBackgroundAlpha"
local function backgroundTypes()
    return {[2]=CINEMATIC_SUBTITLES_BLACK_BACKGROUND_COLOR,[3]=CINEMATIC_SUBTITLES_LIGHT_BACKGROUND_COLOR}
end
function subtitles:OnLoad()
    self:RegisterEvent("SHOW_SUBTITLE")
    self:RegisterEvent("HIDE_SUBTITLE")
    EventRegistry:RegisterCallback("Subtitles.OnMovieCinematicPlay",self.OnMovieCinematicPlay,self)
    EventRegistry:RegisterCallback("Subtitles.OnMovieCinematicStop",self.OnMovieCinematicStop,self)
    self.showSubtitles=true
    self.subtitleBackgroundTypes=backgroundTypes()
end
function subtitles:OnMovieCinematicPlay(movie)
    if movie then
        self:SetFrameLevel(movie:GetFrameLevel()+1)
        self.forcedAspectRatio=movie.forcedAspectRatio
    end
    self.showSubtitles=GetCVarBool("movieSubtitle")
    self:Show()
end
function subtitles:OnMovieCinematicStop() self:HideSubtitles() self:Hide() end
function subtitles:AddSubtitle(body)
    local lines,line=self.Subtitles
    for _,item in ipairs(lines) do if not item:IsShown() then line=item break end end
    if not line then
        for i=1,#lines-1 do lines[i]:SetText(lines[i+1]:GetText()) end
        line=lines[#lines]
    end
    line:SetText(body)
    if not era or not C_Glue.IsOnGlueScreen() then
        local style=GetCVarNumberOrDefault(background)
        if style and style>1 and self.forcedAspectRatio~=Enum.CameraModeAspectRatio.Cinemascope_2_Dot_4_X_1 then
            local bg=self.SubtitleBackground
            bg:SetHeight(math.min(138,line:GetStringHeight()+15))
            bg:SetWidth(math.min(800,line:GetStringWidth()+20))
            bg:SetColorTexture(self.subtitleBackgroundTypes[style]:GetRGB())
            bg:SetAlpha(GetCVarNumberOrDefault(opacity)/100)
            bg:Show()
        end
    end
    line:Show()
end
function subtitles:HideSubtitles()
    for _,line in ipairs(self.Subtitles) do line:SetText("") line:Hide() end
    self.SubtitleBackground:SetAlpha(0)
    self.SubtitleBackground:Hide()
end
function subtitles:OnEvent(event,message,sender)
    if event=="SHOW_SUBTITLE" and self.showSubtitles then
        self:AddSubtitle(sender and SUBTITLE_FORMAT:format(sender,message) or message)
    elseif event=="HIDE_SUBTITLE" then self:HideSubtitles() end
end
bind("SubtitlesFrameMixin",subtitles)
local sub=SubtitlesFrame
Mixin(sub,SubtitlesFrameMixin)
sub:Hide()
sub:SetFrameLevel(100)
sub:SetHeight(128)
sub.Subtitle1=sub:CreateFontString(nil,"OVERLAY","MovieSubtitleFont")
sub.Subtitle1:SetSize(800,138)
sub.Subtitle1:SetPoint("BOTTOM",sub)
sub.Subtitle1:Hide()
sub.Subtitles={sub.Subtitle1}
sub.SubtitleBackground=sub:CreateTexture(nil,"ARTWORK")
sub.SubtitleBackground:SetPoint("CENTER",sub.Subtitle1)
sub:OnLoad()
sub:SetScript("OnEvent",sub.OnEvent)

local function refresh(self)
    self:UpdatePreview({subtitleBackground=GetCVarNumberOrDefault(background),
        subtitleBackgroundAlpha=GetCVarNumberOrDefault(opacity)/100})
end
function preview:OnLoad()
    if era then
        EventRegistry:RegisterCallback("Settings.CategoryChanged",function(_,category)
            self:SetShown(category and category.name==CINEMATIC_SUBTITLES_OPTIONS_HEADER)
        end,self)
    end
    local function update() refresh(self) end
    CVarCallbackRegistry:RegisterCallback(background,update,self)
    CVarCallbackRegistry:RegisterCallback(opacity,update,self)
end
function preview:OnShow()
    if era then
        local category=SettingsPanel:GetCurrentCategory()
        if category and category.name and category.name~=CINEMATIC_SUBTITLES_OPTIONS_HEADER then self:Hide() return end
    end
    refresh(self)
    self.NineSlice:Hide()
end
function preview:UpdatePreview(args)
    if not GetCVarBool("movieSubtitle") then self:Hide() return end
    self:Show()
    local style=args.subtitleBackground
    if not style then return end
    local bg=self.PreviewFontStringBackground
    if style>1 then
        bg:SetColorTexture(backgroundTypes()[style]:GetRGB())
        bg:SetAlpha(args.subtitleBackgroundAlpha or .7)
    else bg:SetAlpha(0) end
end
bind("SubtitlesPreviewMixin",preview)
if era then
    local panel=SettingsPanel.SubtitlePreview
    Mixin(panel,SubtitlesPreviewMixin)
    panel:Hide()
    panel:SetSize(200,60)
    panel.NineSlice=CreateFrame("Frame",nil,panel)
    panel.PreviewFontStringBackground=panel:CreateTexture(nil,"ARTWORK")
    panel:OnLoad()
    panel:SetScript("OnShow",panel.OnShow)
end
