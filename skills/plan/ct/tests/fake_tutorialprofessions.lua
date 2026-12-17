-- Forever Blizzard_Tutorials/Blizzard_Tutorials_Professions.lua.
local st,installed,era=...
if era or not st.installTutorialClass then return end
local first=class("FirstProfessionTutorial",Class_TutorialBase)
local watcher=class("FirstProfessionWatcher",Class_TutorialBase)
local inventory=class("ProfessionInventoryWatcher",Class_TutorialBase)
local flag=LE_FRAME_TUTORIAL_FIRST_PROFESSION
local function shown() return GetCVarBitfield("closedInfoFrames",flag) end
function watcher:OnBegin() end
function inventory:OnBegin() end
function first:OnInitialize() end
function watcher:OnInitialize()
    if shown() or PlayerHasPrimaryProfession() then self:Complete() end
end
function watcher:StartWatching() Dispatcher:RegisterEvent("SKILL_LINES_CHANGED",self) end
function watcher:StopWatching() Dispatcher:UnregisterEvent("SKILL_LINES_CHANGED",self) end
function watcher:SKILL_LINES_CHANGED()
    if PlayerHasPrimaryProfession() and not shown() then TutorialManager:Queue(Class_FirstProfessionTutorial.name) end
end
function watcher:OnInterrupt() self:Complete() end
function watcher:OnComplete() self:StopWatching() end
function inventory:OnInitialize()
    if not CanShowProfessionEquipmentTutorial() then self:Complete() end
end
function inventory:StartWatching()
    Dispatcher:RegisterEvent("BAG_UPDATE_DELAYED",self)
    Dispatcher:RegisterEvent("SKILL_LINES_CHANGED",self)
end
function inventory:StopWatching()
    Dispatcher:UnregisterEvent("BAG_UPDATE_DELAYED",self)
    Dispatcher:UnregisterEvent("SKILL_LINES_CHANGED",self)
end
function inventory:BAG_UPDATE_DELAYED()
    if CanShowProfessionEquipmentTutorial() then TutorialManager:Queue(Class_ProfessionGearCheckingService.name)
    else TutorialManager:StopWatcher(self:Name(),true) end
end
inventory.SKILL_LINES_CHANGED=inventory.BAG_UPDATE_DELAYED
inventory.OnInterrupt,inventory.OnComplete=watcher.OnInterrupt,watcher.OnComplete

function first:CanBegin() return PlayerHasPrimaryProfession() and not shown() end
function first:OnBegin()
    if not self:CanBegin() then TutorialManager:Finished(self:Name()) end
    self.success=false
    EventRegistry:RegisterCallback("ProfessionsFrame.Show",function()
        self.success=true
        TutorialManager:Finished(self:Name())
    end)
    local function refresh() self:Update() end
    EventRegistry:RegisterCallback("ProfessionsBookFrame.Show",refresh,self)
    EventRegistry:RegisterCallback("ProfessionsBookFrame.Hide",refresh,self)
    Dispatcher:RegisterEvent("SKILL_LINES_CHANGED",self)
    self:Update()
end
function first:SKILL_LINES_CHANGED()
    if not PlayerHasPrimaryProfession() then TutorialManager:Finished(self:Name()) end
end
function first:GetHelptipSystem() return "First Time Profession" end
function first:HideAllHelptips() HelpTip:HideAllSystem(self:GetHelptipSystem()) end
function first:AcknowledgeTutorial()
    HelpTip:HideAllSystem(self:GetHelptipSystem())
    self.success=true
    TutorialManager:Finished(self:Name())
end
function first:Update()
    HelpTip:HideAllSystem(self:GetHelptipSystem())
    if self.success then TutorialManager:Finished(self:Name()) return end
    local book=ProfessionsBookFrame and ProfessionsBookFrame:IsVisible()
    local info={buttonStyle=HelpTip.ButtonStyle.Close,targetPoint=HelpTip.Point.TopEdgeCenter,
        system=self:GetHelptipSystem(),autoHorizontalSlide=true,
        onAcknowledgeCallback=function() self:AcknowledgeTutorial() end}
    if book then
        info.text=PROFESSIONS_NEW_TUTORIAL_ICON
        HelpTip:Show(UIParent,info,PrimaryProfession1SpellButtonBottom)
    else
        info.text=PROFESSIONS_NEW_TUTORIAL
        HelpTip:Show(UIParent,info,ProfessionMicroButton)
        MicroButtonPulse(ProfessionMicroButton)
    end
end
function first:OnInterrupt() TutorialManager:Finished(self:Name()) end
function first:OnComplete()
    HelpTip:HideAllSystem(self:GetHelptipSystem())
    if self.success then SetCVarBitfield("closedInfoFrames",flag,true) end
    EventRegistry:UnregisterCallback("ProfessionsFrame.Show",self)
    EventRegistry:UnregisterCallback("ProfessionsBookFrame.Show",self)
    EventRegistry:UnregisterCallback("ProfessionsBookFrame.Hide",self)
    Dispatcher:UnregisterEvent("SKILL_LINES_CHANGED",self)
end
for _,c in ipairs({first,watcher,inventory}) do st.installTutorialClass(c,"fake_tutorialprofessions.lua") end
