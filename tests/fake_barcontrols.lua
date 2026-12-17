-- Blizzard_ActionBar shared controls and client-specific art.
local st,installed,era=...
local function bind(name,methods)
    local t=_G
    if name then t=rawget(_G,name) end
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_barcontrols.lua"
            installed[#installed+1]=path
        end
    end
end
local bar,edit,main,api={},{},{},{}
function bar:ActionBar_OnLoad()
    self.numButtonsShowable,self.minButtonPadding,self.buttonPadding=self.numButtons,2,2
    self.actionButtons,self.shownButtonContainers={},{}
    local name=self:GetName()
    local prefix=self==MainActionBar and "Action" or self==StanceBar and "Stance"
        or self==PetActionBar and "PetAction" or self==PossessActionBar and "Possess" or name
    for i=1,self.numButtons do
        local c=CreateFrame("Frame",name.."ButtonContainer"..i,self,"ActionBarButtonContainerTemplate",i)
        local b=CreateFrame("CheckButton",prefix.."Button"..i,c,self.buttonTemplate,i)
        b:SetPoint("CENTER")
        b.bar,b.container,b.index=self,c,i
        if self.commandNamePrefix then b.commandName=self.commandNamePrefix.."BUTTON"..i end
        self.actionButtons[i]=b
        c:SetSize(b:GetWidth(),b:GetHeight())
    end
    self:UpdateShownButtons()
    self:UpdateGridLayout()
    if self.showGridEventName then self:RegisterEvent(self.showGridEventName) end
    if self.hideGridEventName then self:RegisterEvent(self.hideGridEventName) end
end
function bar:ActionBar_OnEvent(event)
    if event==self.showGridEventName or event==self.hideGridEventName then
        self:SetShowGrid(event==self.showGridEventName,ACTION_BUTTON_SHOW_GRID_REASON_EVENT)
    end
end
function bar:SetShowGrid(show,reason)
    if show and not era and InputUtil.IsGamepadUIEnabled() then return end
    if not show and KeybindFrames_InQuickKeybindMode() then return end
    if reason==ACTION_BUTTON_SHOW_GRID_REASON_EVENT or reason==ACTION_BUTTON_SHOW_GRID_REASON_SPELLCOLLECTION then
        local old=self.showAllButtons or 0
        self.showAllButtons=show and bit.bor(old,reason) or bit.band(old,bit.bnot(reason))
    end
    for _,b in pairs(self.actionButtons) do b:SetShowGrid(show,reason) end
    self:UpdateFrameStrata(show,reason)
    self:UpdateShownButtons()
    if self.UpdateVisibility then self:UpdateVisibility() end
end
function bar:GetShowAllButtons() return (self.showAllButtons or 0)>0 end
local raised={spell=true,petaction=true,flyout=true,outfit=true}
function bar:ShouldRaise(show,reason)
    return not not (show and reason==ACTION_BUTTON_SHOW_GRID_REASON_EVENT and raised[GetCursorInfo()])
end
function bar:UpdateFrameStrata(show,reason)
    self:SetFrameStrata(self:ShouldRaise(show,reason) and "TOOLTIP" or "MEDIUM")
end
function bar:UpdateShownButtons()
    local containers=wipe(self.shownButtonContainers)
    for i,b in pairs(self.actionButtons) do
        local shown=b.index<=self.numButtonsShowable and not b:GetAttribute("statehidden") and (b:GetShowGrid() or b:HasAction())
        b:SetShown(shown)
        local space=shown or (not self.noSpacers and i<=self.numButtonsShowable)
        b.container:SetShown(space)
        if space then containers[#containers+1]=b.container end
    end
    if self.UpdateDividers then self:UpdateDividers() end
end
function bar:UpdateSpellFlyoutDirection()
    local x,y=self:GetCenter()
    local d
    if self.isHorizontal then d=x and y and y>=GetScreenHeight()/2 and "DOWN" or "UP"
    else d=x and y and x<=GetScreenWidth()/2 and "RIGHT" or "LEFT" end
    if self.flyoutDirection==d then return end
    self.flyoutDirection=d
    for _,b in pairs(self.actionButtons) do if b.UpdateFlyout then b:UpdateFlyout() end end
end
function bar:GetSpellFlyoutDirection()
    if not self.flyoutDirection then self:UpdateSpellFlyoutDirection() end
    return self.flyoutDirection
end
bind("ActionBarMixin",bar)

function edit:EditModeActionBar_OnLoad()
    self:ActionBar_OnLoad()
    self:OnSystemLoad()
    self.isShownExternal=self:IsShown()
    self:RegisterEvent("PLAYER_REGEN_ENABLED")
    self:RegisterEvent("PLAYER_REGEN_DISABLED")
    if not era then InputUtil.RegisterInterfaceTransitionCallback(GenerateClosure(self.UpdateVisibility,self)) end
end
function edit:SetupVisibilityFunctionOverrides()
    for _,key in ipairs({"IsShown","SetShown","Show","Hide"}) do
        self[key.."Base"],self[key]=self[key],self[key.."Override"]
    end
end
function edit:EditModeActionBar_OnEvent(event)
    if event=="PLAYER_REGEN_ENABLED" or event=="PLAYER_REGEN_DISABLED" then self:UpdateVisibility() end
end
function edit:ShouldUpdateGrid()
    if self:IsInitialized() and not self.gridInitialized then self.gridInitialized=true;return true end
    return ActionBarMixin.ShouldUpdateGrid(self)
end
function edit:IsShownOverride()
    if self.visibility and self.visibility~="Always" then return self.isShownExternal end
    return self:IsShownBase()
end
function edit:SetShownOverride(show)
    if show then self:ShowOverride() else self:HideOverride() end
end
function edit:ShowOverride()
    self.isShownExternal=true
    self:UpdateVisibility()
end
function edit:HideOverride()
    self.isShownExternal=false
    if self:ShouldBreakSnappedFramesOnHide() then self:BreakSnappedFrames() end
    self:UpdateVisibility()
end
function edit:UpdateVisibility()
    local v=self.visibility
    if not era and self.customGamepadModeVisibilityHandling and InputUtil.IsGamepadUIEnabled() then
        if self.GamepadModeVisibilityHandler then self:GamepadModeVisibilityHandler(self.isShownExternal) end
    elseif not v then self:SetShownBase(self.isShownExternal or self.editModeForceShow)
    elseif not self.isShownExternal then self:HideBase()
    elseif self:GetShowAllButtons() or EditModeManagerFrame:IsEditModeActive() then self:ShowBase()
    elseif v=="InCombat" then self:SetShownBase(UnitAffectingCombat("player"))
    elseif v=="OutOfCombat" then self:SetShownBase(not UnitAffectingCombat("player"))
    elseif v=="Hidden" then self:HideBase()
    else self:ShowBase() end
    EditModeManagerFrame:UpdateActionBarLayout(self)
end
bind("EditModeActionBarMixin",edit)

local function refreshPage()
    MainActionBar.ActionBarPageNumber.Text:SetText(C_ActionBar.GetActionBarPage())
end
function main:OnLoad()
    self:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
    self:RegisterEvent("NEUTRAL_FACTION_SELECT_RESULT")
    if not era then self:RegisterEvent("PLAYER_ENTERING_WORLD") end
    self.state="player"
    refreshPage()
end
function main:OnShow()
    self:UpdateEndCaps(self.hideBarArt)
    MicroMenu:ResetMicroMenuPosition()
end
function main:OnHide() self:UpdateEndCaps(true) end
function main:SetYOffset(y) self.yOffset=y end
function main:GetYOffset() return self.yOffset end
function main:OnEvent(event)
    if event=="ACTIONBAR_PAGE_CHANGED" then refreshPage()
    elseif event=="NEUTRAL_FACTION_SELECT_RESULT" then self:UpdateEndCaps(self.hideBarArt)
    elseif not era and event=="PLAYER_ENTERING_WORLD" then
        InputUtil.RegisterForInterfaceTransitions(MainActionBar)
        InputUtil.RegisterGamepadInit(MainActionBar,MainActionBar_InitializeGamepad)
        InputUtil.RegisterMKBInit(MainActionBar,MainActionBar_InitializeMKB)
        InputUtil.RegisterMKBUninit(MainActionBar,MainActionBar_UnInitializeMKB)
    end
end
function api.MainActionBar_InitializeGamepad()
    MainActionBar:Hide()
    MainActionBar:UpdateEndCaps(true)
    if MainActionBar.BorderArt then MainActionBar.BorderArt:Hide() end
    StanceBar:Hide()
    MicroMenu:Hide()
    BagsBar:Hide()
end
function api.MainActionBar_InitializeMKB()
    MainActionBar:Show()
    MicroMenu:Show()
    BagsBar:Show()
end
function api.MainActionBar_UnInitializeMKB()
    MainActionBar:Hide()
    StanceBar:Hide()
    MicroMenu:Hide()
    BagsBar:Hide()
end
function main:AttachToFrame(frame)
    self.attachedFrame=frame
    if not self.preAttachPoints then
        self.preAttachPoints=RegionUtil.GetPointsArray(self)
        self:ClearAllPoints()
    end
    self:SetParent(frame)
end
function main:DetachFromFrame(frame)
    if self.attachedFrame~=frame then return end
    self.attachedFrame=nil
    self:SetParent(UIParent)
    if self.preAttachPoints then
        RegionUtil.ApplyRegionPoints(self,self.preAttachPoints)
        self.preAttachPoints=nil
    end
end
function main:IsInDefaultPosition()
    return not self.attachedFrame and EditModeSystemMixin.IsInDefaultPosition(self)
end
local function defaults(self,mainBar)
    if not self:IsInDefaultPosition() then return false end
    local k=Enum.EditModeActionBarSetting
    return self:IsSystemSettingDefault(k.Orientation) and self:IsSystemSettingDefault(k.NumRows)
        and (not mainBar or self:IsSystemSettingDefault(k.NumIcons))
        and self:IsSystemSettingDefault(k.IconSize) and self:IsSystemSettingDefault(k.IconPadding)
        and (not mainBar or self:IsSystemSettingDefault(k.HideBarScrolling))
end
function main:UpdateEndCaps(hide)
    local caps=self.EndCaps
    if not era then
        local faction=UnitFactionGroup("player")
        local art=faction=="Alliance" and "gryphon" or faction=="Horde" and "wyvern"
        if art then
            caps.LeftEndCap.Texture:SetAtlas("ui-hud-actionbar-"..art.."-left")
            caps.RightEndCap.Texture:SetAtlas("ui-hud-actionbar-"..art.."-right")
        end
        caps:SetShown(faction~=nil and faction~="Neutral" and not hide)
        return
    end
    local classic=defaults(self,true)
    MainMenuBar:SetShown(not hide and classic)
    caps:SetShown(not hide and not classic)
    local k=Enum.EditModeActionBarSetting
    local far=self:GetSettingValue(k.Orientation)==Enum.ActionBarOrientation.Vertical or self:GetSettingValue(k.NumRows)>1
    caps.LeftEndCap:SetPoint("BOTTOMRIGHT",caps,"BOTTOMLEFT",far and 0 or 28,-3)
    caps.RightEndCap:SetPoint("BOTTOMLEFT",caps,"BOTTOMRIGHT",far and -1 or -29,-3)
    local page=self.ActionBarPageNumber
    page.Text:SetPoint("CENTER",classic and 15 or -7,0)
    for _,b in ipairs({page.UpButton,page.DownButton}) do
        if classic then b:SwapToDefaultAtlas() else b:SwapToAlternateAtlas() end
    end
end
function main:GetEndCapsFrameLevel() return self.EndCaps:GetFrameLevel() end
function main:EditModeSetScale(scale)
    if self.BorderArt then self.BorderArt:SetScale(scale) end
    self.EndCaps:SetScale(math.min(scale,1))
    self.ActionBarPageNumber:SetScale(math.min(scale,1))
end
function main:UpdateDividers()
    if not self.enableDividers then return end
    if not self.HorizontalDividersPool then
        self.HorizontalDividersPool=CreateFramePool("FRAME",self,"HorizontalDividerTemplate")
        self.VerticalDividersPool=CreateFramePool("FRAME",self,"VerticalDividerTemplate")
    end
    self.HorizontalDividersPool:ReleaseAll()
    self.VerticalDividersPool:ReleaseAll()
    if self.hideBarArt or self.numRows>1 or self.buttonPadding>self.minButtonPadding then return end
    local pool=self.isHorizontal and self.HorizontalDividersPool or self.VerticalDividersPool
    local previous=false
    for _,b in pairs(self.actionButtons) do
        local shown=b:IsShown()
        if previous and shown then
            local d=pool:Acquire()
            d:ClearAllPoints()
            if self.isHorizontal then
                d:SetPoint("TOP",b,"TOP",0,0)
                d:SetPoint("BOTTOM",b,"BOTTOM",0,0)
                d:SetPoint("RIGHT",b,"LEFT",5,0)
            else
                d:SetPoint("LEFT",b,"LEFT",0,0)
                d:SetPoint("RIGHT",b,"RIGHT",0,0)
                d:SetPoint("BOTTOM",b,"TOP",0,-5)
            end
            d:Show()
        end
        previous=shown
    end
end
bind("MainActionBarMixin",main)
local function findPage(start,last,step)
    for i=start,last,step do if VIEWABLE_ACTION_BAR_PAGES[i] then return i end end
end
function api.ActionBar_PageUp()
    C_ActionBar.SetActionBarPage(findPage(C_ActionBar.GetActionBarPage()+1,NUM_ACTIONBAR_PAGES,1) or 1)
end
function api.ActionBar_PageDown()
    local page=findPage(C_ActionBar.GetActionBarPage()-1,1,-1) or findPage(NUM_ACTIONBAR_PAGES,1,-1)
    C_ActionBar.SetActionBarPage(page)
end
local function leave() GameTooltip:Hide() end
for _,dir in ipairs({"Up","Down"}) do
    bind("MainActionBar"..dir.."ButtonMixin",{OnLeave=leave,OnClick=function()
        if KeybindFrames_InQuickKeybindMode() then return end
        _G["ActionBar_Page"..dir]()
        PlaySound(SOUNDKIT.U_CHAT_SCROLL_BUTTON)
    end})
end
local function swap(b,key)
    for _,state in ipairs({"Normal","Pushed","Disabled","Highlight"}) do
        b["Set"..state.."Atlas"](b,b["Get"..state.."Texture"](b)[key])
    end
end
bind("MainActionBarSwappableButtonMixin",{
    SwapToDefaultAtlas=function(b) swap(b,"defaultAtlas") end,
    SwapToAlternateAtlas=function(b) swap(b,"alternateAtlas") end,
})
local function multiGrid(show,reason)
    for _,page in ipairs({6,5,3,4,13,14,15}) do
        local b=MultiActionBar_GetBarForPage(page)
        if b then b:SetShowGrid(show,reason) end
    end
end
function api.MultiActionBar_ShowAllGrids(reason) multiGrid(true,reason) end
function api.MultiActionBar_HideAllGrids(reason) multiGrid(false,reason) end
bind(nil,api)

local possess,button={},{}
function possess:PossessActionBar_OnLoad() self:SetShowGrid(true,ACTION_BUTTON_SHOW_GRID_REASON_CVAR) end
function possess:Update()
    if MainActionBar.busy or UnitHasVehicleUI("player") then return end
    if C_ActionBar.IsPossessBarVisible() then
        if not self:IsShown() then self:Show() end
        self:UpdateState()
    elseif self:IsShown() then self:Hide() end
end
function possess:UpdateState()
    for i=1,NUM_POSSESS_SLOTS do
        local b=self.actionButtons[i]
        b.icon:SetTexture((GetPossessInfo(i)))
        b.cooldown:Hide()
        b:SetChecked(false)
        b:Enable()
        b.icon:SetVertexColor(1,1,1)
        b.icon:SetDesaturated(false)
    end
    self:UpdateShownButtons()
end
function possess:ShouldShowBackgroundArt() return MainMenuBar:IsShown() and defaults(self,false) end
function possess:SetBackgroundArtShown(show)
    for _,t in ipairs(self.BackgroundArtTextures or {}) do t:SetShown(show) end
end
bind("PossessActionBarMixin",possess)
function button:OnLoad() self.cooldown:SetSwipeColor(0,0,0) end
function button:OnClick()
    self:SetChecked(false)
    if self:GetID()~=POSSESS_CANCEL_SLOT then return end
    if UnitOnTaxi("player") then
        TaxiRequestEarlyLanding()
        self.icon:SetDesaturated(true)
        self:SetChecked(true)
        self:Disable()
    elseif UnitControllingVehicle("player") and CanExitVehicle() then VehicleExit()
    else CancelPetPossess() end
end
function button:OnEnter()
    local id=self:GetID()
    if GetCVar("UberTooltips")=="1" then GameTooltip_SetDefaultAnchor(GameTooltip,self)
    else GameTooltip:SetOwner(self,"ANCHOR_RIGHT") end
    if id==POSSESS_CANCEL_SLOT then GameTooltip:SetText(CANCEL) else GameTooltip:SetPossession(id) end
end
button.OnLeave=leave
function button:HasAction()
    local _,_,enabled=GetPossessInfo(self.index)
    return enabled
end
function button:GetActionButtonInfo()
    local texture,id,enabled=GetPossessInfo(self.index)
    return {texture=texture,id=id,enabled=enabled}
end
bind("PossessButtonMixin",button)
