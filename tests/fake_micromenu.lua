-- Blizzard_MicroMenu/Shared/MicroMenu{Container,Util}.lua and Vanilla, Camelot overrides.
local st,installed,era=...
-- MainMenuBarMicroButtons.xml gives this button its mixin. The census has the button without it.
local update="SocialsMicroButtonMixin.UpdateMicroButton"
if era and rawget(_G,"SocialsMicroButtonMixin") and SocialsMicroButtonMixin.UpdateMicroButton~=st.generated[update] then
    SocialsMicroButton.UpdateMicroButton=SocialsMicroButtonMixin.UpdateMicroButton
end
if not rawget(_G,"MicroMenuMixin") then return end
local function bind(name,methods)
    local target=name and rawget(_G,name) or _G
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_micromenu.lua"
            installed[#installed+1]=path
        end
    end
end
local positions=era and MicroMenuPositionEnum or FrameUtilQuadrantEnum
local levelEvent=era and "PLAYER_LEVEL_UP" or "PLAYER_LEVEL_CHANGED"
local container={}
function container:OnLoad()
    self:RegisterEvent(levelEvent)
    self:RegisterEvent("TRIAL_STATUS_UPDATE")
end
function container:OnEvent(event)
    if event==levelEvent or event=="TRIAL_STATUS_UPDATE" then UpdateMicroButtons() end
end
function container:GetPosition()
    local x,y=self:GetCenter()
    local left=x<UIParent:GetWidth()/2
    if y<UIParent:GetHeight()/2 then return left and positions.BottomLeft or positions.BottomRight end
    return left and positions.TopLeft or positions.TopRight
end
function container:Layout()
    local w,h=0,0
    if MicroMenu then
        if MicroMenu:GetParent()~=self then return end
        MicroMenu:Layout()
        w,h=MicroMenu:GetWidth()*MicroMenu:GetScale(),MicroMenu:GetHeight()*MicroMenu:GetScale()
    end
    if era and QueueStatusButton then
        local scale=QueueStatusButton:GetScale()
        local _,_,_,x,y=QueueStatusButton:GetPoint(1)
        local qw,qh=QueueStatusButton:GetWidth()*scale,QueueStatusButton:GetHeight()*scale
        if not MicroMenu or MicroMenu.isHorizontal then
            w,h=w+qw+math.abs(x*scale),math.max(h,qh)
        else
            w,h=math.max(w,qw),h+qh+math.abs(y*scale)
        end
    end
    self:SetSize(math.max(1,w),math.max(1,h))
end
bind("MicroMenuContainerMixin",container)
bind("MicroMenuUtil",{
    GenerateButtonInfo=function(button,rule,callback) return {button=button,gameRule=rule,callback=callback} end,
    GenerateButtonGameRuleInfo=function(button,rule) return MicroMenuUtil.GenerateButtonInfo(button,rule) end,
    GenerateButtonCallbackInfo=function(button,callback) return MicroMenuUtil.GenerateButtonInfo(button,nil,callback) end,
})
local menu={}
function menu:GenerateButtonInfos()
    if era then
        local info=MicroMenuUtil.GenerateButtonInfo
        return {info(CharacterMicroButton),info(SpellbookMicroButton),info(TalentMicroButton),
            info(QuestLogMicroButton),info(SocialsMicroButton),info(GuildMicroButton),
            info(WorldMapMicroButton),info(MainMenuMicroButton),info(HelpMicroButton)}
    end
    local rule,info=Enum.GameRule,MicroMenuUtil.GenerateButtonGameRuleInfo
    return {info(CharacterMicroButton,rule.CharacterPanelDisabled),info(ProfessionMicroButton,rule.ProfessionsPanelDisabled),
        info(SpellbookMicroButton),info(TalentMicroButton),info(LegacyMicroButton),
        info(QuestLogMicroButton,rule.QuestLogMicrobuttonDisabled),info(HousingMicroButton,rule.HousingDashboardDisabled),
        info(GuildMicroButton,rule.CommunitiesPanelDisabled),info(LFDMicroButton,rule.FinderPanelDisabled),
        info(CollectionsMicroButton,rule.CollectionsPanelDisabled),
        MicroMenuUtil.GenerateButtonCallbackInfo(EJMicroButton,GameRulesUtil.EJIsDisabled),
        info(HelpMicroButton,rule.HelpPanelDisabled),info(StoreMicroButton,rule.StoreDisabled),
        MicroMenuUtil.GenerateButtonInfo(MainMenuMicroButton)}
end
function menu:OnLoad()
    self:ApplyMicroMenuOverrides()
    self:InitializeButtons()
    self:SetNormalScale(1)
end
function menu:ApplyMicroMenuOverrides() end
function menu:InitializeButtons()
    for _,info in ipairs(self:GenerateButtonInfos()) do
        if not (info.gameRule and C_GameRules.IsGameRuleActive(info.gameRule)) and not (info.callback and info.callback()) then
            self:AddButton(info.button)
        end
    end
end
function menu:AddButton(button)
    self.numButtons=(self.numButtons or 0)+1
    button.layoutIndex=self.numButtons
    button:SetParent(self)
    button:PostAddButtonCallback()
    self.stride=self.isStacked and math.floor(self.numButtons/2) or self.numButtons
    self:MarkDirty()
end
function menu:GetEdgeButton(right,top)
    local first,last
    for _,b in ipairs({self:GetChildren()}) do
        if b.layoutIndex then
            if not first or b.layoutIndex<first.layoutIndex then first=b end
            if not last or b.layoutIndex>last.layoutIndex then last=b end
        end
    end
    if not first then return end
    local x,y=first:GetCenter()
    local x2,y2=last:GetCenter()
    if self.isHorizontal then y,y2,top=x,x2,right end
    if top then return y>y2 and first or last end
    return y<y2 and first or last
end
function menu:UpdateHelpTicketButtonAnchor(pos)
    if not HelpOpenWebTicketButton then return end
    local left=pos==positions.BottomLeft or pos==positions.TopLeft
    local bottom=pos==positions.BottomLeft or pos==positions.BottomRight
    HelpOpenWebTicketButton:SetPoint("CENTER",self:GetEdgeButton(left,bottom),"CENTER",0,bottom and 25 or -25)
end
function menu:UpdateQueueStatusAnchors(pos)
    if QueueStatusButton then QueueStatusButton:UpdatePosition(pos,self.isHorizontal) end
    if QueueStatusFrame then QueueStatusFrame:UpdatePosition(pos,self.isHorizontal) end
end
function menu:SetQueueStatusScale(scale)
    if QueueStatusButton then QueueStatusButton:SetScale(scale) end
    self:UpdateQueueStatusAnchors(MicroMenuContainer:GetPosition())
end
function menu:UpdateFramerateFrameAnchor(pos)
    if not FramerateFrame then return end
    if era then FramerateFrame:UpdatePosition(pos,self.isHorizontal)
    else FramerateFrame:UpdatePosition(pos,self.isHorizontal,EditModeSystemMixin.IsInDefaultPosition(MicroMenuContainer)) end
end
function menu:AnchorToMenuContainer(pos)
    if self:GetParent()~=MicroMenuContainer then return end
    local point
    if pos==positions.BottomLeft then point="BOTTOMLEFT"
    elseif pos==positions.BottomRight then point="BOTTOMRIGHT"
    elseif pos==positions.TopLeft then point="TOPLEFT"
    elseif pos==positions.TopRight then point="TOPRIGHT" end
    self:ClearAllPoints()
    self:SetPoint(point,MicroMenuContainer,point,0,0)
end
function menu:Layout()
    GridLayoutFrameMixin.Layout(self)
    local pos=era and MicroMenuContainer:GetPosition() or FrameUtil.GetScreenQuadrant(MicroMenuContainer)
    self:AnchorToMenuContainer(pos)
    if era then self:UpdateQueueStatusAnchors(pos) end
    self:UpdateFramerateFrameAnchor(pos)
    self:UpdateHelpTicketButtonAnchor(pos)
end
function menu:UpdateScale()
    local factor=C_GameRules.GetGameRuleAsFloat(Enum.GameRule.MicrobarScale)
    self:SetScale((self.overrideScale or self.normalScale)*(factor==0 and 1 or factor))
end
function menu:SetNormalScale(scale)
    self.normalScale=scale
    self:UpdateScale()
end
function menu:SetOverrideScale(scale)
    self.overrideScale=scale
    self:UpdateScale()
end
function menu:ClearOverrideScale() self:SetOverrideScale(nil) end
function menu:ResetMicroMenuPosition()
    self:SetParent(MicroMenuContainer)
    self.stride=self.numButtons
    self:ClearOverrideScale()
    EditModeManagerFrame:UpdateSystem(MicroMenuContainer,true)
    UpdateMicroButtons()
end
function menu:OverrideMicroMenuPosition(parent,point,target,relative,x,y,stacked)
    self:SetOverrideScale(.85)
    self:SetParent(parent)
    self.isStacked=stacked
    self.stride=stacked and self.numButtons/2 or self.numButtons
    self.isHorizontal,self.layoutFramesGoingRight,self.layoutFramesGoingUp=true,true,false
    self:Layout()
    self:ClearAllPoints()
    self:SetPoint(point,target,relative,x,y)
    UpdateMicroButtons()
end
bind("MicroMenuMixin",menu)
st.clientHooks=st.clientHooks or {}
st.clientHooks["MicroMenuMixin.ApplyMicroMenuOverrides"]=true
-- The stock frame lacks the inherited GridLayoutFrame XML scripts. Apply
-- XML dimensions and initial anchors using LayoutFrame.lua's grid helpers.
local function layoutStockButtons(frame)
    local children={}
    for _,b in ipairs({frame:GetChildren()}) do
        if b.layoutIndex and b:IsShown() then
            if b:GetWidth()==0 and b:GetHeight()==0 then
                if era then b:SetSize(29,37) else b:SetSize(32,40) end
            end
            children[#children+1]=b
        end
    end
    if #children==0 then return end
    table.sort(children,function(a,b) return a.layoutIndex<b.layoutIndex end)
    local right,up=frame.layoutFramesGoingRight,frame.layoutFramesGoingUp
    local point=(up and "BOTTOM" or "TOP")..(right and "LEFT" or "RIGHT")
    local grid=frame.isHorizontal and GridLayoutUtil.CreateStandardGridLayout or GridLayoutUtil.CreateVerticalGridLayout
    local spec=grid(frame.stride,frame.childXPadding,frame.childYPadding,right and 1 or -1,up and 1 or -1)
    GridLayoutUtil.ApplyGridLayout(children,AnchorUtil.CreateAnchor(point,frame,point),spec)
end

-- XML assigns these mixins to the stock frames. Resolve at call time so that
-- a late source installation also reaches the existing frames.
-- MicroMenu inherits GridLayoutFrame, so it also has the methods of the layout mixins (SharedXML/LayoutFrame.xml).
for _,pair in ipairs({{MicroMenu,BaseLayoutMixin},{MicroMenu,ResizeLayoutMixin},{MicroMenu,GridLayoutFrameMixin},
        {MicroMenu,MicroMenuMixin},{MicroMenuContainer,MicroMenuContainerMixin}}) do
    local frame,mixin=pair[1],pair[2]
    if frame then
        for key,fn in pairs(mixin or {}) do
            if type(fn)=="function" then
                frame[key]=function(self,...)
                    if key=="Layout" and self==MicroMenu then
                        layoutStockButtons(self)
                    end
                    return mixin[key](self,...)
                end
            end
        end
    end
end

-- MicroMenuContainer.xml and Mainline/MainMenuBarMicroMenuTemplate.xml.
if MicroMenu and MicroMenuContainer then
    if MicroButtonAndBagsBar and not MicroButtonAndBagsBar:GetPoint() then
        MicroButtonAndBagsBar:SetSize(232,80)
        MicroButtonAndBagsBar:SetPoint("BOTTOMRIGHT",UIParent,"BOTTOMRIGHT",-6,6)
    end
    if not MicroMenuContainer:GetPoint() then
        MicroMenuContainer:SetSize(1,1)
        MicroMenuContainer:SetPoint("BOTTOMRIGHT",era and UIParent or MicroButtonAndBagsBar,"BOTTOMRIGHT",0,0)
    end
    MicroMenuContainer.IsInitialized=function(self) return EditModeSystemMixin.IsInitialized(self) end
    if era then MicroMenuContainer:SetFrameLevel(51) end
    MicroMenu:SetSize(1,1)
    MicroMenu:SetPoint("BOTTOMRIGHT",MicroMenuContainer,"BOTTOMRIGHT",0,0)
    MicroMenu.childXPadding,MicroMenu.childYPadding=era and -3 or -5,era and -4 or -5
    MicroMenu.isHorizontal,MicroMenu.layoutFramesGoingRight,MicroMenu.layoutFramesGoingUp=true,true,false
end

-- Classic and Mainline/MainMenuBarMicroButtons.lua. The Classic base mixin
-- exposes only the post-add extension point.
local button={PostAddButtonCallback=function() end}
st.clientHooks["MainMenuBarMicroButtonMixin.PostAddButtonCallback"]=true
local flashing={}
if era then
    if PVPMicroButton then PVPMicroButton.minLevel=SHOW_PVP_LEVEL end
    if LFGMicroButton then LFGMicroButton.minLevel=SHOW_LFD_LEVEL end
    local enabled,visible=true,{}
    local function stop(b)
        UIFrameFlashStop(b.Flash)
        flashing[b]=nil
    end
    bind("MainMenuBarMicroButtonMixin",button)
    bind(nil,{
        MainMenuMicroButton_Init=function() end,
        MainMenuMicroButton_HideAlert=function() end,
        MainMenuMicroButton_SetPushed=function() MainMenuMicroButton:SetButtonState("PUSHED",true) end,
        MainMenuMicroButton_SetAlertsEnabled=function(value)
            enabled=value
            if enabled then return end
            for alert in pairs(visible) do alert:Hide() end
            for b in pairs(flashing) do stop(b) end
            visible={}
        end,
        MainMenuMicroButton_ShowAlert=function(alert,text,index)
            if not enabled or (index and GetCVarBitfield("closedInfoFrames",index)) then return false end
            local highest=false
            for _,name in ipairs(MAIN_MENU_MICRO_ALERT_PRIORITY) do
                local other=_G[name]
                if alert==other then highest=true end
                if other:IsShown() then
                    if not highest then return false end
                    other:Hide()
                end
            end
            alert.Text:SetText(text)
            alert:SetHeight(alert.Text:GetHeight()+42)
            alert.tutorialIndex=index
            alert:Show()
            visible[alert]=true
            return alert:IsShown()
        end,
        MicroButtonPulse=function(b,duration)
            if not enabled then return end
            flashing[b]=true
            UIFrameFlash(b.Flash,1,1,duration or -1,false,0,0,"microbutton")
        end,
        MicroButtonPulseStop=stop,
    })
    st.clientHooks.MainMenuMicroButton_Init=true
    st.clientHooks.MainMenuMicroButton_HideAlert=true
    return
end
local locks,priority,acknowledged={},{},{}
local active,replacing,disabled,enabling
local function alertClosed(ack,b)
    if replacing then return end
    if ack then acknowledged[b]=true end
    active=nil
    MainMenuMicroButton_UpdateAlertsEnabled(b)
end
local function buttons()
    return {CharacterMicroButton,ProfessionMicroButton,PlayerSpellsMicroButton,SpellbookMicroButton,
        TalentMicroButton,QuestLogMicroButton,HousingMicroButton,GuildMicroButton,LFDMicroButton,
        AchievementMicroButton,LegacyMicroButton,EJMicroButton,CollectionsMicroButton,MainMenuMicroButton,StoreMicroButton}
end
local function stop(b)
    UIFrameFlashStop(b.FlashBorder)
    if b.FlashContent then UIFrameFlashStop(b.FlashContent) end
    flashing[b]=nil
    b:TriggerEvent("OnEndPulse",b)
end
bind(nil,{
    MainMenuMicroButton_AreAlertsEnabled=function() return not next(locks) end,
    MainMenuMicroButton_SetAlertsEnabled=function(enabled,reason)
        if not reason then error("Must provide a reason") end
        if enabled then locks[reason]=nil else locks[reason]=true end
        MainMenuMicroButton_UpdateAlertsEnabled()
    end,
    MicroMenuBar_SetFullScreenFrame=function(frame,tooltip)
        if not frame then return end
        FrameUtil.SetParentMaintainRenderLayering(MicroMenu,frame)
        disabled=true
        for _,b in ipairs(buttons()) do
            b.disabledTooltip=tooltip
            b:Disable()
        end
    end,
    MicroMenuBar_ClearFullScreenFrame=function()
        FrameUtil.SetParentMaintainRenderLayering(MicroMenu,UIParent)
        if enabling then return end
        enabling,disabled=true,false
        for _,b in ipairs(buttons()) do
            b:Enable()
            b:UpdateMicroButton()
        end
        enabling=false
    end,
    MainMenuMicroButton_GetPlayerSpellsAlertButtons=function() return {TalentMicroButton,SpellbookMicroButton} end,
    MainMenuMicroButton_Init=function()
        priority={CollectionsMicroButton,ProfessionMicroButton}
        for _,b in ipairs(MainMenuMicroButton_GetPlayerSpellsAlertButtons()) do priority[#priority+1]=b end
        priority[#priority+1]=EJMicroButton
        priority[#priority+1]=GuildMicroButton
    end,
    MainMenuMicroButton_GetAlertPriority=function(b)
        for i,other in ipairs(priority) do if other==b then return i end end
        return math.huge
    end,
    MainMenuMicroButton_UpdateAlertsEnabled=function(skip)
        if next(locks) then
            if active then HelpTip:HideAllSystem("MicroButtons") end
            for b in pairs(flashing) do stop(b) end
        else
            if active then return end
            for _,b in ipairs(priority) do
                if b~=skip and b:EvaluateAlertVisibility() then return end
            end
        end
        acknowledged={}
    end,
    MainMenuMicroButton_ShowAlert=function(b,text,index,cvar)
        if next(locks) or acknowledged[b] then return false end
        cvar=cvar or "closedInfoFrames"
        if index and GetCVarBitfield(cvar,index) then return false end
        if active then
            if MainMenuMicroButton_GetAlertPriority(active)<MainMenuMicroButton_GetAlertPriority(b) then return false end
            replacing=true
            HelpTip:HideAllSystem("MicroButtons")
            replacing=false
        end
        local info={text=text,buttonStyle=HelpTip.ButtonStyle.Close,targetPoint=HelpTip.Point.TopEdgeCenter,
            system="MicroButtons",onHideCallback=alertClosed,callbackArg=b,autoHorizontalSlide=true}
        if index then info.cvarBitfield,info.bitfieldFlag=cvar,index end
        if HelpTip:Show(UIParent,info,b) then active=b end
        return true
    end,
    MainMenuMicroButton_HideAlert=function(b)
        if active==b then HelpTip:HideAllSystem("MicroButtons") end
    end,
    MicroButtonPulse=function(b,duration)
        if not MainMenuMicroButton_AreAlertsEnabled() then return end
        flashing[b]=true
        UIFrameFlash(b.FlashBorder,1,1,duration or -1,false,0,0,"microbutton")
        UIFrameFlash(b.FlashContent,1,1,duration or -1,false,0,0,"microbutton")
        b:TriggerEvent("OnBeginPulse",b,duration)
    end,
    MicroButtonPulseStop=stop,
})
for key,fn in pairs(CallbackRegistryMixin) do
    if type(fn)=="function" and fn~=st.generated["CallbackRegistryMixin."..key] then button[key]=fn end
end
function button:MainMenuBarMicroButton_OnLoad()
    if self.isLoaded then return end
    self.isLoaded=true
    CallbackRegistryMixin.OnLoad(self)
    self:GenerateCallbackEvents({"OnBeginPulse","OnEndPulse","OnEnable","OnDisable","OnNewNotification","OnDismissedNotification"})
end
function button:IsPulsing() return flashing[self]==true end
function button:SetHasNotification(show)
    self.NotificationOverlay:SetShown(show)
    self:TriggerEvent(show and "OnNewNotification" or "OnDismissedNotification",self)
end
function button:HasNotification() return self.NotificationOverlay:IsShown() end
function button:ShouldShowTooltip()
    if KeybindFrames_InQuickKeybindMode() or not self:IsMouseMotionFocus() then return false end
    if self:IsEnabled() then return true end
    return not disabled and not not (self.minLevel or self.disabledTooltip or self.factionGroup)
end
function button:EvaluateTooltipVisibility()
    if not self:ShouldShowTooltip() then
        if GameTooltip:GetOwner()==self then GameTooltip:Hide() end
        return
    end
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    GameTooltip_SetTitle(GameTooltip,self.tooltipText)
    if not self:IsEnabled() then
        local line
        if self.factionGroup=="Neutral" then line=FEATURE_NOT_AVAILBLE_PANDAREN
        elseif self.minLevel then line=format(FEATURE_BECOMES_AVAILABLE_AT_LEVEL,self.minLevel)
        elseif self.disabledTooltip then line=GetValueOrCallFunction(self,"disabledTooltip") end
        if line then GameTooltip:AddLine(line,RED_FONT_COLOR.r,RED_FONT_COLOR.g,RED_FONT_COLOR.b,true) end
    end
    GameTooltip:Show()
end
function button:OnEnter()
    self:EvaluateTooltipVisibility()
    if self:GetNormalTexture() then self:GetNormalTexture():SetAlpha(0) end
end
function button:OnLeave()
    GameTooltip:Hide()
    if self:GetNormalTexture() then self:GetNormalTexture():SetAlpha(1) end
end
function button:SetPushed()
    self.Background:Hide()
    self.PushedBackground:Show()
    self:SetButtonState("PUSHED",true)
    self:SetHighlightAtlas("UI-HUD-MicroMenu-"..self.textureName.."-Down","ADD")
    self:GetHighlightTexture():SetAlpha(.5)
end
function button:SetNormal()
    self:SetButtonState("NORMAL")
    self:SetHighlightAtlas("UI-HUD-MicroMenu-"..self.textureName.."-Mouseover","BLEND")
    self:GetHighlightTexture():SetAlpha(1)
    self.Background:Show()
    self.PushedBackground:Hide()
end
function button:OnShow()
    if MicroMenuContainer then MicroMenuContainer:Layout() end
end
button.OnHide=button.OnShow
function button:OnMouseDown() if self:IsEnabled() then self:SetPushed() end end
function button:OnMouseUp() if self:IsEnabled() and not self:IsMouseOver() then UpdateMicroButtons() end end
function button:OnEnable()
    self:MainMenuBarMicroButton_OnLoad()
    self:SetAlpha(1)
    self:EvaluateTooltipVisibility()
    self:TriggerEvent("OnEnable",self)
end
function button:OnDisable()
    self:MainMenuBarMicroButton_OnLoad()
    self:SetAlpha(.5)
    self:EvaluateTooltipVisibility()
    self:TriggerEvent("OnDisable",self)
end
bind("MainMenuBarMicroButtonMixin",button)
