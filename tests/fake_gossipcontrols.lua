-- Blizzard_UIPanels_Game/Shared/GossipFrameShared.lua and Classic/Mainline/GossipFrame.lua.
local st,installed,era=...
local function bind(name,methods)
    local t=_G
    if name then t=rawget(_G,name) end
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_gossipcontrols.lua"
            installed[#installed+1]=path
        end
    end
end
local shared,frame,api={},{},{}
function frame:SortOrder(a,b) return a.orderIndex<b.orderIndex end
function api.GossipOptionSort(a,b) return GossipFrameMixin:SortOrder(a,b) end
function api.HideGossipFrame() HideUIPanel(GossipFrame) end
function shared:HandleShow()
    local options=C_GossipInfo.GetOptions()
    self.gossipOptions=options
    table.sort(options,GossipOptionSort)
    if #options==1 and options[1].selectOptionWhenOnlyOption and C_GossipInfo.GetNumAvailableQuests()==0
        and C_GossipInfo.GetNumActiveQuests()==0 and not C_GossipInfo.ForceGossip() then
        C_GossipInfo.SelectOptionByIndex(options[1].orderIndex)
        return
    end
    if not self:IsShown() then
        ShowUIPanel(self)
        if not self:IsShown() then C_GossipInfo.CloseGossip() end
    end
end
function shared:SetInteractionIsContinuing() self.interactionIsContinuing=true end
function shared:HandleHide(continuing)
    if continuing and self:IsShown() then self:SetInteractionIsContinuing(continuing) end
    HideUIPanel(self)
end
function shared:OnShow()
    PlaySound(SOUNDKIT.IG_QUEST_LIST_OPEN)
    if StaticPopup_Visible("XP_LOSS") then StaticPopup_Hide("XP_LOSS") end
end
function shared:OnHide()
    self.gossipOptions={}
    if self.interactionIsContinuing then self.interactionIsContinuing=nil;return end
    PlaySound(SOUNDKIT.IG_QUEST_LIST_CLOSE)
    C_GossipInfo.CloseGossip()
end
function shared:SetGossipTitle(title) self:SetTitle(title) end
function shared:AvailableQuestButtonInit(button,data)
    button:Setup(data.info)
    if self.tutorialMode then table.insert(self.tutorialButtons,button) end
end
local templates={"GossipGreetingTextTemplate","GossipSpacerFrameTemplate","GossipTitleOptionButtonTemplate",
    "GossipTitleActiveQuestButtonTemplate","GossipTitleAvailableQuestButtonTemplate"}
local keys={"greetingTextFrame",nil,"titleOptionButton","activeQuestButton","availableQuestButton"}
function shared:UpdateScrollBox()
    self.tutorialButtons,self.tutorialMode={},nil
    local view=CreateScrollBoxListLinearView()
    view:SetElementExtentCalculator(function(_,data)
        if data.greetingTextFrame then
            local text=data.greetingTextFrame.GreetingText
            text:SetText(data.text)
            return text:GetHeight()
        end
        local b=data.titleOptionButton or data.availableQuestButton or data.activeQuestButton
        if not b then return 16 end
        b:Setup(data.info)
        return b:GetHeight()
    end)
    local function greeting(f,data)
        self:RegisterFontString(f.GreetingText)
        f:Setup(data.text)
    end
    local function button(b,data)
        self:RegisterFontString(b:GetFontString())
        b:Setup(data.info)
    end
    local initializers={greeting,nil,button,button,button}
    view:SetElementFactory(function(factory,data)
        local kind=data.buttonType
        if templates[kind] then factory(templates[kind],initializers[kind]) end
    end)
    ScrollUtil.InitScrollBoxListWithScrollBar(self.GreetingPanel.ScrollBox,self.GreetingPanel.ScrollBar,view)
end
local measure={}
function shared:Update()
    self.buttons={}
    if not measure[1] then
        for _,kind in ipairs({1,3,4,5}) do
            measure[kind]=CreateFrame(kind==1 and "Frame" or "Button",nil,self,templates[kind])
        end
    end
    local p=CreateDataProvider()
    p:Insert({buttonType=1,text=C_GossipInfo.GetText() or "",greetingTextFrame=measure[1]})
    p:Insert({buttonType=2})
    p:Insert({buttonType=2})
    local index=1
    local function group(kind,rows)
        for _,info in ipairs(rows) do
            p:Insert({buttonType=kind,info=info,index=index,[keys[kind]]=measure[kind]})
            index=index+1
        end
        if kind~=3 and #rows>0 then p:Insert({buttonType=2}) end
        return #rows>0
    end
    local available=group(5,C_GossipInfo.GetAvailableQuests())
    if not era then self.hasAvailableQuests=available end
    self.hasActiveQuests=group(4,C_GossipInfo.GetActiveQuests())
    group(3,self.gossipOptions)
    self.GreetingPanel.ScrollBox:SetDataProvider(p,ScrollBoxConstants.RetainScrollPosition)
    self:SetGossipTitle(UnitName("npc"))
    if UnitExists("npc") then self:SetPortraitToUnit("npc")
    else self:SetPortraitToAsset("Interface\\QuestFrame\\UI-QuestLog-BookIcon") end
    self:UpdateTheme()
end
for k,v in pairs(shared) do frame[k]=v end
function frame:OnLoad()
    if era then
        self:RegisterEvent("GOSSIP_SHOW")
        self:RegisterEvent("GOSSIP_CLOSED")
    end
    self:RegisterEvent("QUEST_LOG_UPDATE")
    self:UpdateScrollBox()
    if era then self.Inset:SetPoint("BOTTOMRIGHT",self,"BOTTOMRIGHT",-27,24)
    else
        Settings.SetOnValueChangedCallback("PROXY_QUEST_TEXT_CONTRAST",function() self:UpdateScrollBox() end)
        self:RegisterForTransitions()
    end
end
function frame:OnEvent(event,continuing)
    if era and event=="GOSSIP_SHOW" then
        self:HandleShow()
        self.FriendshipStatusBar:Update()
        self:Update()
    elseif era and event=="GOSSIP_CLOSED" then self:HandleHide(continuing)
    elseif event=="QUEST_LOG_UPDATE" and (GossipFrame.hasActiveQuests or not era and GossipFrame.hasAvailableQuests) then
        self:Update()
    end
end
if era then
    -- Classic overrides the shared method after copying it to GossipFrameMixin.
    function shared:SetGossipTitle(title) self.NameFrame.Name:SetText(title) end
else
    function frame:HandleShow(kit)
        GossipFrameSharedMixin.HandleShow(self,kit)
        self:RegisterBackgroundTexture(self.Background,kit)
        self.FriendshipStatusBar:Update()
        self:Update()
    end
    function frame:Update()
        GossipFrameSharedMixin.Update(self)
        if not InputUtil.IsGamepadUIEnabled() then return end
        for _,b in ipairs(self.GreetingPanel.ScrollBox:GetFrames() or {}) do
            if b:IsObjectType("Button") and b:IsShown() then
                SmartNavigation:SelectButton(b)
                SmartNavigation:ShowCursor()
                return
            end
        end
        SmartNavigation:SelectFirstButton()
    end
    function frame:SetGossipTutorialMode(mode)
        self.tutorialMode,self.tutorialButtons=mode,{}
        self.GreetingPanel.GoodbyeButton:SetShown(not mode)
    end
    function frame:GetTutorialButtons() return self.tutorialButtons end
    function frame:InitializeGamepad()
        self.GreetingPanel.GoodbyeButton:Hide()
        GossipFrameCloseButton:Hide()
    end
    function frame:UninitializeGamepad()
        self.GreetingPanel.GoodbyeButton:Show()
        GossipFrameCloseButton:Show()
    end
    function frame:RegisterForTransitions()
        InputUtil.RegisterForInterfaceTransitions(self,nil)
        InputUtil.RegisterGamepadSetup(self,GenerateClosure(self.SetUpGamepad,self))
        InputUtil.RegisterGamepadInit(self,GenerateClosure(self.InitializeGamepad,self))
        InputUtil.RegisterGamepadUninit(self,GenerateClosure(self.UninitializeGamepad,self))
    end
    function frame:SetUpGamepad()
        self.gamepadFooter=GamepadSharedUtility.CreatePromptedBindingFooter(self,"GossipFrameFooter")
        self.gamepadFooter:AddStandardSelectPrompt()
        self.gamepadFooter:AddStandardBackPrompt()
        self.gamepadFooter:Finalize()
        function GossipFrame.UnfocusGamepad() self.gamepadFooter:HideAndDeactivateBindings() end
        function GossipFrame.FocusGamepad()
            self.gamepadFooter:ShowAndActivateBindings()
            SmartNavigation:SetScrollFrameForFrame(self,self.GreetingPanel.ScrollBox)
            GamepadScrollBarHint:SetOwner(self.GreetingPanel.ScrollBar.Track.Thumb,"CENTER")
            GamepadScrollBarHint:Show()
        end
    end
end
bind(nil,api)
bind("GossipFrameSharedMixin",shared)
bind("GossipFrameMixin",frame)
local option={}
function option:Setup(info)
    self:SetID(info.orderIndex or 0)
    self.spellID=info.spellID
    local labels={}
    if bit.band(info.flags,1)~=0 then table.insert(labels,QUEST_PREPEND) end
    if bit.band(info.flags,4)~=0 then table.insert(labels,PLAY_MOVIE_PREPEND) end
    self:SetText(#labels>0 and GOSSIP_OPTION_PREPEND:format(table.concat(labels," "),info.name) or info.name)
    self.Icon:SetTexture(info.overrideIconID or info.icon)
    self.Icon:SetVertexColor(1,1,1,1)
    self:Resize()
    self:Show()
end
function option:OnClick() C_GossipInfo.SelectOptionByIndex(self:GetID()) end
bind("GossipOptionButtonMixin",option)
bind("GossipGreetingTextMixin",{Setup=function(self,text)
    self.GreetingText:SetText(text)
    self:Show()
    self:SetSize(270,self.GreetingText:GetHeight())
end})
if not era then
    local title,quest={},{}
    function title:OnEnter()
        if self.spellID then
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            GameTooltip:SetSpellByID(self.spellID)
            GameTooltip:Show()
        end
    end
    function title:OnLeave() GameTooltip:Hide() end
    function quest:CancelCallback()
        if self.cancelCallback then self.cancelCallback();self.cancelCallback=nil end
    end
    function quest:AddCallbackForQuest(id,cb)
        self:CancelCallback()
        self.cancelCallback=QuestEventListener:AddCancelableCallback(id,cb)
    end
    function quest:OnHide() self:CancelCallback() end
    function quest:UpdateTitleForQuest(id,text,ignored,trivial)
        GossipSharedQuestButtonMixin.UpdateTitleForQuest(self,id,text,ignored,trivial)
        self:AddCallbackForQuest(id,UpdateTitle)
    end
    bind("GossipTitleButtonMixin",title)
    bind("GossipQuestButtonMixin",quest)
end
