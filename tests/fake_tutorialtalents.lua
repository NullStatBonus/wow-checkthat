-- Forever Blizzard_Tutorials/Blizzard_Tutorials_Classes.lua.
local st,installed,era=...
if era or st.installedFrom.class~="fake_tutorialbase.lua" then return end
local function record(path)
    if st.generated[path] then
        st.generated[path],st.installedFrom[path]=nil,"fake_tutorialtalents.lua"
        installed[#installed+1]=path
    end
end
local spec=class("ChangeSpec",Class_TutorialBase)
local points=class("TalentPoints",Class_TutorialBase)
local watcher=class("StarterTalentWatcher",Class_TutorialBase)
local quest=class("ChangeSpec_NPE",spec)
local npe=class("StarterTalentWatcher_NPE",watcher)
local specFlag,pointsFlag,starterFlag=LE_FRAME_TUTORIAL_SPEC_CHANGES,LE_FRAME_TUTORIAL_TALENT_CHANGES,LE_FRAME_TUTORIAL_TALENT_STARTER_HELP
local function closed(flag) return GetCVarBitfield("closedInfoFrames",flag) end
local function close(flag) SetCVarBitfield("closedInfoFrames",flag,true) end
if st.generated.AddSpecAndTalentTutorials then
    function AddSpecAndTalentTutorials()
        if Kiosk.IsEnabled() then return end
        if IsStarterTalentTutorialEnabled() and not closed(starterFlag) then TutorialManager:AddWatcher(watcher:new(),true) end
        local _,race=UnitRace("Player")
        local dragon=race=="Dracthyr"
        if not dragon and not closed(specFlag) and IsPlayerInitialSpec() then TutorialManager:AddTutorial(spec:new()) end
        if IsTalentTutorialEnabled() and not closed(pointsFlag) then TutorialManager:AddTutorial(points:new(),nil,dragon) end
    end
    record("AddSpecAndTalentTutorials")
end
local function listen(t,events,enable)
    for _,event in ipairs(events) do
        if enable then Dispatcher:RegisterEvent(event,t) else Dispatcher:UnregisterEvent(event,t) end
    end
end
local function callbacks(t,names,enable)
    for event,method in pairs(names) do
        local key="PlayerSpellsFrame."..event
        if enable then EventRegistry:RegisterCallback(key,t[method],t) else EventRegistry:UnregisterCallback(key,t) end
    end
end
local function finished(t) TutorialManager:Finished(t:Name()) end
local function pointer(t,text,button,y)
    t:ShowPointerTutorial(text,"DOWN",button,0,y,nil,"DOWN")
end
local updates={"PLAYER_TALENT_UPDATE","PLAYER_LEVEL_CHANGED"}
local specEvents={OpenFrame="EvaluateTalentFrame",CloseFrame="EvaluateTalentFrame",["SpecFrame.ActivateSpec"]="EnableHelp"}
-- Empty extension points in the client remain callable and uncredited.
function spec:OnInitialize() end
function spec:CleanUpCallbacks() end
function points:OnInitialize() end
function spec:CanBegin() return not not (C_SpecializationInfo.CanPlayerUseTalentSpecUI() and IsPlayerInitialSpec()) end
function spec:OnAdded()
    if self:CanBegin() then TutorialManager:Queue(self:Name()) else listen(self,updates,true) end
end
function spec:StartSelf()
    if self:CanBegin() then
        listen(self,updates,false)
        TutorialManager:Queue(self:Name())
    end
end
function spec:PLAYER_LEVEL_CHANGED() self:StartSelf() end
spec.PLAYER_TALENT_UPDATE=spec.PLAYER_LEVEL_CHANGED
local function delayedPointer(t) C_Timer.After(.1,function() t:ShowSpecButtonPointer() end) end
function spec:OnBegin()
    if closed(specFlag) then finished(self); return end
    callbacks(self,specEvents,true)
    delayedPointer(self)
end
function spec:ShowSpecButtonPointer()
    self:HidePointerTutorials()
    pointer(self,NPEV2_SPEC_TUTORIAL_GOSSIP_CLOSED,GetTalentMicroButton(),10)
    MicroButtonPulse(GetTalentMicroButton())
end
function spec:EvaluateTalentFrame()
    if PlayerSpellsFrame and PlayerSpellsFrame:IsShown() then
        self:HidePointerTutorials()
        self:EnableHelp(true)
        Dispatcher:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED",self)
    else self:ShowSpecButtonPointer() end
end
function spec:EnableHelp(value)
    if PlayerSpellsFrame then
        PlayerSpellsFrame:SetOpenToSpecTab(value)
        PlayerSpellsFrame.SpecFrame:ShowTutorialHelp(value)
    end
end
function spec:PLAYER_SPECIALIZATION_CHANGED()
    if IsPlayerInitialSpec() then return end
    close(specFlag)
    Dispatcher:UnregisterEvent("PLAYER_SPECIALIZATION_CHANGED",self)
    callbacks(self,specEvents,false)
    finished(self)
end
spec.OnInterrupt=finished
function spec:OnComplete()
    Dispatcher:UnregisterEvent("PLAYER_SPECIALIZATION_CHANGED",self)
    listen(self,updates,false)
    callbacks(self,specEvents,false)
    self:CleanUpCallbacks()
    self:EnableHelp(false)
    MicroButtonPulseStop(GetTalentMicroButton())
    self:HidePointerTutorials()
    TutorialManager:RemoveTutorial(self:Name())
end
function quest:OnAdded(id)
    self.specQuestID=id
    if C_QuestLog.GetLogIndexForQuestID(id)~=nil then
        if C_QuestLog.ReadyForTurnIn(id) then finished(self) else TutorialManager:Queue(self:Name()) end
    end
end
function quest:CanBegin() return not not QuestUtil.IsQuestActiveButNotComplete(self.specQuestID) end
function quest:OnBegin()
    if C_QuestLog.IsQuestFlaggedCompleted(self.specQuestID) then finished(self); return end
    callbacks(self,specEvents,true)
    Dispatcher:RegisterEvent("QUEST_REMOVED",self)
    if C_QuestLog.GetQuestObjectives(self.specQuestID)[1].finished then self:Complete() else delayedPointer(self) end
end
function quest:QUEST_REMOVED(id) if id==self.specQuestID then finished(self) end end
function quest:CleanUpCallbacks()
    Dispatcher:UnregisterEvent("QUEST_REMOVED",self)
    callbacks(self,specEvents,false)
end

local pointEvents={"PLAYER_TALENT_UPDATE","PLAYER_LEVEL_CHANGED","ACTIVE_COMBAT_CONFIG_CHANGED","QUEST_TURNED_IN"}
local open={OpenFrame="EvaluateTalentFrame"}
local tabs={CloseFrame="TalentTutorialFinished",TabSet="TalentsFrameTabSet"}
function points:HasReachedMaxClassTalentPoints()
    local _,level=C_ClassTalents.GetHeroTalentSpecsForClassSpec()
    return level and UnitLevel("player")>=level
end
function points:CanBegin() return not not (PlayerUtil.CanUseClassTalents() and C_ClassTalents.HasUnspentTalentPoints()) end
local function checkPoints(t,starting)
    local ready=t:CanBegin()
    if not ready and not t:HasReachedMaxClassTalentPoints() then return false end
    if starting then t:UnregisterDispatcherEvents() end
    if ready then TutorialManager:Queue(t:Name())
    else close(pointsFlag); TutorialManager:RemoveTutorial(t:Name()) end
    return true
end
function points:OnAdded(dragon)
    if closed(pointsFlag) then TutorialManager:RemoveTutorial(self:Name())
    elseif not checkPoints(self,false) then
        listen(self,updates,true)
        Dispatcher:RegisterEvent("ACTIVE_COMBAT_CONFIG_CHANGED",self)
        if dragon then Dispatcher:RegisterEvent("QUEST_TURNED_IN",self) end
    end
end
function points:StartSelf() checkPoints(self,true) end
points.PLAYER_LEVEL_CHANGED=spec.PLAYER_LEVEL_CHANGED
points.PLAYER_TALENT_UPDATE=spec.PLAYER_LEVEL_CHANGED
points.ACTIVE_COMBAT_CONFIG_CHANGED=spec.PLAYER_LEVEL_CHANGED
function points:QUEST_TURNED_IN() C_Timer.After(1,function() self:StartSelf() end) end
local function delayed(t) C_Timer.After(.1,function() t:EvaluateTalentFrame() end) end
function points:OnBegin()
    if self:CanBegin() then callbacks(self,open,true); delayed(self) else self:TalentTutorialFinished() end
end
function points:ShowTalentButtonPointer()
    self:HidePointerTutorials()
    if HelpTip:IsShowingAnyInSystem("MicroButtons") then HelpTip:HideAllSystem("MicroButtons") end
    pointer(self,TALENT_MICRO_BUTTON_UNSPENT_TALENTS,PlayerSpellsMicroButton,10)
    MicroButtonPulse(PlayerSpellsMicroButton)
end
function points:EvaluateTalentFrame()
    if not C_ClassTalents.HasUnspentTalentPoints() then self:TalentTutorialFinished()
    elseif PlayerSpellsFrame and PlayerSpellsFrame:IsShown() then
        self:HidePointerTutorials()
        callbacks(self,tabs,true)
        if not PlayerSpellsFrame.TalentsFrame:IsShown() then pointer(self,NPEV2_SELECT_TALENTS_TAB,PlayerSpellsFrame:GetTalentsTabButton(),-10) end
    else self:ShowTalentButtonPointer() end
end
points.TalentsFrameTabSet=delayed
function points:TalentTutorialFinished()
    callbacks(self,tabs,false)
    if C_ClassTalents.HasUnspentTalentPoints() then delayed(self) else finished(self) end
end
points.OnInterrupt=finished
function points:UnregisterDispatcherEvents() listen(self,pointEvents,false) end
function points:OnComplete()
    self:HidePointerTutorials()
    MicroButtonPulseStop(PlayerSpellsMicroButton)
    self:UnregisterDispatcherEvents()
    callbacks(self,tabs,false)
    callbacks(self,open,false)
    close(pointsFlag)
    TutorialManager:RemoveTutorial(self:Name())
end

local watchEvents={CloseFrame="TalentFrameClosed",["TalentTab.Show"]="DelayedEvaluateTalentFrame",
    ["SpecFrame.Show"]="DelayedEvaluateTalentFrame",["TalentTab.StarterBuild"]="StarterBuildSelected"}
local function dropdown() return PlayerSpellsFrame.TalentsFrame.LoadSystem.Dropdown end
function watcher:EvaluateTalentFrame()
    if PlayerSpellsFrame and PlayerSpellsFrame:IsShown() and C_ClassTalents.HasUnspentTalentPoints() then
        if self.Timer then self.Timer:Cancel() end
        if PlayerSpellsFrame.TalentsFrame:IsShown() then
            self.Timer=C_Timer.NewTimer(30,function() self:ShowStarterTalentsHelp(dropdown()) end)
            return
        end
    end
    self:HideStarterTalentsHelp()
end
function watcher:ShowStarterTalentsHelp(d)
    HelpTip:Hide(d,NPEV2_TALENTS_STARTER_BUILD)
    if closed(starterFlag) then return end
    d:RegisterCallback("OnMenuOpen",self.TalentFrameDropdownShow,self)
    HelpTip:Show(d,{text=NPEV2_TALENTS_STARTER_BUILD,cvarBitfield="closedInfoFrames",bitfieldFlag=starterFlag,
        buttonStyle=HelpTip.ButtonStyle.GotIt,targetPoint=HelpTip.Point.TopEdgeCenter,alignment=HelpTip.Alignment.Center,
        acknowledgeOnHide=false,handlesGlobalMouseEventCallback=function() return true end},d)
end
function watcher:HideStarterTalentsHelp()
    if not PlayerSpellsFrame then return end
    if self.Timer then self.Timer:Cancel() end
    HelpTip:Hide(dropdown(),NPEV2_TALENTS_STARTER_BUILD)
end
function watcher:TalentFrameDropdownShow(d)
    d:UnregisterCallback("OnMenuOpen",self)
    local event=DropdownButtonMixin.Event.OnMenuClose
    d:RegisterCallback(event,function()
        EventRegistry:UnregisterCallback(event,self)
        self:HideStarterTalentsHelp()
    end,self)
    self:ShowStarterTalentsHelp(d)
end
watcher.DelayedEvaluateTalentFrame=delayed
function watcher:StarterBuildSelected(value)
    if value then close(starterFlag); self:TalentFrameClosed() end
end
function watcher:TalentFrameClosed()
    self:HideStarterTalentsHelp()
    if closed(starterFlag) then TutorialManager:StopWatcher(self:Name(),true); self:Complete() end
end
function watcher:StartWatching()
    if closed(starterFlag) then TutorialManager:StopWatcher(self:Name(),true) else callbacks(self,watchEvents,true) end
end
function watcher:StopWatching() callbacks(self,watchEvents,false) end
function watcher:OnInterrupt() TutorialManager:StopWatcher(self:Name(),true) end
function watcher:OnComplete() self:HideStarterTalentsHelp() end
function npe:ShowStarterTalentsHelp(d)
    HelpTip:SetHelpTipsEnabled("NPEv2",true)
    watcher.ShowStarterTalentsHelp(self,d)
end
function npe:HideStarterTalentsHelp()
    if not PlayerSpellsFrame then return end
    watcher.HideStarterTalentsHelp(self)
    HelpTip:SetHelpTipsEnabled("NPEv2",false)
end

for _,c in ipairs({spec,quest,points,watcher,npe}) do st.installTutorialClass(c,"fake_tutorialtalents.lua") end
