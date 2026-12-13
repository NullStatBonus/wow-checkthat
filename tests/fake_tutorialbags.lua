-- Forever Blizzard_Tutorials/{StateMachineUtil,StateMachineTutorialUtil,BagTutorialUtil}.lua.
local st,installed,era=...
if era or not rawget(_G,"BagTutorialQueue") then return end
local function bind(name,methods,base)
    local target=rawget(_G,name)
    if not target then return end
    if base then
        for key,fn in pairs(base) do
            if not methods[key] then methods[key]=fn end
        end
    end
    for key,fn in pairs(methods) do
        local path=name.."."..key
        if st.generated[path] and target[key]==st.generated[path] then
            target[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_tutorialbags.lua"
            installed[#installed+1]=path
        end
    end
end

local machine={}
function machine:AddState(name,start,stop)
    self.states=self.states or {}
    self.states[name]={onBegin=start,onEnd=stop}
end
function machine:GetState(name) return self.states and self.states[name] end
function machine:SetInitialStateName(name) self.initialStateName=name end
function machine:GetInitialStateName() return self.initialStateName end
function machine:GetActiveStateName() return self.activeStateName end
function machine:CallStateTransition(name,key,...)
    local state=self:GetState(name)
    if not state then return false end
    self[state[key]](self,...)
    return true
end
function machine:Deactivate()
    local name=self.activeStateName
    self.activeStateName=nil
    if name then self:CallStateTransition(name,"onEnd") end
end
function machine:BeginState(name,...)
    self:Deactivate()
    if self:CallStateTransition(name,"onBegin",...) then self.activeStateName=name end
end
function machine:BeginInitialState() self:BeginState(self:GetInitialStateName()) end
bind("TutorialStateMachineMixin",machine)

local tutorial={}
function tutorial:SetTutorialFlagType(cvar,flag) self.cvar,self.cvarFlag=cvar,flag end
function tutorial:GetTutorialCVar() return self.cvar end
function tutorial:GetTutorialFlag() return self.cvarFlag end
function tutorial:IsTutorialFlagSet()
    if not C_CVar.AreCVarsLoaded() then return false end
    local completed=GetCVarBitfield(self:GetTutorialCVar(),self:GetTutorialFlag())
    return completed
end
function tutorial:MarkTutorialComplete() SetCVarBitfield(self:GetTutorialCVar(),self:GetTutorialFlag(),true) end
function tutorial:IsComplete() return false end
function tutorial:GetSystem() return nil end
function tutorial:IsShowingTutorialHelp() return HelpTip:IsShowingAnyInSystem(self:GetSystem()) end
function tutorial:CheckComplete(force)
    if force or self:IsComplete() then
        self:MarkTutorialComplete()
        self:Deactivate()
    end
end
function tutorial:AcknowledgeTutorial() self:CheckComplete(true) end
function tutorial:RestartTutorial()
    HelpTip:HideAllSystem(self:GetSystem())
    self:BeginInitialState()
end
bind("StateMachineBasedTutorialMixin",tutorial,machine)

local help={}
function help:Init(infos,system,states,initial,cvar,flag)
    self.helpTipInfos,self.helpTipSystemName=infos,system
    for _,state in pairs(states) do
        local start,stop="StartPhase_"..state,"StopPhase_"..state
        self[start]=self[start] or function(t) t:ShowHelpTipByState(state) end
        self[stop]=self[stop] or function(t) t:HideHelpTipByState(state) end
        self:AddState(state,start,stop)
    end
    self:SetInitialStateName(initial)
    self:SetTutorialFlagType(cvar,flag)
end
function help:ShowHelpTipByState(state)
    local info=self.helpTipInfos[state]
    self.helpTipParent,self.relativeRegion=info.parent,info.relativeRegion or info.parent
    HelpTip:Show(self.helpTipParent,info,self.relativeRegion)
end
function help:HideHelpTipByState(state)
    HelpTip:Hide(self.helpTipParent,self.helpTipInfos[state].text)
    self.helpTipParent=nil
end
function help:IsComplete() return self:IsTutorialFlagSet() end
function help:GetSystem() return self.helpTipSystemName end
function help:AcknowledgeTutorial()
    if self:IsShowingTutorialHelp() then HelpTip:HideAllSystem(self:GetSystem()) end
    StateMachineBasedTutorialMixin.AcknowledgeTutorial(self)
end
bind("HelpTipStateMachineBasedTutorialMixin",help,tutorial)

local queue={}
BagTutorialQueue.queue=BagTutorialQueue.queue or {}
function queue.AddToQueue(t) table.insert(BagTutorialQueue.queue,t) end
function queue.GetQueueFront() return BagTutorialQueue.queue[1] end
function queue.IsInQueue(t) return tContains(BagTutorialQueue.queue,t) end
function queue.StartNext()
    local list=BagTutorialQueue.queue
    table.remove(list,1)
    if list[1] then list[1]:BeginInitialState() end
end
bind("BagTutorialQueue",queue)

local bag={}
function bag:Init(infos,system,cvar,flag)
    self.helpTipInfos,self.helpTipSystem=infos,system
    for _,state in ipairs({"ListenForBagUpdate","TellPlayerToOpenBags","PointAtItem"}) do
        self:AddState(state,"StartPhase_"..state,"StopPhase_"..state)
    end
    self:SetInitialStateName("ListenForBagUpdate")
    self:SetTutorialFlagType(cvar,flag)
end
function bag:GetSystem() return self.helpTipSystem end
function bag:BeginInitialState()
    if not BagTutorialQueue.IsInQueue(self) then BagTutorialQueue.AddToQueue(self) end
    if BagTutorialQueue.GetQueueFront()==self then self:BeginState(self:GetInitialStateName()) end
end
function bag:StartPhase_ListenForBagUpdate()
    EventRegistry:RegisterFrameEventAndCallback("BAG_UPDATE_DELAYED",self.OnBagUpdate,self)
end
function bag:StopPhase_ListenForBagUpdate()
    EventRegistry:UnregisterFrameEventAndCallback("BAG_UPDATE_DELAYED",self)
end
function bag:StartPhase_TellPlayerToOpenBags()
    HelpTip:Show(UIParent,self.helpTipInfos[BagTutorialHelpTipKeys.OpenBagsInfo],MainMenuBarBackpackButton)
    EventRegistry:RegisterCallback("ContainerFrame.OpenBag",self.CheckOpenInventory,self)
end
function bag:StopPhase_TellPlayerToOpenBags()
    EventRegistry:UnregisterCallback("ContainerFrame.OpenBag",self)
    HelpTip:HideAllSystem(self:GetSystem())
end
function bag:StartPhase_PointAtItem()
    local data=self.pointAtBagData
    local button=ContainerFrameUtil_GetItemButtonAndContainer(data.bagID,data.slotID)
    HelpTip:Show(UIParent,self.helpTipInfos[BagTutorialHelpTipKeys.ItemInfo],button)
    EventRegistry:RegisterCallback("ContainerFrame.CloseAllBags",function()
        if self.pointAtBagData then self:RestartTutorial() self:OnBagUpdate() end
    end,self)
    EventRegistry:RegisterFrameEventAndCallback("ITEM_LOCKED",function(_,id,slot)
        local point=self.pointAtBagData
        if point and point.bagID==id and point.slotID==slot then self:RestartTutorial() end
    end,self)
    EventRegistry:RegisterFrameEventAndCallback("BAG_CONTAINER_UPDATE",function() self:CheckComplete() end,self)
end
function bag:StopPhase_PointAtItem()
    HelpTip:HideAllSystem(self:GetSystem())
    EventRegistry:UnregisterCallback("ContainerFrame.CloseAllBags",self)
    EventRegistry:UnregisterFrameEventAndCallback("ITEM_LOCKED",self)
end
function bag:IsValidItem(link) return false end
function bag:HasItemInInventory()
    self.pointAtBagData=nil
    ItemUtil.IteratePlayerInventory(function(location)
        local id,slot=location:GetBagAndSlot()
        local info=id and slot and C_Container.GetContainerItemInfo(id,slot)
        if info and self:IsValidItem(info.hyperlink) then
            self.pointAtBagData={bagID=id,slotID=slot}
            return true
        end
    end)
    return self.pointAtBagData~=nil
end
function bag:OnBagUpdate()
    if self:HasItemInInventory() then self:CheckOpenInventory() end
end
function bag:CheckOpenInventory()
    if IsAnyStandardHeldBagOpen() then self:BeginState("PointAtItem")
    elseif self:GetActiveStateName()~="TellPlayerToOpenBags" then self:BeginState("TellPlayerToOpenBags") end
end
function bag:MarkTutorialComplete()
    StateMachineBasedTutorialMixin.MarkTutorialComplete(self)
    -- Keep the completion listener through restarts, including an item lock.
    EventRegistry:UnregisterFrameEventAndCallback("BAG_CONTAINER_UPDATE",self)
    if BagTutorialQueue.IsInQueue(self) then BagTutorialQueue.StartNext() end
end
bind("BagTutorialBaseMixin",bag,tutorial)
