-- Forever Blizzard_GamepadActionBars/ActionBarButton.lua
local st,installed=...
local function bind(name,methods)
    local t=rawget(_G,name)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_padbuttons.lua"
            installed[#installed+1]=path
        end
    end
end

local base,fly,standard,pet={},{},{},{}
local function ignore() end
local function anchor(region,inset,parent)
    region:ClearAllPoints()
    if inset then
        region:SetPoint("TOPLEFT",inset,-inset)
        region:SetPoint("BOTTOMRIGHT",-inset,inset)
    else region:SetAllPoints(parent) end
end
local square,circle="gamepad-actionbar-squareslot-","gamepad-actionbar-circleslot-"
local directions={"left","up","right","down"}
local letters={"x","y","b","a"}
local symbols={Generic=letters,Letters=letters,Shapes={"square","triangle","circle","cross"},Reverse={"y","x","a","b"}}
function base:UpdateEmptySlotBackgroundTexture()
    local set=InputDeviceIconSetManager:GetActiveInputDeviceIconSet()
    local i=self.buttonIndexOnActionBar
    local atlas
    if self.activeButtonShape=="Square" and directions[i] then
        atlas=square.."generic-dpad"..directions[i].."-normal"
    elseif self.activeButtonShape=="Circle" and symbols[set][i-4] then
        atlas=circle..(set=="Shapes" and "ps-" or "xbox-")..symbols[set][i-4].."-normal"
    end
    self.SlotArt:SetAtlas(atlas)
end
function base:ApplyGamepadAOETargetAnchorPoints()
    local t=self.TargetReticleAnimFrame
    anchor(t)
    anchor(t.Base)
    anchor(t.Highlight,-7)
    anchor(t.Mask,-5)
end
function base:UpdateInterruptHighlightAnimAnchors()
    local h,highlight=self:GetHeight(),self.InterruptDisplay.Highlight
    highlight.HighlightTexture:SetPoint("CENTER",0,h)
    highlight.AnimIn.Translation:SetOffset(0,-2.5*h)
end
function base:ApplyGamepadInterruptAnchorPoints()
    local d,round=self.InterruptDisplay,self.activeButtonShape=="Circle"
    anchor(d.Base.Base)
    anchor(d.Base,round and 3 or 1)
    anchor(d.Highlight)
    anchor(d.Highlight.Mask,round and -3 or -4)
    self:UpdateInterruptHighlightAnimAnchors()
end
function base:UpdateAutoCastAnchors() anchor(self.AutoCastOverlay.Mask,self.collapsed and -2 or -4) end
function base:OnLoad()
    self.buttonIndexOnActionBar=1
    self.SlotBackground:Hide()
    self:ApplyGamepadAOETargetAnchorPoints()
    self.activeButtonShape,self.collapsed="Square",false
    self.CooldownFlash:SetAlpha(0)
    local t=self.TargetReticleAnimFrame
    t.Highlight:SetAtlas("gamepad-actionbar-targeting-overlayglow")
    t:SetScript("OnHide",GenerateClosure(self.ClearPushedStateAfterAOETargeting,self))
    self.AutoCastOverlay.Shine:SetAtlas("gamepad-actionbar-petautocast-ants")
    anchor(self.AutoCastOverlay.Shine)
    self.SpellCastAnimFrame.SetupAnimAtlases=GenerateClosure(self.SetupCastingAnim,self)
    self.InterruptDisplay.Highlight.HighlightTexture:SetAtlas("gamepad-actionbar-interrupt-overlayglow")
end
local function shape(self,round)
    local prefix=round and circle or square
    self.IconMask:Hide()
    self.CircleMask:SetShown(round)
    self.CircleShadow:SetShown(round)
    self.SquareMask:SetShown(not round)
    self.SquareShadow:SetShown(not round)
    self.activeButtonShape=round and "Circle" or "Square"
    self:UpdateEmptySlotBackgroundTexture()
    self:SetNormalAtlas(prefix.."border-normal")
    self:SetPushedAtlas(prefix.."border-pressed")
    self.HighlightTexture:SetAtlas(prefix.."border-hover")
    self:SetCheckedTexture(prefix.."border-selected")
    if round then self.cooldown:SetSwipeTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask") end
    self.SpellHighlightTexture:SetAtlas(prefix.."border-hover")
    self.Border:SetAtlas(round and circle.."iconframe-border" or "UI-HUD-ActionBar-IconFrame-Border")
    self.TargetReticleAnimFrame.Base:SetAtlas(prefix.."aoetarget")
    self.TargetReticleAnimFrame.Mask:SetAtlas(prefix.."aoetarget-mask")
    self.castingAnimTextureSetupFunc=round and self.SetCircleCastingTextures or self.SetSquareCastingTextures
    self.InterruptDisplay.Base.Base:SetAtlas(prefix.."interrupt")
    self.InterruptDisplay.Highlight.Mask:SetAtlas(prefix..(round and "interrupt-mask" or "interrupt_mask"))
    self:ApplyGamepadInterruptAnchorPoints()
    self.AutoCastOverlay.Corners:SetAtlas(prefix.."petautocastcorners")
    anchor(self.AutoCastOverlay.Corners,round and 3 or 4)
    self.AutoCastOverlay.Mask:SetAtlas(prefix.."petautocast-mask")
end
function base:SetShapeToCircle() shape(self,true) end
function base:SetShapeToSquare() shape(self,false) end
function base:UpdateButtonArtAnchoring()
    for _,key in ipairs({"Flash","Border","NewActionTexture","SpellHighlightTexture","NormalTexture",
        "PushedTexture","HighlightTexture","CheckedTexture"}) do anchor(self[key],nil,self) end
    anchor(self.AutoCastOverlay)
end
function base:UpdateButtonArt()
    self:UpdateButtonArtAnchoring()
    self:SetShapeToSquare()
end
local function casting(self,prefix,channel)
    local fill,burst=self.SpellCastAnimFrame.Fill,self.SpellCastAnimFrame.EndBurst
    fill.FillMask:SetAtlas(prefix==circle and "CircleMask" or "UI-HUD-ActionBar-IconFrame-Mask")
    burst.EndMask:SetAtlas(prefix.."castend-mask")
    local kind=channel and "channel" or "casting"
    fill.InnerGlowTexture:SetAtlas(prefix..kind,true)
    fill.CastFill:SetAtlas("gamepad-hud-actionbar-"..(channel and "channel" or "cast").."-fill")
    burst.GlowRing:SetAtlas("gamepad-hud-actionbar-"..kind.."-complete-glow")
end
function base:SetCircleCastingTextures(channel) casting(self,circle,channel) end
function base:SetSquareCastingTextures(channel) casting(self,square,channel) end
function base:IsCollapsed() return self.collapsed end
function base:UpdateCastingAnimSizeAndPositioning(right)
    local round,small=self.activeButtonShape=="Circle",self:IsCollapsed()
    local w,h=self:GetWidth(),self:GetHeight()
    local fill,burst=self.SpellCastAnimFrame.Fill,self.SpellCastAnimFrame.EndBurst
    local size=(round and -8 or -6)+(small and 2 or 0)
    local function center(region,d)
        region:SetPoint("CENTER",self)
        region:SetSize(w+d,h+d)
    end
    center(fill.InnerGlowTexture,size)
    local x=right and w or -w
    fill.CastFill:SetPoint("CENTER",self,x,0)
    fill.CastingAnim.CastFillTranslation:SetOffset(-x,0)
    fill.CastFill:SetSize(w+size,h+size)
    center(fill.FillMask,round and -6 or 10)
    center(burst.EndMask,round and (small and 2 or 3) or (small and 11 or 17))
end
function base:SetupCastingAnim(_,channel)
    self:castingAnimTextureSetupFunc(channel)
    self:UpdateCastingAnimSizeAndPositioning(channel)
    self.isCastingAnimFillingFromRight=channel
end
local function collapse(self,value)
    self.collapsed=value
    self:UpdateCastingAnimSizeAndPositioning(self.isCastingAnimFillingFromRight)
    self:UpdateInterruptHighlightAnimAnchors()
    self:UpdateAutoCastAnchors()
end
function base:Collapse() collapse(self,true) end
function base:Expand() collapse(self,false) end
function base:SetActionBarParent(bar) self.parentActionBar=bar end
function base:GetActionBarParent() return self.parentActionBar end
function base:SetButtonIndexOnActionBar(i) self.buttonIndexOnActionBar=i end
function base:ClearPushedStateAfterAOETargeting() self:SetButtonState("NORMAL") end
function base:ApplyPressedStyle(pressed)
    if self.ApplyExtraButtonStylesForState and not (self.clickedUsingMouse and pressed) then
        self:ApplyExtraButtonStylesForState(pressed and "PUSHED" or "NORMAL")
    end
end
function base:RefreshRange(checks,inRange)
    local show=checks and (not self.isGamepadPossessBarButton or UnitExists("target"))
    self.RangeIndicator:SetShown(show)
    if show then self.RangeIndicator:SetVertexColor((inRange and ACTIONBAR_HOTKEY_FONT_COLOR or RED_FONT_COLOR):GetRGB()) end
    if self.ButtonIcon then
        if show and inRange then self.ButtonIcon:SetPressable() else self.ButtonIcon:SetDisabled() end
    end
end
function base:DisableGameplayFeedback()
    for _,f in ipairs({self.SpellCastAnimFrame,self.InterruptDisplay,self.Flash,self.RangeIndicator,self.Border,self.AutoCastOverlay}) do
        f:Hide()
        f.SetShown=function() f:Hide() end
        f.Show=ignore
    end
    self.icon:SetVertexColor(1,1,1)
    self.icon.SetVertexColor=ignore
end
bind("GamepadActionBarButtonMixin",base)

function fly:OnLoad() self.flyoutArrowAngleRads=0 end
function fly:HandleFlyoutClickOverride(button,down)
    if not self.isFlyoutAction then return false end
    local id=self:GetSingleSpellID()
    if down then
        if not id then self.popup:Toggle(self,self.flyoutID,true,0,false,nil)
        elseif C_Spell.IsActiveSpell(id) then C_Spell.CancelSpellByID(id)
        else CastSpellByID(id) end
    end
    return true
end
function fly:OnPopupToggled()
    if self:IsPopupOpen() then self:OnFlyoutOpened() else self:OnFlyoutClosed() end
end
function fly:OnFlyoutOpened()
    local owner=self.parentActionBar and self.parentActionBar.pagingUnitOwner
    if owner then owner:OnFlyoutOpened(self) end
    self:UpdateArrowPosition()
end
function fly:OnFlyoutClosed()
    local owner=self.parentActionBar and self.parentActionBar.pagingUnitOwner
    if owner then owner:OnFlyoutClosed() end
    self:SetArrowRotationRadians(0)
end
function fly:GetArrowRotation() return math.deg(self.flyoutArrowAngleRads) end
function fly:UpdateArrowPosition()
    self.Arrow:ClearAllPoints()
    if self:IsPopupOpen() then
        local r,a=self:GetSize()/2+self.openArrowOffset,self.flyoutArrowAngleRads
        self.Arrow:SetPoint("CENTER",r*math.sin(a),r*math.cos(a))
    else self.Arrow:SetPoint("TOP",0,self.closedArrowOffset) end
end
function fly:UpdateArrowRotation() self.Arrow:SetRotation(-self.flyoutArrowAngleRads) end
function fly:SetArrowRotationRadians(angle)
    self.flyoutArrowAngleRads=angle
    self:UpdateArrowPosition()
    self:UpdateArrowRotation()
end
function fly:UpdateFlyoutPopup()
    if not self.isFlyoutAction or self:GetSingleSpellID() then self:ClearPopup()
    else self:SetPopup(GamepadSpellFlyout or SpellFlyout) end
end
function fly:EnumFlyoutSlotInfo(known)
    local _,_,n=GetFlyoutInfo(self.flyoutID)
    local i=0
    return function()
        while i<n do
            i=i+1
            local spell,id,learned,name,spec=GetFlyoutSlotInfo(self.flyoutID,i)
            if learned or not known then return spell,id,learned,name,spec end
        end
    end
end
function fly:UpdateCount()
    if not self.isFlyoutAction then return ActionBarActionButtonMixin.UpdateCount(self) end
    local count
    for _,id in self:EnumFlyoutSlotInfo(true) do
        if not C_Spell.IsConsumableSpell(id) then count=nil break end
        count=count or C_Spell.GetSpellDisplayCount(id,self.maxDisplayCount)
    end
    self.Count:SetText(count or "")
end
function fly:UpdateState()
    local id=self:GetSingleSpellID()
    if id then self:SetChecked(C_Spell.IsActiveSpell(id)) else ActionBarActionButtonMixin.UpdateState(self) end
end
function fly:UpdateUsable(action,usable,costly,locked)
    if self.isFlyoutAction then
        usable,costly,locked=false,true,true
        for _,id in self:EnumFlyoutSlotInfo(true) do
            if not usable or costly then
                local ok,expensive=C_Spell.IsSpellUsable(id)
                usable,costly=usable or ok,costly and expensive
            end
            locked=locked and C_LevelLink.IsSpellLocked(id)
        end
    end
    ActionBarActionButtonMixin.UpdateUsable(self,action,usable,costly,locked)
end
function fly:CalculateAction(button)
    if self.pageUnitSlotID and GamepadActionBarBindingUtil.IsReservedPageUnitSlotID(self.pageUnitSlotID) then return 0 end
    return SecureActionButtonMixin.CalculateAction(self,button)
end
function fly:UpdateAction(force)
    local action=self:CalculateAction()
    if not force and action==self.action then return end
    local kind,id
    if action then kind,id=GetActionInfo(action) end
    self:UpdateFlyoutActionInfo(kind=="flyout",kind=="flyout" and id or nil)
    ActionBarActionButtonMixin.UpdateAction(self,force)
end
function fly:UpdateFlyoutActionInfo(enabled,id)
    if self.isFlyoutAction~=enabled then
        for _,e in ipairs({"BAG_UPDATE","SPELL_FLYOUT_UPDATE","SPELL_UPDATE_COOLDOWN","UNIT_AURA","UNIT_POWER_UPDATE"}) do
            if self.isFlyoutAction then self:UnregisterEvent(e)
            elseif e:match("^UNIT_") then self:RegisterUnitEvent(e,"player")
            else self:RegisterEvent(e) end
        end
    end
    self.isFlyoutAction,self.flyoutID=enabled,id
    self:CacheFlyoutSpellInfo()
end

-- Each spell has one listener per client. Changing flyouts cancels only the button's callback.
local requested,waiting={},{}
local function loaded(id)
    local finished={}
    for ids in pairs(waiting) do
        for i,v in ipairs(ids) do if v==id then table.remove(ids,i) break end end
        if #ids==0 then finished[#finished+1]=ids end
    end
    for _,ids in ipairs(finished) do
        local update=waiting[ids]
        waiting[ids]=nil
        update()
    end
end
function fly:CacheFlyoutSpellInfo()
    if self.flyoutSpellInfoRequest then waiting[self.flyoutSpellInfoRequest]=nil end
    self.flyoutSpellInfoRequest,self.spellID=nil,nil
    if not self.isFlyoutAction then return end
    local ids,n={},0
    for _,id,known in self:EnumFlyoutSlotInfo(false) do
        if known then
            n=n+1
            self.spellID=n==1 and id or nil
        end
        if not requested[id] then
            requested[id]=true
            SpellEventListener:AddCallback(id,GenerateClosure(loaded,id))
            ids[#ids+1]=id
        end
    end
    if #ids>0 then
        waiting[ids]=GenerateClosure(self.Update,self)
        self.flyoutSpellInfoRequest=ids
    end
end
function fly:GetSingleSpellID() return self.isFlyoutAction and self.spellID or nil end
function fly:GetActiveSpellID()
    if self.isFlyoutAction then
        for _,id in self:EnumFlyoutSlotInfo(true) do if C_Spell.IsActiveSpell(id) then return id end end
    end
end
function fly:OnEvent(event,...)
    ActionBarActionButtonMixin.OnEvent(self,event,...)
    local value=...
    if event=="UNIT_AURA" and value=="player" then
        self:UpdateFlyoutActionIcon()
        self:UpdateState()
    elseif event=="UNIT_POWER_UPDATE" then self:UpdateUsable()
    elseif event=="SPELL_FLYOUT_UPDATE" and self.isFlyoutAction and self.flyoutID==value then self:UpdateAction(true)
    elseif event=="SPELL_UPDATE_COOLDOWN" then self:UpdateCooldown(...)
    elseif event=="BAG_UPDATE" then
        self:UpdateCount()
        self:UpdateUsable()
    elseif event=="UPDATE_SHAPESHIFT_FORM" then self:UpdateFlyoutActionIcon() end
end
function fly:Update(...)
    ActionBarActionButtonMixin.Update(self,...)
    self:UpdateFlyoutActionIcon()
end
function fly:UpdateCooldown(spell)
    local id=self:GetSingleSpellID()
    if not id or id==spell then ActionButton_UpdateCooldown(self) end
end
function fly:SetTooltip()
    local id=self:GetSingleSpellID()
    if id then
        GameTooltip:Show()
        GameTooltip_SetDefaultAnchor(GameTooltip,self)
        GameTooltip:SetSpellByID(id)
    else ActionBarActionButtonMixin.SetTooltip(self) end
end
function fly:UpdateFlyoutActionIcon()
    if not self.isFlyoutAction then return end
    local id=self:GetSingleSpellID() or self:GetActiveSpellID()
    self.icon:SetTexture(id and C_Spell.GetSpellTexture(id) or C_Flyout.GetFlyoutTexture(self.flyoutID))
end
function fly:ReapplyStyle()
    local bar=self.parentActionBar
    if bar then
        if bar.actionBarScaledUp then bar:ExpandActionButtons() else bar:CollapseActionButtons() end
    end
end
bind("GamepadActionBarButtonFlyoutMixin",fly)

function standard:OnLoad()
    GamepadActionBarButtonFlyoutMixin.OnLoad(self)
    GamepadActionBarButtonMixin.OnLoad(self)
    ActionBarButtonMixin.ActionBarButtonMixin_OnLoad(self)
    self:SetAttribute("useOnKeyDown",true)
    self:SetAttribute("actionpage",1)
    self.SetButtonArt=ignore
end
function standard:OnEvent(event,...)
    GamepadActionBarButtonFlyoutMixin.OnEvent(self,event,...)
    if event=="ACTION_RANGE_CHECK_UPDATE" then
        local _,inRange,checks=...
        self:RefreshRange(checks,inRange)
    end
end
function standard:SetGamepadPageUnitSlotID(id) self.pageUnitSlotID=id end
function standard:GetGamepadPageUnitSlotID() return self.pageUnitSlotID end
function standard:UpdateWithStorageId(id)
    self:SetID(id or 0)
    self:UpdateAction(true)
end
function standard:UpdatePageableGamepadButtonAction(page)
    self:UpdateWithStorageId(GamepadActionBarBindingUtil.GetGamepadStorageSlotIndexFromPageAndPageUnitSlotID(page,self.pageUnitSlotID))
end
function standard:TriggerSecureClick(button,down)
    self:ApplyPressedStyle(down)
    local key=not self.clickedUsingMouse
    if not key and not down then self.clickedUsingMouse=false end
    if not self:HandleFlyoutClickOverride(button,down) then SecureActionButton_OnClick(self,button,down,key,true) end
end
function standard:OnMouseDown() self.clickedUsingMouse=true end
function standard:OnDragStart()
    ActionBarActionButtonMixin.OnDragStart(self)
    self.clickedUsingMouse=false
end
bind("GamepadActionBarStandardButtonMixin",standard)

function pet:HasAction() return GetPetActionInfo(self:GetID()) end
function pet:OnLoad()
    BaseActionButtonMixin.BaseActionButtonMixin_OnLoad(self)
    self:RegisterForDrag("LeftButton","RightButton")
    self:RegisterForClicks("AnyUp")
    self.cooldown:SetSwipeColor(0,0,0)
    GamepadActionBarButtonMixin.OnLoad(self)
    self.isGamepadPossessBarButton=true
end
function pet:OnClick(button,down)
    if IsModifiedClick() and IsModifiedClick("PICKUPACTION") then
        PickupPetAction(self:GetID())
        return
    elseif button=="LeftButton" and (down or self.clickedUsingMouse) then
        CastPetAction(self:GetID())
        self.clickedUsingMouse=false
    end
    self:ApplyPressedStyle(down)
end
pet.OnMouseDown=standard.OnMouseDown
function pet:OnDragStart()
    PetActionButtonMixin.PetActionButtonMixin_OnDragStart(self)
    self.clickedUsingMouse=false
end
bind("GamepadActionBarPetButtonMixin",pet)
