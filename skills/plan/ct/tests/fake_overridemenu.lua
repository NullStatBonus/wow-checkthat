-- Blizzard_OverrideActionBar/OverrideActionBar.lua, Blizzard_GameMenu/Shared/GameMenuFrame.lua
-- and Blizzard_SharedXML/Shared/Frame/MainMenuFrameTemplates.lua.
local st,installed,era=...
local function bind(name,methods)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_overridemenu.lua"
            installed[#installed+1]=path
        end
    end
end

local bar={}
function bar:OnLoad()
    self.IsShownBase,self.IsShown=self.IsShown,self.IsShownOverride
    for i=1,19 do
        local t=self.xpBar:CreateTexture("OverrideActionBarXpDiv"..i,"ARTWORK",nil,2)
        t:SetSize(7,14)
        t:SetTexCoord(0.2773438,0.2910156,0.390625,0.4179688)
        self.xpBar["XpDiv"..i]=t
    end
    for _,name in ipairs({"Leave","PitchUp","PitchDown"}) do
        local button=self[name.."Button"]
        self[name.."Up"]=button:GetNormalTexture()
        self[name.."Down"]=button:GetPushedTexture()
        self[name.."Highlight"]=button:GetHighlightTexture()
    end
    self:RegisterEvent("VEHICLE_ANGLE_UPDATE")
    for _,event in ipairs({"UNIT_ENTERED_VEHICLE","UNIT_ENTERING_VEHICLE","UNIT_EXITED_VEHICLE"}) do
        self:RegisterUnitEvent(event,"player")
    end
end
function bar:IsShownOverride()
    return self:IsShownBase() and (not self.slideOut:IsPlaying() or self.slideOut:IsReverse())
end
function bar:OnEvent(event,...)
    if event=="VEHICLE_ANGLE_UPDATE" then self:SetPitchValue((...))
    elseif event=="PLAYER_LEVEL_UP" then self:UpdateXpBar((...))
    elseif event=="PLAYER_XP_UPDATE" then self:UpdateXpBar()
    elseif event=="UNIT_ENTERED_VEHICLE" then self:UpdateSkin()
    elseif event=="UNIT_ENTERING_VEHICLE" then self.HasExit,self.HasPitch=select(6,...)
    elseif event=="UNIT_EXITED_VEHICLE" then
        self.HasExit,self.HasPitch=nil,nil
        if C_ActionBar.GetOverrideBarSkin() then self:CalcSize() end
    end
end
local function updateAlpha()
    local bottom=era and UIParentBottomManagedFrameContainer or GetBottomManagedFrameContainer()
    local right=era and UIParentRightManagedFrameContainer or GetRightManagedFrameContainer()
    bottom:UpdateManagedFramesAlphaState()
    right:UpdateManagedFramesAlphaState()
end
function bar:OnShow()
    if EditModeManagerFrame:IsEditModeActive() then HideUIPanel(EditModeManagerFrame) end
    self:UpdateMicroButtons()
    updateAlpha()
    EditModeManagerFrame:BlockEnteringEditMode(self)
    EditModeManagerFrame:UpdateBottomActionBarPositions()
    if not PlayerCastingBarFrame:IsAttachedToPlayerFrame() and PlayerCastingBarFrame:IsInDefaultPosition() then
        self.playerBarReplaced=true
        OverlayPlayerCastingBarFrame:StartReplacingPlayerBarAt(self,{overrideAnchor=CreateAnchor("BOTTOM",self,"TOP",0,30)})
    end
end
function bar:OnHide()
    updateAlpha()
    if era then UIParent_ManageFramePositions() else ManageFramePositions() end
    EditModeManagerFrame:UnblockEnteringEditMode(self)
    if self.playerBarReplaced then
        OverlayPlayerCastingBarFrame:EndReplacingPlayerBar()
        self.playerBarReplaced=false
    end
end
function bar:UpdateMicroButtons()
    if ActionBarController_GetCurrentActionBarState()==LE_ACTIONBAR_STATE_OVERRIDE then
        local x,y=self:GetMicroButtonAnchor()
        MicroMenu:OverrideMicroMenuPosition(self,"BOTTOMLEFT",self,"BOTTOMLEFT",x,y,true)
    end
end
function bar:UpdateSkin()
    if C_ActionBar.HasVehicleActionBar() then
        self:Setup(UnitVehicleSkin("player"),C_ActionBar.GetVehicleBarIndex())
        self:UpdateMicroButtons()
    else self:Setup(C_ActionBar.GetOverrideBarSkin(),C_ActionBar.GetOverrideBarIndex()) end
end
local textures=[[_BG EndCapL EndCapR _Border Divider1 Divider2 Divider3 ExitBG MicroBGL MicroBGR _MicroBGMid
ButtonBGL ButtonBGR _ButtonBGMid PitchOverlay PitchButtonBG PitchBG PitchMarker PitchUpUp PitchUpDown
PitchUpHighlight PitchDownUp PitchDownDown PitchDownHighlight LeaveUp LeaveDown LeaveHighlight
HealthBarBG HealthBarOverlay PowerBarBG PowerBarOverlay]]
function bar:SetSkin(skin)
    for key in textures:gmatch("%S+") do self[key]:SetTexture(skin,key:sub(1,1)=="_",false) end
    for _,key in ipairs({"XpMid","XpL","XpR"}) do self.xpBar[key]:SetTexture(skin,false,false) end
    if self.xpBar.XpDiv1 then
        for i=1,19 do self.xpBar["XpDiv"..i]:SetTexture(skin,false,false) end
    end
end
-- Width, XP width, divider offset, first spell offset, micro menu offset.
local function layout(self)
    if self.HasPitch then
        if self.HasExit then return 1020,580,103,-234,746 end
        return 945,500,145,-192,749
    end
    if self.HasExit then return 930,490,60,-277,643 end
    return 860,460,100,-237,648
end
function bar:GetMicroButtonAnchor() return select(5,layout(self)),14 end
function bar:CalcSize()
    local width,xp,divider,first=layout(self)
    self.pitchFrame:Hide()
    self.leaveFrame:Hide()
    if self.HasPitch then self.pitchFrame:Show() end
    if self.HasExit then self.leaveFrame:Show() end
    self:SetWidth(width)
    self.xpBar.XpMid:SetWidth(xp)
    self.xpBar:SetWidth(xp+16)
    self.Divider2:SetPoint("BOTTOM",divider,0)
    self.SpellButton1:SetPoint("BOTTOM",first,17)
    local step=xp/19
    local x=step-15
    for i=1,19 do
        self.xpBar["XpDiv"..i]:SetPoint("LEFT",self.xpBar.XpMid,"LEFT",math.floor(x),10)
        x=x+step
    end
    self:UpdateXpBar()
    UnitFrameHealthBar_Update(OverrideActionBarHealthBar,"vehicle")
    UnitFrameManaBar_Update(OverrideActionBarPowerBar,"vehicle")
end
function bar:SetPitchValue(pitch)
    local frame=self.pitchFrame
    frame.PitchMarker:SetPoint("CENTER",frame.PitchOverlay,"BOTTOM",0,pitch*(frame.PitchOverlay:GetHeight()-35)+14)
end
function bar:Setup(skin,page)
    self:SetSkin(skin)
    self:CalcSize()
    self:SetAttribute("actionpage",page)
    for i=1,6 do
        local b=self["SpellButton"..i]
        b:UpdateAction()
        b:Update()
        local _,id=GetActionInfo(b.action)
        local visible=id and id>0
        b:SetAttribute("statehidden",not visible)
        if visible then b:Show() else b:Hide() end
    end
    local vehicle=C_ActionBar.HasVehicleActionBar()
    OverrideActionBarHealthBar:SetShown(vehicle or C_ActionBar.ShouldOverrideBarShowHealthBar())
    OverrideActionBarPowerBar:SetShown(vehicle or C_ActionBar.ShouldOverrideBarShowManaBar())
    self:RegisterEvent("PLAYER_LEVEL_UP")
    self:RegisterEvent("PLAYER_XP_UPDATE")
    self:UpdateXpBar()
end
function bar:UpdateXpBar(level)
    level=level or UnitLevel("player")
    local capped
    if era then capped=IsLevelAtEffectiveMaxLevel(level)
    else capped=level>=GameRulesUtil.GetEffectiveMaxLevelForPlayer() end
    if capped or IsXPUserDisabled() then self.xpBar:Hide() return end
    local xp=UnitXP("player")
    self.xpBar:Show()
    self.xpBar:SetMinMaxValues(math.min(0,xp),UnitXPMax("player"))
    self.xpBar:SetValue(xp)
end
function bar:Leave()
    self:UnregisterEvent("PLAYER_LEVEL_UP")
    self:UnregisterEvent("PLAYER_XP_UPDATE")
    VehicleExit()
end
bind("OverrideActionBarMixin",bar)
bind("OverrideActionBarButtonMixin",{
    OnLoad=function(self)
        RaiseFrameLevelByTwo(self)
        RaiseFrameLevelByTwo(self.cooldown)
        self.commandName="ACTIONBUTTON"..self:GetID()
    end,
    EvaluateTutorials=function(self,kind,id)
        if ActionButtonSpellAlertManager:HasAlert(self) and kind=="spell" and id==455055 and
            HelpTip:Show(self,{text=DRIVE_START_JOB_HELP_TIP,buttonStyle=HelpTip.ButtonStyle.Close,
                cvarBitfield="closedInfoFrames",bitfieldFlag=LE_FRAME_TUTORIAL_DRIVE_START_JOB,
                checkCVars=true,autoEdgeFlipping=true,targetPoint=HelpTip.Point.TopEdgeCenter}) then return end
        HelpTip:HideAll(self)
    end,
})
local function showTooltip(self)
    if not self:IsMouseMotionFocus() then return end
    local value=self:GetValue()
    local _,limit=self:GetMinMaxValues()
    if limit<=0 then return end
    GameTooltip:SetOwner(self,self.tooltipAnchorPoint)
    if self.prefix then GameTooltip:AddLine(self.prefix) end
    GameTooltip:AddLine(("%s/%s (%s%%)"):format(BreakUpLargeNumbers(value),BreakUpLargeNumbers(limit),
        math.ceil(value/limit*100)),1,1,1)
    GameTooltip:Show()
end

local main={}
function main:OnLoad()
    if self.dialogHeaderFont then self.Header:SetHeaderFont(self.dialogHeaderFont) end
    self.buttonPool=CreateFramePool("BUTTON",self,self.buttonTemplate,function(pool,b)
        Pool_HideAndClearAnchors(pool,b)
        b.layoutIndex=nil
    end)
    self:Reset()
end
function main:Reset()
    self.buttonPool:ReleaseAll()
    self.sectionSpacing,self.nextLayoutIndex=nil,1
    if not era then self.buttonCount=0 end
end
function main:AddButton(text,callback,disabled,reason)
    local b=self.buttonPool:Acquire()
    b.layoutIndex,b.topPadding=self.nextLayoutIndex,self.sectionSpacing
    self.nextLayoutIndex,self.sectionSpacing=self.nextLayoutIndex+1,nil
    b:SetText(text)
    b:SetScript("OnClick",callback)
    if not era then
        self.buttonCount=(self.buttonCount or 0)+1
        local i=self.buttonCount
        b.NarrationGetIndexInfo=function() return NarrationUtil.MakeIndexInfo(i,self.buttonCount) end
    end
    b:SetMotionScriptsWhileDisabled(true)
    b:SetEnabled(not disabled)
    if disabled and reason then
        b:SetScript("OnEnter",function()
            local tooltip=GetAppropriateTooltip()
            tooltip:SetOwner(b,"ANCHOR_RIGHT")
            tooltip:SetText(text)
            GameTooltip_AddErrorLine(tooltip,reason)
            tooltip:Show()
        end)
        b:SetScript("OnLeave",function() GetAppropriateTooltip():Hide() end)
    else
        b:SetScript("OnEnter",nil)
        b:SetScript("OnLeave",nil)
    end
    b:Show()
    self:MarkDirty()
    return b
end
function main:AddSection(spacing) self.sectionSpacing=spacing or 20 end
function main:AddCloseButton(text,spacing)
    self:AddSection(spacing)
    local b=self:AddButton(text or CLOSE,function()
        if era then PlaySound(SOUNDKIT.IG_MAINMENU_CONTINUE) end
        self:CloseMenu()
    end)
    if not era then return b end
end
function main:CloseMenu()
    -- Era GameMenuFrame.lua replaces the base close handler.
    if era then HideUIPanel(self)
    else PlaySound(SOUNDKIT.IG_MAINMENU_CONTINUE) self:Hide() end
end
bind("MainMenuFrameMixin",main)

local menu={}
local events={"STORE_STATUS_CHANGED","TRIAL_STATUS_UPDATE"}
function menu:OnLoad()
    MainMenuFrameMixin.OnLoad(self)
    if not era then self.buttons={} end
    self:AddStaticEventMethod(EventRegistry,"UIPanel.FrameHidden",GameMenuFrameMixin.OnUIPanelHidden)
    self:AddStaticEventMethod(EventRegistry,"Store.FrameHidden",GameMenuFrameMixin.OnStoreFrameClosed)
    if not era then
        EventRegistry:RegisterFrameEventAndCallback("EXTERNAL_EVENT_LAUNCH_URL_RESULT",GameMenuFrameMixin.OnExternalEventLaunchUrlResult,self)
        self:RegisterForTransitions()
    end
end
function menu:OnShow()
    CallbackRegistrantMixin.OnShow(self)
    FrameUtil.RegisterFrameForEvents(self,events)
    UpdateMicroButtons()
    if CanAutoSetGamePadCursorControl(true) then SetGamePadCursorControl(true) end
    self:InitButtons()
    if not era then
        LayoutMixin.OnShow(self)
        NarrationUtil.NarrateCurrentScreen(NARRATION_CONTEXT_GAME_MENU)
    end
    EventRegistry:TriggerEvent("GameMenuFrame.Shown")
end
function menu:OnHide()
    CallbackRegistrantMixin.OnHide(self)
    FrameUtil.UnregisterFrameForEvents(self,events)
    UpdateMicroButtons()
    if not era and InputUtil.IsGamepadUIEnabled() then self:ResetGamepadButtons() end
    if CanAutoSetGamePadCursorControl(false) then SetGamePadCursorControl(false) end
end
function menu:OnEvent()
    if not era and InputUtil.IsGamepadUIEnabled() then self:ResetGamepadButtons() end
    self:InitButtons()
end
function menu:OnUIPanelHidden(key)
    if key==G_GameMenuFrameContextKey then ShowUIPanel(self) end
end
menu.OnStoreFrameClosed=menu.OnUIPanelHidden
function menu:SetRatingsButtonShown(shown) self.ratingsButtonShown=shown end
function menu:GetRatingsButtonShown() return self.ratingsButtonShown end
function menu:GetLogoutText() return era and LOGOUT or LOG_OUT end
function menu:InitButtons()
    if not era then self.buttons,self.closeButton={},nil end
    self:Reset()
    local function closeThen(fn,sound)
        return function()
            PlaySound(sound or SOUNDKIT.IG_MAINMENU_OPTION)
            HideUIPanel(self)
            fn()
        end
    end
    local key=G_GameMenuFrameContextKey
    local badge=self.NewExternalEventFrame
    badge:Hide()
    if C_ExternalEventURL.HasURL() then
        local new=C_ExternalEventURL.IsNew()
        local button=self:AddButton(GAMEMENU_EXTERNALEVENT,closeThen(function()
            if era then C_ExternalEventURL.LaunchURL() else self:ExternalEventClickCallback() end
        end),nil,nil,true)
        if new then
            badge:SetPoint("BOTTOMRIGHT",button:GetFontString(),"LEFT",16,-10)
            badge:Show()
        end
        self:AddSection()
    end
    local kiosk=Kiosk.IsEnabled()
    local options=self:AddButton(GAMEMENU_OPTIONS,closeThen(function() SettingsPanel:Open() end))
    if CurrentVersionHasNewUnseenSettings() then
        self.NewOptionsFrame:SetPoint("BOTTOMRIGHT",options:GetFontString(),"LEFT",16,-10)
        self.NewOptionsFrame:Show()
    else self.NewOptionsFrame:Hide() end
    local shop,catalog=C_StorePublic.IsEnabled(),C_CatalogShop.IsShop2Enabled()
    if shop or catalog then self:AddButton(BLIZZARD_STORE,closeThen(function() ToggleStoreUI(key) end),kiosk) end
    self:AddSection()
    local store=GameRulesUtil.GetActiveAccountStore()
    if store then
        self:AddButton(GAME_MENU_SHOW_REWARDS,function()
            C_AddOns.LoadAddOn("Blizzard_AccountStore")
            AccountStoreFrame:SetStoreFrontID(store)
            self:CloseMenu()
            AccountStoreUtil.SetAccountStoreShown(true)
        end)
    end
    if GameRulesUtil.ShouldShowAddOns() then
        self:AddButton(ADDONS,closeThen(function() ShowUIPanel(AddonList,nil,key) end),kiosk or C_AddOns.GetScriptsDisallowedForBeta())
    end
    if GameRulesUtil.ShouldShowSplashScreen() then
        self:AddButton(GAMEMENU_NEW_BUTTON,closeThen(function() C_SplashScreen.RequestLatestSplashScreen(true) end),kiosk)
    end
    if EditModeManagerFrame:CanEnterEditMode() then
        local button=self:AddButton(HUD_EDIT_MODE_MENU,closeThen(function() ShowUIPanel(EditModeManagerFrame,nil) end))
        if EditModeManagerFrame.Tutorial:HasHelptipsToShow() then
            self.EditModeNotification:SetPoint("TOPLEFT",button,"TOPLEFT",-5,5)
            self.EditModeNotification:Show()
        else self.EditModeNotification:Hide() end
    end
    if self:GetRatingsButtonShown() then self:AddButton(RATINGS_MENU,closeThen(function() ShowUIPanel(RatingMenuFrame) end)) end
    self:AddButton(GAMEMENU_SUPPORT,closeThen(function() ToggleHelpFrame(key) end),kiosk)
    if not C_GameRules.IsGameRuleActive(Enum.GameRule.MacrosDisabled) then
        self:AddButton(MACROS,closeThen(function()
            if era or not (DISALLOW_FRAME_TOGGLING or Kiosk.IsEnabled()) then ShowMacroFrame() end
        end),kiosk)
    end
    self:AddSection()
    local disabled=kiosk or StaticPopup_Visible("CAMP") or StaticPopup_Visible("PLUNDERSTORM_LEAVE") or StaticPopup_Visible("QUIT")
    self:AddButton(GameMenuFrameMixin:GetLogoutText(),closeThen(Logout,SOUNDKIT.IG_MAINMENU_LOGOUT),disabled)
    self:AddButton(EXIT_GAME,closeThen(Quit,SOUNDKIT.IG_MAINMENU_QUIT),disabled)
    local close=self:AddCloseButton(RETURN_TO_GAME)
    if not era then self.closeButton=close self:SetupGamepadButtons() end
end
function menu:AddButton(...)
    local b=MainMenuFrameMixin.AddButton(self,...)
    self.buttons[#self.buttons+1]=b
    return b
end
function menu:AddCloseButton(...)
    if InputUtil.IsGamepadUIEnabled() then return nil end
    return MainMenuFrameMixin.AddCloseButton(self,...)
end
function menu:CloseMenu()
    PlaySound(SOUNDKIT.IG_MAINMENU_CONTINUE)
    HideUIPanel(self)
end
function menu:ExternalEventClickCallback()
    if C_ExternalEventURL.HasURL() then C_ExternalEventURL.LaunchURL() end
end
function menu:OnExternalEventLaunchUrlResult(result)
    if not result then StaticPopup_Show("GAMEMENU_EXTERNALEVENT_FAILURE") end
end
function menu:RegisterForTransitions()
    InputUtil.RegisterForInterfaceTransitions(self)
    InputUtil.RegisterGamepadSetup(self,GenerateClosure(self.SetupGamepad,self))
    InputUtil.RegisterGamepadUninit(self,GenerateClosure(self.UninitializeGamepad,self))
end
function menu:SetupGamepad()
    local binding=GamepadSharedUtility.CreatePromptedBinding(GAMEPAD_FACE_BOTTOM,nil,ACTION_LABEL_SELECT)
    self.gamepadFooter=GamepadSharedUtility.CreatePromptedBindingFooter(self,"GameMenuFooter")
    self.gamepadFooter:AddPromptedBinding(binding)
    self.gamepadFooter:AddStandardBackPrompt(RETURN_TO_GAME)
    self.gamepadFooter:SetAnchorOffsets(10,6)
    self.gamepadFooter:Finalize()
end
function menu:FocusGamepad() self.gamepadFooter:ShowAndActivateBindings() end
function menu:UnfocusGamepad() self.gamepadFooter:HideAndDeactivateBindings() end
function menu:SetupGamepadButtons()
    if InputUtil.IsGamepadUIEnabled() and #self.buttons>1 then
        SmartNavigation_AddBidirectionalJumpNavigationOverride(self.buttons[1],SMART_NAV_INPUT_DIRECTION.UP,
            self.buttons[#self.buttons],SMART_NAV_INPUT_DIRECTION.DOWN)
    end
end
function menu:ResetGamepadButtons()
    for _,button in ipairs(self.buttons) do SmartNavigation_ClearJumpNavigationOverrides(button) end
end
function menu:UninitializeGamepad() self:ResetGamepadButtons() end
function menu:SmartNavigationCloseHandler() self:CloseMenu() return true end
bind("GameMenuFrameMixin",menu)
bind(nil,{
    OverrideActionBar_StatusBars_ShowTooltip=showTooltip,
    GameMenuFrame_IsShown=function() return GameMenuFrame and GameMenuFrame:IsShown() end,
    GameMenuFrame_Show=function()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
        ShowUIPanel(GameMenuFrame)
    end,
    GameMenuFrame_EscapePressed=function()
        if not GameMenuFrame_IsShown() then return false end
        PlaySound(SOUNDKIT.IG_MAINMENU_QUIT)
        HideUIPanel(GameMenuFrame)
        return true
    end,
})

-- Blizzard_GamepadSmartNavigation/Utility.lua. Jump storage and retrieval
-- already live in fake_blizzard.lua.
bind(nil,{
    SmartNavigation_AddBidirectionalJumpNavigationOverride=function(first,dir,last,back)
        local d=SMART_NAV_INPUT_DIRECTION
        back=back or (dir==d.UP and d.DOWN or dir==d.DOWN and d.UP or dir==d.LEFT and d.RIGHT or d.LEFT)
        SmartNavigation_AddJumpNavigationOverride(first,dir,last)
        SmartNavigation_AddJumpNavigationOverride(last,back,first)
    end,
    SmartNavigation_ClearJumpNavigationOverridesInDirection=function(button,dir)
        if button and dir then button["smartNavigationOverride-"..dir.dirKey]=nil end
    end,
    SmartNavigation_ClearJumpNavigationOverrides=function(button)
        for _,dir in pairs(SMART_NAV_INPUT_DIRECTION) do SmartNavigation_ClearJumpNavigationOverridesInDirection(button,dir) end
    end,
})

-- Blizzard_GameMenu/Shared/GameMenuFrame.xml. The census creates this frame lazily.
function st.setupGameMenuFrame(f)
    Mixin(f,LayoutMixin,VerticalLayoutMixin,CallbackRegistrantMixin,MainMenuFrameMixin,GameMenuFrameMixin)
    -- MainMenuFrameTemplates.xml
    f.topPadding,f.bottomPadding=era and 32 or 48,era and 28 or 34
    f.leftPadding,f.rightPadding,f.spacing=28,28,0
    f.dialogHeaderFont="GameFontNormalMed1"
    f.buttonTemplate=era and "MainMenuFrameButtonTemplate" or "GameMenuFrameButtonTemplate"
    for _,script in ipairs({"OnShow","OnHide","OnEvent"}) do f:SetScript(script,f[script]) end
    f:OnLoad()
end
