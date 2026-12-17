-- Blizzard_GamepadActionBars/{FlyoutRadial,SpellFlyoutRadial}.lua
local st,installed,era=...
local function bind(name,methods)
    local t=rawget(_G,name)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_padflyouts.lua"
            installed[#installed+1]=path
        end
    end
end
if era then return end

local function style(square)
    local base="gamepad-flyout-"..(square and "square" or "circular")
    local pet="gamepad-actionbar-"..(square and "square" or "circle").."slot-petautocast"
    local s={backgroundAtlas=base.."-base",autoCastCornersAtlas=pet.."corners",autoCastMaskAtlas=pet.."-mask",
        autoCastCornersOffset=square and 2 or 1,iconSize=36,pushedIconOffset=-2,pushedIconSize=33,
        offsetRadius=60,cardinalArrowOffset=square and 40 or 38,diagonalArrowOffset=square and 36 or 38}
    if not square then s.cooldownSwipeTexture="Interface\\CharacterFrame\\TempPortraitAlphaMask" end
    for key,suffix in pairs({backdrop="backdrop",disabled="disabled",down="down",downMask="down-mask",mask="mask",
        normal="normal",over="over",overOverlay="over-border",selected="selected",selectedOverlay="highlight"}) do
        s[key.."Atlas"]=base.."-slot-"..suffix
    end
    return s
end
local square,circle=style(true),style(false)
local segment=math.pi/4
local function offset(radius,i)
    local angle=(i-1)*segment
    return math.floor(radius*math.sin(angle)+.5),math.floor(radius*math.cos(angle)+.5)
end
local function center(region,...)
    region:ClearAllPoints()
    region:SetPoint("CENTER",...)
end

local fly={}
function fly:AttachToButton(b)
    local strata,level=self:GetFrameStrata(),self:GetFrameLevel()
    FlyoutPopupMixin.AttachToButton(self,b)
    b.Arrow:Hide()
    self.prevButtonParent=b:GetParent()
    self:SetParent(UIParent)
    self:SetFrameStrata(strata)
    self:SetFrameLevel(level)
    b:SetParent(self)
    center(self,UIParent,"BOTTOMLEFT",b:GetCenter())
    self.SelectionArrow:Hide()
    self.SelectionIndicator:Hide()
end
function fly:DetatchFromButton()
    local b=self.flyoutButton
    b.Arrow:Show()
    b:SetParent(self.prevButtonParent)
    FlyoutPopupMixin.DetatchFromButton(self)
    b:ReapplyStyle()
end
function fly:OnLoad()
    self.bindings=GamepadMode.CreateBindingGroup("GamepadFlyoutPopupBindings")
    self.bindings:AddAxisBinding(GAMEPAD_STICK_RIGHT,GenerateClosure(self.UpdateSelection,self))
    self.bindings:TreatAsCore()
end
function fly:OnShow()
    GamepadMode.ActivateBindingGroup(self.bindings)
    self:SetScript("OnGamePadButtonDown",self.OnGamePadButtonDown)
end
function fly:OnHide()
    self:SetScript("OnGamePadButtonDown",nil)
    GamepadMode.DeactivateBindingGroup(self.bindings)
    if self.selection then self:SetSelection(nil) end
end
function fly:OnGamePadButtonDown()
    if self:IsShown() then
        local owner=self.flyoutButton
        RunNextFrame(function() if self.flyoutButton==owner then self:Close() end end)
    end
    return true
end
function fly:UpdateLayout(owner)
    self.style=owner.activeButtonShape=="Square" and square or circle
    for i,b in ipairs(self.SlotBackdrops) do
        center(b,offset(self.style.offsetRadius,i))
        b:SetAtlas(self.style.backdropAtlas,true)
    end
    for _,b in ipairs(self.buttons) do
        b.style=self.style
        b:UpdateButtonArt()
        b:UpdateMouseState()
    end
    self:SetFrameStrata("DIALOG")
    self:UpdateBackground()
    self:Layout()
    self.SelectionIndicator:SetWidth(math.min(owner:GetWidth(),self.style.iconSize))
end
function fly:UpdatePosition() center(self,0,0) end
function fly:UpdateBackground() self.Background:SetAtlas(self.style.backgroundAtlas,true) end
function fly:UpdateSelection(x,y)
    if x*x+y*y<.25 then
        if self.selection then
            self.selection:Click()
            self:SetSelection(nil)
            self:Close()
        else self.SelectionIndicator:Hide() end
        return
    end
    local index=math.floor(((math.atan2(x,y)+segment/2)%(2*math.pi))/segment)+1
    local choice
    for _,b in ipairs(self.buttons) do if b.layoutIndex==index then choice=b;break end end
    self.SelectionIndicator:Show()
    self:UpdateSelectionIndicators(index)
    self:SetSelection(choice)
end
function fly:UpdateSelectionIndicators(i)
    local radius=i%2==1 and self.style.cardinalArrowOffset or self.style.diagonalArrowOffset
    local angle=(i-1)*segment
    center(self.SelectionArrow,self,"CENTER",offset(radius,i))
    self.SelectionArrow.Texture:SetRotation(math.pi/2-angle)
    self.SelectionIndicator:SetRotation(math.pi-angle)
end
function fly:SetSelection(b)
    local old=self.selection
    if old==b then return end
    if old then
        old.isSelected=false
        old:UpdateMouseState()
        if not b then
            GameTooltip:Hide()
            self.SelectionArrow:Hide()
            self.SelectionIndicator:SetDesaturated(true)
        end
    end
    if b then
        if not old then
            GameTooltip:Show()
            GameTooltip_SetDefaultAnchor(GameTooltip,self)
        end
        b.isSelected=true
        b:UpdateMouseState()
        if b.SetTooltip then b:SetTooltip(GameTooltip) else GameTooltip:SetSpellByID(b.spellID,false,true) end
        self.SelectionArrow:Show()
        self.SelectionIndicator:SetDesaturated(false)
    end
    self.selection=b
end
function fly:LayoutChildren(children)
    if #children==0 then return 0,0,false end
    local left,right,bottom,top=math.huge,-math.huge,math.huge,-math.huge
    for _,b in ipairs(self.SlotBackdrops) do b:Show() end
    for _,child in ipairs(children) do
        local w,h=self:GetChildSize(child)
        local x,y=offset(self.style.offsetRadius,child.layoutIndex)
        left,right=math.min(left,x-w/2),math.max(right,x+w/2)
        bottom,top=math.min(bottom,y-h/2),math.max(top,y+h/2)
        center(child,x,y)
        local b=self.SlotBackdrops[child.layoutIndex]
        if b then b:Hide() end
    end
    return right-left,top-bottom,false
end
function fly:CalculateFrameSize() return self:GetSize() end
bind("GamepadFlyoutMixin",fly)
local spell={ShowAllRanks=function() return false end}
for _,key in ipairs({"OnLoad","OnShow","OnHide"}) do
    spell[key]=function(self)
        SpellFlyoutMixin[key](self)
        GamepadFlyoutMixin[key](self)
    end
end
bind("GamepadSpellFlyoutMixin",spell)

local popup={}
local function texture(t,atlas,layer)
    center(t)
    if atlas then t:SetAtlas(atlas,true) end
    if layer then t:SetDrawLayer(layer) end
end
local function inset(t,d)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT",d,-d)
    t:SetPoint("BOTTOMRIGHT",-d,d)
end
function popup:UpdateButtonArt()
    local s=self.style
    if not s then return end
    local auto=self.AutoCastOverlay
    texture(self.icon,nil,"BORDER")
    texture(self.CheckedTexture,s.selectedAtlas,"BACKGROUND")
    texture(self.CheckedOverlayTexture,s.selectedOverlayAtlas)
    texture(self.DisabledTexture,s.disabledAtlas,"BACKGROUND")
    texture(self.IconMask,s.maskAtlas)
    texture(self.HighlightTexture,s.overOverlayAtlas,"ARTWORK")
    texture(self.NormalTexture,s.normalAtlas,"BACKGROUND")
    texture(self.PushedTexture,s.downAtlas,"BACKGROUND")
    texture(auto.Corners,s.autoCastCornersAtlas)
    texture(auto.Mask,s.autoCastMaskAtlas)
    self.cooldown:SetSwipeTexture(s.cooldownSwipeTexture)
    self.icon:SetSize(s.iconSize,s.iconSize)
    auto:SetAllPoints()
    inset(auto.Corners,s.autoCastCornersOffset)
    inset(auto.Mask,-2)
    auto.Shine:SetAllPoints()
    self:UpdateState()
    self.SlotArt:Hide()
    self.SlotBackground:Hide()
end
function popup:OnEnter() self.isMouseOver=true;self:UpdateMouseState() end
function popup:OnLeave() self.isMouseDown,self.isMouseOver=false,false;self:UpdateMouseState() end
function popup:OnMouseDown(key)
    if key=="LeftButton" then self.isMouseDown=true;self:UpdateMouseState() end
end
function popup:OnMouseUp(key)
    if key=="LeftButton" then self.isMouseDown=false;self:UpdateMouseState() end
end
function popup:UpdateMouseState()
    if self.isMouseOver and self.isMouseDown then
        self.HighlightTexture:Hide()
        self.IconMask:SetAtlas(self.style.downMaskAtlas,true)
        self.icon:SetPoint("CENTER",0,self.style.pushedIconOffset)
    else
        self.HighlightTexture:SetShown(self.isSelected or self.isMouseOver)
        self.IconMask:SetAtlas(self.style.maskAtlas,true)
        self.icon:SetPoint("CENTER")
    end
end
function popup:GetStateTexture()
    local state=self:GetButtonState()
    if state=="NORMAL" then return self.NormalTexture end
    if state=="PUSHED" then return self.PushedTexture end
    if state=="DISABLED" then return self.DisabledTexture end
end
function popup:UpdateState()
    local checked=self.spellID and C_Spell.IsActiveSpell(self.spellID)
    self:SetChecked(checked)
    self.CheckedOverlayTexture:SetShown(checked)
end
function popup:HandleClick()
    if self.spellID and C_Spell.IsActiveSpell(self.spellID) then
        C_Spell.CancelSpellByID(self.spellID)
        return true
    end
    return false
end
function popup:OnClick()
    if not self:HandleClick() then FlyoutPopupButtonMixin.OnClick(self) end
end
bind("GamepadFlyoutPopupButtonMixin",popup)
local slot={}
function slot:OnShow() self:RegisterUnitEvent("UNIT_AURA","player") end
function slot:OnHide() self:UnregisterEvent("UNIT_AURA") end
function slot:OnEvent(event) if event=="UNIT_AURA" then self:UpdateState() end end
function slot:OnClick()
    if not self:HandleClick() then SpellFlyoutPopupButtonMixin.OnClick(self) end
end
bind("GamepadSpellFlyoutPopupButtonMixin",slot)
