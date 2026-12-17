-- Blizzard_ActionBar/Shared/PetActionBar.lua
local st,installed,era=...
local function bind(name,methods)
    local t=rawget(_G,name)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_petbar.lua"
            installed[#installed+1]=path
        end
    end
end

local bar,button={},{}
local function slots() return NUM_PET_ACTION_SLOTS or 10 end
function bar:ClearPetActionHighlightMarks() PET_ACTION_HIGHLIGHT_MARKS={} end
function bar:UpdatePetActionHighlightMarks(action)
    local indices=C_ActionBar.GetPetActionPetBarIndices(action)
    if not indices then return self:ClearPetActionHighlightMarks() end
    PET_ACTION_HIGHLIGHT_MARKS={}
    for k,i in pairs(indices) do PET_ACTION_HIGHLIGHT_MARKS[i]=k end
end
function bar:OnHide()
    self.mode="none"
    for i=1,slots() do
        local b=self.actionButtons[i]
        if b.spellDataLoadedCancelFunc then
            b.spellDataLoadedCancelFunc()
            b.spellDataLoadedCancelFunc=nil
        end
    end
end
local refresh={PLAYER_CONTROL_LOST=true,PLAYER_CONTROL_GAINED=true,PLAYER_FARSIGHT_FOCUS_CHANGED=true,
    PET_BAR_UPDATE_USABLE=true,PLAYER_TARGET_CHANGED=true,PLAYER_MOUNT_DISPLAY_CHANGED=true}
function bar:OnLoad()
    for event in pairs(refresh) do self:RegisterEvent(event) end
    for _,event in ipairs({"UNIT_PET","UNIT_FLAGS","PET_BAR_UPDATE","PET_BAR_UPDATE_COOLDOWN","PET_UI_UPDATE","UPDATE_VEHICLE_ACTIONBAR"}) do
        self:RegisterEvent(event)
    end
    self:RegisterUnitEvent("UNIT_AURA","pet")
    self:Update()
    if PetHasActionBar() then self:Show() self:LockPetActionBar() end
end
function bar:OnEvent(event,unit)
    if event=="PET_BAR_UPDATE" or event=="UNIT_PET" and unit=="player" or event=="PET_UI_UPDATE" or event=="UPDATE_VEHICLE_ACTIONBAR" then
        if PetHasActionBar() and UnitIsVisible("pet") then
            self:Update()
            self:Show()
            self:LockPetActionBar()
            self:UpdateShownButtons()
        else
            self:UnlockPetActionBar()
            self:Hide()
        end
    elseif refresh[event] then self:Update(self)
    elseif (event=="UNIT_FLAGS" or event=="UNIT_AURA") and unit=="pet" then self:Update()
    elseif event=="PET_BAR_UPDATE_COOLDOWN" then self:UpdateCooldowns() end
end
function bar:OnUpdate(elapsed)
    if self.slideTimer and self.slideTimer<self.timeToSlide then
        self.completed=nil
        self.slideTimer=self.slideTimer+elapsed
    else
        self.completed=1
        if self.mode=="hide" then self:Hide() end
        self.mode="none"
    end
    if self.rangeTimer then
        self.rangeTimer=self.rangeTimer-elapsed
        if self.rangeTimer<=0 then
            for i=1,slots() do
                local checks,inRange=select(8,GetPetActionInfo(i))
                ActionButton_UpdateRangeIndicator(self.actionButtons[i],checks,inRange)
            end
            self.rangeTimer=TOOLTIP_UPDATE_TIME or .2
        end
    end
end
local function updateButton(b,i)
    local name,texture,token,active,allowed,enabled,id=GetPetActionInfo(i)
    if token then
        b.icon:SetTexture(_G[texture])
        b.tooltipName=_G[name]
    else
        b.icon:SetTexture(texture)
        b.tooltipName=name
    end
    b.isToken=token
    if id then
        local spell=Spell:CreateFromSpellID(id)
        b.spellDataLoadedCancelFunc=spell:ContinueWithCancelOnSpellLoad(function()
            b.tooltipSubtext=spell:GetSpellSubtext()
        end)
    end
    local attack=active and IsPetAttackAction(i)
    if attack then b:StartFlash() else b:StopFlash() end
    if active then b:GetCheckedTexture():SetAlpha(attack and .5 or 1) end
    b:SetChecked(not not active)
    b.AutoCastOverlay:SetShown(allowed)
    b.AutoCastOverlay:ShowAutoCastEnabled(enabled)
    if texture then
        local v=GetPetActionSlotUsable(i) and 1 or .4
        b.icon:SetVertexColor(v,v,v)
        b.icon:Show()
    else b.icon:Hide() end
end
function bar:Update()
    for i=1,slots() do
        local b=self.actionButtons[i]
        if era then updateButton(b,i) else b:UpdateButtonState() end
        local mark
        if PET_ACTION_HIGHLIGHT_MARKS then mark=PET_ACTION_HIGHLIGHT_MARKS[i] end
        SharedActionButton_RefreshSpellHighlight(b,mark)
    end
    self:UpdateCooldowns()
    if not PetHasActionBar() then self:Hide() end
    self.rangeTimer=-1
end
function bar:UpdateCooldowns()
    for i=1,slots() do
        local b=self.actionButtons[i]
        local start,duration,enable=GetPetActionCooldown(i)
        CooldownFrame_Set(b.cooldown,start,duration,enable)
        if GameTooltip:GetOwner()==b then b:OnEnter(b) end
    end
end
function bar:PetActionButtonDown(id)
    local b=self.actionButtons[id]
    if b:GetButtonState()=="NORMAL" then b:SetButtonState("PUSHED") end
    if GetCVarBool("ActionButtonUseKeyDown") then CastPetAction(id) end
end
function bar:PetActionButtonUp(id)
    local b=self.actionButtons[id]
    if b:GetButtonState()=="PUSHED" then
        b:SetButtonState("NORMAL")
        if not GetCVarBool("ActionButtonUseKeyDown") then CastPetAction(id) end
    end
end
function bar:LockPetActionBar() self.locked=1 end
function bar:UnlockPetActionBar() self.locked=nil end
function bar:ShouldShowBackgroundArt()
    local setting=Enum.EditModeActionBarSetting
    return MainMenuBar:IsShown() and self:IsInDefaultPosition() and self:IsSystemSettingDefault(setting.Orientation)
        and self:IsSystemSettingDefault(setting.NumRows) and self:IsSystemSettingDefault(setting.IconSize)
        and self:IsSystemSettingDefault(setting.IconPadding)
end
function bar:SetBackgroundArtShown(shown)
    for _,tex in ipairs(self.BackgroundArtTextures or {}) do tex:SetShown(shown) end
end
function bar:GamepadModeVisibilityHandler(visible)
    self:HideBase()
    EventRegistry:TriggerEvent("PetActionBar.GamepadVisibilityHandler",visible)
end

function button:PetActionButtonMixin_OnLoad()
    SmallActionButtonMixin.SmallActionButtonMixin_OnLoad(self)
    self:RegisterForDrag("LeftButton","RightButton")
    self:RegisterForClicks("AnyUp")
    self:RegisterEvent("UPDATE_BINDINGS")
    self:RegisterEvent("GAME_PAD_ACTIVE_CHANGED")
    self:SetHotkeys()
    self.cooldown:SetSwipeColor(0,0,0)
end
function button:PetActionButtonMixin_OnEvent(event)
    if event=="UPDATE_BINDINGS" or event=="GAME_PAD_ACTIVE_CHANGED" then self:SetHotkeys() end
end
function button:PetActionButtonMixin_PreClick() self:SetChecked(false) end
function button:PetActionButtonMixin_OnClick(key,down)
    QuickKeybindButtonTemplateMixin.QuickKeybindButtonOnClick(self,key,down)
    if KeybindFrames_InQuickKeybindMode() then return end
    if IsModifiedClick() and IsModifiedClick("PICKUPACTION") then PickupPetAction(self:GetID())
    elseif key=="LeftButton" then CastPetAction(self:GetID())
    else TogglePetAutocast(self:GetID()) end
end
local function pickup(b)
    b:SetChecked(false)
    PickupPetAction(b:GetID())
    PetActionBar:Update()
end
function button:PetActionButtonMixin_OnDragStart()
    BaseActionButtonMixin.BaseActionButtonMixin_OnDragStart(self)
    if not Settings.GetValue("lockActionBars") or IsModifiedClick("PICKUPACTION") then pickup(self) end
end
function button:PetActionButtonMixin_OnReceiveDrag()
    if GetCursorInfo()=="petaction" then pickup(self) end
end
function button:PetActionButtonMixin_OnEnter()
    BaseActionButtonMixin.BaseActionButtonMixin_OnEnter(self)
    QuickKeybindButtonTemplateMixin.QuickKeybindButtonOnEnter(self)
    if not self.tooltipName then return end
    if GetCVar("UberTooltips")=="0" and not KeybindFrames_InQuickKeybindMode() then
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        local binding=GetBindingText(GetBindingKey("BONUSACTIONBUTTON"..self:GetID()))
        local name=self.tooltipName
        if binding and binding~="" then name=name..NORMAL_FONT_COLOR_CODE.." ("..binding..")"..FONT_COLOR_CODE_CLOSE end
        GameTooltip:SetText(name,1,1,1)
        if self.tooltipSubtext then GameTooltip:AddLine(self.tooltipSubtext,.5,.5,.5,true) end
        GameTooltip:Show()
        self.UpdateTooltip=nil
    else
        GameTooltip_SetDefaultAnchor(GameTooltip,self)
        self.UpdateTooltip=GameTooltip:SetPetAction(self:GetID()) and self.OnEnter or nil
    end
end
function button:PetActionButtonMixin_OnLeave()
    QuickKeybindButtonTemplateMixin.QuickKeybindButtonOnLeave(self)
    BaseActionButtonMixin.BaseActionButtonMixin_OnLeave(self)
    GameTooltip:Hide()
end
function button:PetActionButtonMixin_OnUpdate(elapsed)
    if not self:IsFlashing() then return end
    local left=self.flashtime-elapsed
    if left<=0 then
        local period=ATTACK_BUTTON_FLASH_TIME or .4
        left=period+(-left>=period and 0 or left)
        self.Flash:SetShown(not self.Flash:IsShown())
    end
    self.flashtime=left
end
function button:SetHotkeys()
    local text=GetBindingText(GetBindingKey("BONUSACTIONBUTTON"..self:GetID()),true)
    if text=="" then self.HotKey:SetText(RANGE_INDICATOR) self.HotKey:Hide()
    else self.HotKey:SetText(text) self.HotKey:Show() end
end
function button:StartFlash() self.flashing,self.flashtime=true,0 end
function button:StopFlash() self.flashing=false self.Flash:Hide() end
function button:IsFlashing() return self.flashing end
function button:HasAction() return GetPetActionInfo(self.index) end
function button:GetActionButtonInfo()
    local name,texture,token,active,allowed,enabled,id=GetPetActionInfo(self.index)
    return {name=name,texture=texture,isToken=token,isActive=active,autoCastAllowed=allowed,autoCastEnabled=enabled,id=id}
end
function button:UpdateButtonState() updateButton(self,self:GetID()) end
bind("PetActionBarMixin",bar)
bind("PetActionButtonMixin",button)
if not era then
    button.HasAction=nil -- Gamepad overrides this in fake_padbuttons.lua.
    bind("GamepadActionBarPetButtonMixin",button)
end
