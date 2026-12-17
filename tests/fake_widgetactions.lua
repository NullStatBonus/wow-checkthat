-- Blizzard_UIWidgets/Blizzard_UIWidgetTemplateBase.lua, shared by both clients.
local st,installed=...
if not UIWidgetBaseSpellTemplateMixin then return end
local function bind(name,methods)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_widgetactions.lua"
            installed[#installed+1]=path
        end
    end
end
local button,spell={},{}
local icons=Enum.UIWidgetButtonIconType
local postfix={[icons.Exit]="exit",[icons.Speak]="speak",[icons.Undo]="undo",[icons.RedX]="redx"}
function button:GetIconAtlasName(info) return "common-icon-"..(postfix[info.icon] or "checkmark") end
function button:SetMouse(disable)
    self:EnableMouse(not disable)
    self:SetMouseClickEnabled(true)
end
function button:OnClick() CastSpellByID(self.spellID,nil,true) end
function button:OnEnter()
    if self.tooltip~="" then UIWidgetTemplateTooltipFrameMixin.OnEnter(self); return end
    self:SetTooltipOwner()
    EmbeddedItemTooltip:SetSpellByID(self.spellID,false,true)
    EmbeddedItemTooltip:Show()
    self.UpdateTooltip=self.isSpellOnCooldown and self.OnEnter or nil
end
function button:UpdateEnabledState()
    local enabled=self.enabledState==Enum.UIWidgetButtonEnabledState.Enabled and (not self.disableOnCooldown or not self.isSpellOnCooldown)
    self:SetEnabled(enabled)
    self.Icon:SetDesaturated(not enabled)
end
function button:OnCooldownDone()
    self.isSpellOnCooldown=false
    self.cooldown:SetScript("OnCooldownDone",nil)
    self:UpdateEnabledState()
end
function button:UpdateCooldown()
    if not self.registered then
        self:OnCooldownDone()
        self.cooldown:Clear()
        return
    end
    ActionButton_UpdateCooldown(self)
    self.isSpellOnCooldown=self.cooldown:IsShown()
    self.cooldown:SetScript("OnCooldownDone",self.isSpellOnCooldown and GenerateClosure(self.OnCooldownDone,self) or nil)
    self:UpdateEnabledState()
end
function button:UpdateWatchCooldownState()
    if self.showCooldown and self:IsShown() and not self.registered then
        self:RegisterEvent("SPELL_UPDATE_COOLDOWN")
        self.registered=true
    elseif self.registered then
        self:UnregisterEvent("SPELL_UPDATE_COOLDOWN")
        self.registered=false
    end
    self:UpdateCooldown()
end
function button:OnShow() self:UpdateWatchCooldownState() end
button.OnHide=button.OnShow
function button:OnEvent(event,id,base)
    if event=="SPELL_UPDATE_COOLDOWN" and (id==self.spellID or base==self.spellID) then self:UpdateCooldown() end
end
function button:Setup(container,info)
    UIWidgetTemplateTooltipFrameMixin.Setup(self,container)
    self.spellID,self.enabledState=info.spellID,info.enabledState
    local types=Enum.UIWidgetSpellButtonCooldownType
    self.disableOnCooldown=info.cooldownType==types.ShowCooldownAndDisableOnCooldown
    self.showCooldown=self.disableOnCooldown or info.cooldownType==types.ShowCooldown
    self:SetTooltip(info.tooltip)
    self.Icon:SetAtlas(self:GetIconAtlasName(info))
    self:UpdateWatchCooldownState()
    self:UpdateEnabledState()
end
bind("UIWidgetBaseButtonTemplateMixin",button)

local inv=Enum.InventoryType
local lootIcons={[inv.IndexEquipablespellOffensiveType]="offensive",[inv.IndexEquipablespellUtilityType]="utility",[inv.IndexNonEquipType]="item"}
function spell:UpdateTypeIcon()
    if self.TypeIcon then self.TypeIcon:Hide() end
    local parent=self:GetParent()
    local unit=parent and parent.attachedUnit
    local world=unit and C_WorldLootObject.IsWorldLootObject(unit)
    local info=unit and C_WorldLootObject.GetWorldLootObjectInfo(unit)
    if not world or not info then
        self:UnregisterEvent("WORLD_LOOT_OBJECT_INFO_UPDATED")
        self:UnregisterEvent("PLAYER_EQUIPED_SPELLS_CHANGED")
        return
    end
    self:RegisterEvent("WORLD_LOOT_OBJECT_INFO_UPDATED")
    if info.inventoryType==inv.IndexNonEquipType then self:UnregisterEvent("PLAYER_EQUIPED_SPELLS_CHANGED")
    else self:RegisterEvent("PLAYER_EQUIPED_SPELLS_CHANGED") end
    local icon=info.atMaxQuality and "fullyupgraded" or info.isUpgrade and "upgrade" or lootIcons[info.inventoryType]
    if icon then
        local t=self:CreateTexture(nil,"OVERLAY")
        self.TypeIcon=t
        t:SetDrawLayer("OVERLAY",3)
        t:SetPoint("CENTER",self,"TOPLEFT",5,-5)
        t:SetAtlas("plunderstorm-icon-"..icon,true)
        t:SetScale(.5)
    end
    self:DesaturateHierarchy(info.atMaxQuality and 1 or 0)
end
function spell:OnEvent(event)
    if event=="WORLD_LOOT_OBJECT_INFO_UPDATED" then self:UpdateTypeIcon()
    elseif event=="PLAYER_EQUIPED_SPELLS_CHANGED" then
        self.updateTimeRemaining=1
        self:SetScript("OnUpdate",self.OnUpdate)
    elseif event=="COLOR_OVERRIDE_UPDATED" or event=="COLOR_OVERRIDES_RESET" then self:SetIconAndBorderDisplay() end
end
function spell:ShouldContinueOnUpdate() return self.updateTimeRemaining and self.updateTimeRemaining>0 end
function spell:OnUpdate(dt)
    if self.updateTimeRemaining and self.updateTimeRemaining>=0 then
        self.updateTimeRemaining=self.updateTimeRemaining-dt
        self:UpdateTypeIcon()
    end
    if not self:ShouldContinueOnUpdate() then self:SetScript("OnUpdate",nil) end
end
local function clearEvents(self)
    if self.colorOverrideEventsRegistered then
        self:UnregisterEvent("COLOR_OVERRIDE_UPDATED")
        self:UnregisterEvent("COLOR_OVERRIDES_RESET")
        self.colorOverrideEventsRegistered=false
    end
end
function spell:OnReset()
    self:ClearOverrideNormalFontColor()
    self.Border:SetVertexColor(WHITE_FONT_COLOR:GetRGB())
    if self.effectController then self.effectController:CancelEffect(); self.effectController=nil end
    clearEvents(self)
end
bind(nil,{UIWidgetBaseSpellPoolOnReset=function(pool)
    for frame in pool:EnumerateActive() do frame:OnReset(); pool:Release(frame) end
end})
function spell:SetMouse(disable)
    self:EnableMouse(((self.tooltip and self.tooltip~="") or self.spellID) and not disable)
    self:SetMouseClickEnabled(false)
end
function spell:OnEnter()
    if self.tooltip and self.tooltip~="" then UIWidgetTemplateTooltipFrameMixin.OnEnter(self); return end
    local parent=self:GetParent()
    local unit=parent and parent.attachedUnit
    if unit then self:SetTooltipOwner() end
    if not unit or not EmbeddedItemTooltip:SetWorldLootObject(unit) then
        self:SetTooltipOwner()
        EmbeddedItemTooltip:SetSpellByID(self.spellID,false,true)
    end
    EmbeddedItemTooltip:Show()
end
local size,kind,c,q=Enum.WidgetIconSizeType,Enum.SpellDisplayIconDisplayType,Enum.SpellDisplayBorderColor,Enum.ItemQuality
local sizes={[size.Small]=24,[size.Medium]=30,[size.Large]=36,[size.Standard]=28}
local colors={[c.Black]=BLACK_FONT_COLOR,[c.White]=WHITE_FONT_COLOR,[c.Red]=RED_FONT_COLOR,[c.Yellow]=YELLOW_FONT_COLOR,
    [c.Orange]=ORANGE_FONT_COLOR,[c.Purple]=EPIC_PURPLE_COLOR,[c.Green]=GREEN_FONT_COLOR,[c.Blue]=RARE_BLUE_COLOR}
local qualities={[c.White]=q.Common,[c.Green]=q.Uncommon,[c.Blue]=q.Rare,[c.Purple]=q.Epic,[c.Orange]=q.Legendary}
local function anchor(self,d)
    self.Border:SetPoint("TOPLEFT",self.Icon,-d,d)
    self.Border:SetPoint("BOTTOMRIGHT",self.Icon,d,-d)
end
function spell:SetIconAndBorderDisplay()
    local info=self.spellInfo
    if not info then return end
    local parent=self:GetParent()
    local unit=parent and parent.attachedUnit
    local world=unit and C_WorldLootObject.IsWorldLootObject(unit)
    if world and not self.colorOverrideEventsRegistered then
        self:RegisterEvent("COLOR_OVERRIDE_UPDATED")
        self:RegisterEvent("COLOR_OVERRIDES_RESET")
        self.colorOverrideEventsRegistered=true
    elseif not world then clearEvents(self) end
    local border,icon=self.Border,self.Icon
    local has=border:IsShown()
    local data=C_Spell.GetSpellInfo(info.spellID)
    icon:SetTexture(data and data.iconID or [[Interface\Icons\INV_Misc_QuestionMark]])
    icon:SetDesaturated(info.enabledState==Enum.WidgetEnabledState.Disabled)
    icon:SetSize(sizes[info.iconSizeType],sizes[info.iconSizeType])
    border:ClearAllPoints()
    anchor(self,0)
    self:UpdateTypeIcon()
    local buff,circle=info.iconDisplayType==kind.Buff,info.iconDisplayType==kind.Circular
    local lookup=ColorManager.GetAtlasDataForSpellDisplayColor
    local atlas=lookup and lookup(qualities[info.borderColor]) or {}
    if info.borderColor~=c.None then
        if buff and world and atlas.atlas then
            border:SetAtlas(atlas.atlas,true)
            local rgb=atlas.overrideColor
            if rgb then border:SetVertexColor(rgb.r,rgb.g,rgb.b) end
            anchor(self,4)
            has=true
        elseif not has and (buff or circle) then
            border:SetAtlas(buff and "dressingroom-itemborder-small-white" or self.textureKit or "Artifacts-PerkRing-Final",false)
            border:SetVertexColor(WHITE_FONT_COLOR:GetRGB())
            if circle then border:ClearAllPoints(); anchor(self,self.textureKit=="itembelt-frame" and 4 or 0) end
            has=true
        end
    end
    if not has then border:SetAtlas("UI-Frame-IconBorder",false) end
    local show=buff or circle and has
    if info.tint==Enum.SpellDisplayTint.Red then
        icon:SetVertexColor(1,0,0)
        if show then border:SetVertexColor(1,0,0) end
    elseif info.tint==Enum.SpellDisplayTint.None then
        icon:SetVertexColor(WHITE_FONT_COLOR:GetRGB())
        if show and not world or not atlas.atlas then border:SetVertexColor((colors[info.borderColor] or WHITE_FONT_COLOR):GetRGB()) end
    end
    border:SetShown(show)
end
local regions={Border={formatString="%s-frame",setVisibility=true,useAtlasSize=true},
    AmountBorder={formatString="%s-amount",setVisibility=true,useAtlasSize=true}}
function spell:Setup(container,info,width,kit,loc)
    self.spellInfo,self.textureKit=info,kit
    UIWidgetTemplateTooltipFrameMixin.Setup(self,container,loc)
    SetupTextureKitsFromRegionInfo(kit,self,regions)
    self.StackCount:ClearAllPoints()
    if self.AmountBorder:IsShown() then self.StackCount:SetPoint("CENTER",self.AmountBorder)
    else self.StackCount:SetPoint("BOTTOMRIGHT",self.Icon,-2,2) end
    self:SetIconAndBorderDisplay()
    local w,h=self.Icon:GetSize()
    local tw=math.max(width-w,0)
    self.Text:SetWidth(tw)
    self.Text:SetHeight(0)
    local show=info.textShownState==Enum.SpellDisplayTextShownStateType.Shown
    self.Text:SetShown(show)
    if show then
        local data=C_Spell.GetSpellInfo(info.spellID)
        self.Text:Setup(info.text=="" and data and data.name or info.text,info.textFontType,info.textSizeType,info.enabledState,info.hAlignType)
        if tw==0 then tw=self.Text:GetWidth() end
        w=w+5
        if self.Text:GetHeight()<h then self.Text:SetHeight(h) end
    end
    if info.stackDisplay>0 then self.StackCount:Show(); self.StackCount:SetText(info.stackDisplay)
    else self.StackCount:Hide(); self.AmountBorder:Hide() end
    self.DebuffBorder:SetShown(info.iconDisplayType==kind.Debuff)
    self.IconMask:SetShown(info.iconDisplayType~=kind.Circular)
    self.CircleMask:SetShown(info.iconDisplayType==kind.Circular)
    self.EarnedCheck:SetShown(info.showAsEarned)
    local height=math.max(h,self.Text:GetHeight())
    self:SetEnabledState(info.enabledState)
    self.spellID=info.spellID
    self:SetTooltip(info.tooltip)
    self:SetWidth(math.max(w+tw,1))
    self:SetHeight(math.max(height,1))
end
bind("UIWidgetBaseSpellTemplateMixin",spell)
