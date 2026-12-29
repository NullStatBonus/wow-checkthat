-- Blizzard_UIPanels_Game/{Classic,Mainline}/QuestFrame.lua and Vanilla/QuestLogFrame.lua.
local st, installed, era = ...
local function install(target,key,path,fn,replaceSource)
    if st.generated[path] and target[key]==st.generated[path] then
        installed[#installed+1] = path
    elseif not (replaceSource and st.installedFrom[path]=="blizzard-ui"
        or path=="QuestLogTitleButton_OnClick" and st.installedFrom[path]=="fake_blizzard.lua (nothing)") then return end
    target[key] = fn
    st.generated[path],st.installedFrom[path] = nil,"fake_questframe.lua"
end
local api = {}
if era then
    local dimensions = {[0]={width=384,height=512},{width=338,height=424},{width=338,height=424},
        {width=338,height=424},{width=338,height=496}}
    function api.GetQuestFrameSize()
        return dimensions[math.min(GetClassicExpansionLevel(),LE_EXPANSION_MISTS_OF_PANDARIA)]
    end
    function api.QuestFrame_SetAsLastShown(frame,spacer)
        spacer = spacer or QuestLogSpacerFrame
        spacer:SetPoint("TOP",frame,"BOTTOM",0,0)
    end
    function api.QuestLogTitleButton_OnClick(button)
        local index = button:GetID()+FauxScrollFrame_GetOffset(QuestLogListScrollFrame)
        if IsModifiedClick("CHATLINK") and ChatFrameUtil.GetActiveWindow() then
            if button.isHeader then return end
            ChatFrameUtil.InsertLink(button:GetText():gsub(" *(.*)","%1"))
        elseif IsShiftKeyDown() then
            if button.isHeader then return end
            if IsQuestWatched(index) then
                local id = GetQuestIDFromLogIndex(index)
                if id then
                    for i,watch in ipairs(QUEST_WATCH_LIST) do
                        if watch.id==id then table.remove(QUEST_WATCH_LIST,i) end
                    end
                    RemoveQuestWatch(index)
                    QuestWatch_Update()
                end
            else
                if GetNumQuestLeaderBoards(index)==0 then
                    UIErrorsFrame:AddMessage(QUEST_WATCH_NO_OBJECTIVES,1,.1,.1,1)
                    return
                end
                if GetNumQuestWatches()>=MAX_WATCHABLE_QUESTS then
                    UIErrorsFrame:AddMessage(QUEST_WATCH_TOO_MANY:format(MAX_WATCHABLE_QUESTS),1,.1,.1,1)
                    return
                end
                AutoQuestWatch_Insert(index,QUEST_WATCH_NO_EXPIRE)
                QuestWatch_Update()
            end
        end
        QuestLog_SetSelection(index)
        QuestLog_Update()
    end
else
    function api.QuestFrame_RegisterForTransitions(f)
        InputUtil.RegisterForInterfaceTransitions(f,nil)
        InputUtil.RegisterGamepadSetup(f,GenerateClosure(QuestFrame_SetupGamepad,f))
        InputUtil.RegisterGamepadInit(f,GenerateClosure(QuestFrame_InitializeGamepad,f))
        InputUtil.RegisterGamepadUninit(f,GenerateClosure(QuestFrame_UninitializeGamepad,f))
    end
    -- Blizzard_AccessibilityTemplates/QuestTextContrast.lua.
    local contrast = {}
    local function setting(value) return tonumber(value or GetCVarNumberOrDefault("QuestTextContrast")) end
    local backgrounds = {[0]="QuestBG-Parchment","QuestBG-Parchment-Accessibility","QuestBG-Parchment-Accessibility2",
        "QuestBG-Parchment-Accessibility3","QuestBG-Parchment-Accessibility4"}
    local details = {[0]="QuestDetailsBackgrounds","QuestDetailsBackgrounds-Accessibility",
        "QuestDetailsBackgrounds-Accessibility_Light","QuestDetailsBackgrounds-Accessibility_Medium","QuestDetailsBackgrounds-Accessibility_Dark"}
    function contrast.IsEnabled(value) return setting(value)>0 end
    function contrast.UseLightText(value) return setting(value)==4 end
    function contrast.GetBackgroundAtlas(value) return backgrounds[value or 0] end
    function contrast.GetDefaultBackgroundAtlas() return QuestTextContrast.GetBackgroundAtlas(setting()) end
    function contrast.GetDefaultDetailsBackgroundAtlas(value) return details[setting(value)] end
    function contrast.GetTextureKitBackgroundAtlas(kit)
        if kit then
            local name = GetFinalNameFromTextureKit("QuestBG-%s",kit)
            if C_Texture.GetAtlasInfo(name) then return name end
        end
        return QuestTextContrast.GetDefaultBackgroundAtlas()
    end
    for key,fn in pairs(contrast) do install(QuestTextContrast,key,"QuestTextContrast."..key,fn) end
end

function api.QuestFrame_GetMaterial()
    local material = GetQuestBackgroundMaterial()
    if era then return material or "Parchment" end
    local contrast = QuestTextContrast.IsEnabled()
    if contrast or not material then return "Parchment",not contrast end
    return material,false
end
local function colors(material)
    if not era and QuestTextContrast.UseLightText() then material = "Stone" end
    return GetMaterialTextColors(material)
end
function api.QuestFrame_SetTextColor(label,material)
    local body = colors(material)
    label:SetTextColor(unpack(body))
end
function api.QuestFrame_SetTitleTextColor(label,material)
    local _,title = colors(material)
    label:SetTextColor(unpack(title))
end
function api.QuestFrame_SetMaterial(frame,material)
    for _,corner in ipairs({"TopLeft","TopRight","BotLeft","BotRight"}) do
        local key = "Material"..corner
        local region = era and _G[frame:GetName()..key] or frame[key]
        region:SetShown(material~="Parchment")
        if material~="Parchment" then region:SetTexture([[Interface\ItemTextFrame\ItemText-]]..material.."-"..corner) end
    end
    if not era then frame.Bg:SetAtlas(QuestTextContrast.GetDefaultBackgroundAtlas()) end
end

function api.QuestFrame_SetPortrait()
    if era then QuestFrameNpcNameText:SetText(UnitName("questnpc"))
    else QuestFrame:SetTitle(UnitName("questnpc")) end
    if UnitExists("questnpc") then SetPortraitTexture(QuestFramePortrait,"questnpc")
    else QuestFramePortrait:SetTexture([[Interface\QuestFrame\UI-QuestLog-BookIcon]]) end
end
function api.QuestFrame_OnLoad(f)
    for _,event in ipairs({"QUEST_GREETING","QUEST_DETAIL","QUEST_PROGRESS","QUEST_COMPLETE","QUEST_FINISHED",
        "QUEST_ITEM_UPDATE","QUEST_LOG_UPDATE","UNIT_PORTRAIT_UPDATE","PORTRAITS_UPDATED","LEARNED_SPELL_IN_SKILL_LINE"}) do
        f:RegisterEvent(event)
    end
    if era then
        local size = GetQuestFrameSize()
        QuestFrame:SetSize(size.width,size.height)
    else QuestFrame_RegisterForTransitions(f) end
end
local panels = {QuestFrameGreetingPanel,QuestFrameDetailPanel,QuestFrameProgressPanel,QuestFrameRewardPanel}
-- The census retains the constructor but omits the Mainline OnLoad arguments, whichever OnShow is installed.
if not era then
    QuestFrameGreetingPanel.titleButtonPool = CreateFramePool("BUTTON", QuestFrameGreetingPanel, "QuestTitleButtonTemplate")
end
local function hidePanels()
    for _,panel in ipairs(panels) do panel:Hide() end
end
-- Vanilla and Mainline QuestFrame.xml start hidden. The panel OnShow
-- scripts hide the other three panels before presenting the active one.
hidePanels()
QuestFrame:Hide()
if not era then
    SplashFrame:Hide()
    if type(rawget(QuestFrame,"SetTitle"))~="function" then
        function QuestFrame:SetTitle(text) self.TitleContainer.TitleText:SetText(text) end
    end
end
-- Mainline's quest scroll frames inherit ScrollFrameTemplate. With Blizzard's scroll bar source, the census bar was never
-- set up, so run the template's OnLoad to make the real one. Wait for the first panel: the bar's buttons are not ready during setup.
local function prepareScrollBars()
    if era or st.installedFrom["ScrollBarMixin.Update"]~="blizzard-ui" or st.installedFrom.ScrollFrame_OnLoad~="blizzard-ui" then return end
    for _,name in ipairs({"QuestRewardScrollFrame","QuestProgressScrollFrame","QuestDetailScrollFrame","QuestGreetingScrollFrame"}) do
        local frame=_G[name]
        local bar=frame and frame.ScrollBar
        if bar and not bar.thumbAnchor then
            bar:Hide()
            frame.ScrollBar=nil
            ScrollFrame_OnLoad(frame)
        end
    end
end
local function present(panel)
    prepareScrollBars()
    hidePanels()
    panel:Show()
    if panel==QuestFrameGreetingPanel and not panel:GetScript("OnShow") then QuestFrameGreetingPanel_OnShow(panel) end
end
local function scrollToBegin(name)
    if era then _G[name.."ScrollBar"]:SetValue(0)
    else _G[name].ScrollBar:ScrollToBegin() end
end
local function offer(item)
    if era then
        QUEST_FRAME_AUTO_ACCEPT_QUEST_ID,QUEST_FRAME_AUTO_ACCEPT_QUEST_START_ITEM_ID = 0,0
        if item==nil or item==0 then return false end
        QUEST_FRAME_AUTO_ACCEPT_QUEST_ID,QUEST_FRAME_AUTO_ACCEPT_QUEST_START_ITEM_ID = GetQuestID(),item
        PlayAutoAcceptQuestSound()
    elseif QuestIsFromAdventureMap() then
        HideUIPanel(QuestLogPopupDetailFrame)
        return true
    elseif item~=nil and item~=0 then
        if QuestObjectiveTracker:AddAutoQuestPopUp(GetQuestID(),"OFFER",item) then PlayAutoAcceptQuestSound() end
    elseif QuestGetAutoAccept() and QuestIsFromAreaTrigger() then
        if QuestObjectiveTracker:AddAutoQuestPopUp(GetQuestID(),"OFFER") then PlayAutoAcceptQuestSound() end
    else return false end
    CloseQuest()
    return true
end
function api.QuestFrame_OnEvent(self,event,item)
    if event=="QUEST_FINISHED" then
        HideUIPanel(QuestFrame)
        hidePanels()
        return
    end
    if (event=="QUEST_ITEM_UPDATE" or event=="UNIT_PORTRAIT_UPDATE" or event=="PORTRAITS_UPDATED")
        and not QuestFrame:IsShown() then return end
    if event=="QUEST_GREETING" then present(QuestFrameGreetingPanel)
    elseif event=="QUEST_DETAIL" then
        if offer(item) then return end
        HideUIPanel(QuestLogPopupDetailFrame)
        present(QuestFrameDetailPanel)
    elseif event=="QUEST_PROGRESS" then
        HideUIPanel(QuestLogPopupDetailFrame)
        if era then
            if QuestLogDetailFrame then HideUIPanel(QuestLogDetailFrame) end
            HideUIPanel(GossipFrame)
        end
        present(QuestFrameProgressPanel)
    elseif event=="QUEST_COMPLETE" then
        HideUIPanel(QuestLogPopupDetailFrame)
        QuestFrameCompleteQuestButton:Enable()
        present(QuestFrameRewardPanel)
    elseif event=="QUEST_ITEM_UPDATE" then
        if QuestFrameDetailPanel:IsShown() then
            QuestInfo_ShowRewards()
            scrollToBegin("QuestDetailScrollFrame")
        elseif QuestFrameProgressPanel:IsShown() then
            QuestFrameProgressItems_Update()
            scrollToBegin("QuestProgressScrollFrame")
        elseif QuestFrameRewardPanel:IsShown() then
            QuestInfo_ShowRewards()
            scrollToBegin("QuestRewardScrollFrame")
        end
    elseif event=="QUEST_LOG_UPDATE" then
        if QuestFrameGreetingPanel:IsShown() then QuestFrameGreetingPanel_OnShow(QuestFrameGreetingPanel) end
        return
    elseif event=="LEARNED_SPELL_IN_SKILL_LINE" then
        if QuestInfoFrame.rewardsFrame:IsVisible() then
            QuestInfo_ShowRewards()
            scrollToBegin("QuestDetailScrollFrame")
        end
        return
    end
    if era or not SplashFrame:IsShown() then
        QuestFrame_SetPortrait()
        ShowUIPanel(QuestFrame)
        if not era and InputUtil.IsGamepadUIEnabled() then self.gamepadFooter:Refresh() end
    end
    if not era and not QuestFrame:IsShown() then hidePanels(); CloseQuest() end
end

-- Source handlers use a private watch list, panel scripts and contrast palette.
for key,fn in pairs(api) do
    install(_G,key,key,fn,key=="QuestFrame_OnEvent" or key=="QuestLogTitleButton_OnClick" or not era)
end
if not QuestFrame:GetScript("OnEvent") then QuestFrame:SetScript("OnEvent",QuestFrame_OnEvent) end
