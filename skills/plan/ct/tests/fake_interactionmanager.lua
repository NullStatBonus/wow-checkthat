-- Blizzard_UIPanels_Game/Shared/PlayerInteractionFrameManager.lua
local st,installed,era=...
local mixin=rawget(_G,"PlayerInteractionFrameManagerMixin")
if not mixin then return end
local function bind(t,key,fn)
    local path=t==_G and key or "PlayerInteractionFrameManagerMixin."..key
    if st.generated[path] and t[key]==st.generated[path] then
        t[key],st.generated[path],st.installedFrom[path]=fn,nil,"fake_interactionmanager.lua"
        installed[#installed+1]=path
    end
end
local registry,conditions={},{}
local kinds=Enum.PlayerInteractionType
local function validate(kind,row,isCondition)
    local api=isCondition and "SetPlayerInteractionConditions" or "RegisterPlayerInteraction"
    local name=isCondition and "conditions" or "frameInfo"
    local function check(value,key,expected)
        if type(value)~=expected then error(api.." expected "..key.." to be a "..expected..".") end
    end
    check(kind,"interactionType","number")
    check(row,name,"table")
    if not isCondition then check(row.frame,"frameInfo.frame","string") end
    for _,action in ipairs({"load","show","hide"}) do
        local field=action..(isCondition and "Condition" or "Func")
        if row[field] then check(row[field],name.."."..field,"function") end
    end
    return row
end
bind(_G,"RegisterPlayerInteraction",function(kind,row) registry[kind]=validate(kind,row,false) end)
bind(_G,"SetPlayerInteractionConditions",function(kind,row) conditions[kind]=validate(kind,row,true) end)
local function dispatch(kind,show)
    local info=registry[kind]
    if not info then return end
    local panel=_G[info.frame]
    if not show and not panel then return end
    local gates=conditions[kind]
    if show and not panel and info.loadFunc and (not gates or not gates.loadCondition or gates.loadCondition()) then
        info.loadFunc()
        panel=_G[info.frame]
    end
    local action=show and "show" or "hide"
    local gate=gates and gates[action.."Condition"]
    if gate and not gate() then return end
    local key=action.."Func"
    if info[key] then
        if type(info[key])=="string" then info[key]=_G[info[key]] end
        if info[key] then info[key]() end
    elseif show then ShowUIPanel(panel,info.forceShow)
    else HideUIPanel(panel) end
end
local open,close="PLAYER_INTERACTION_MANAGER_FRAME_SHOW","PLAYER_INTERACTION_MANAGER_FRAME_HIDE"
bind(mixin,"ShowFrame",function(_,kind) dispatch(kind,true) end)
bind(mixin,"HideFrame",function(_,kind) dispatch(kind,false) end)
bind(mixin,"OnLoad",function(self)
    self:RegisterEvent(open)
    self:RegisterEvent(close)
end)
bind(mixin,"OnEvent",function(self,event,kind)
    if event==open then self:ShowFrame(kind)
    elseif event==close then self:HideFrame(kind) end
end)

if era then
    -- Classic keeps a fixed dispatch table. Resolve named callbacks only at first use.
    local function add(kind,frame,show,hide,load,force)
        if kinds[kind] then registry[kinds[kind]]={frame=frame,showFunc=show,hideFunc=hide,loadFunc=load,forceShow=force} end
    end
    add("Merchant","MerchantFrame","MerchantFrame_MerchantShow","MerchantFrame_MerchantClosed")
    for _,kind in ipairs({"Banker","AccountBanker","CharacterBanker"}) do add(kind,"BankFrame","BankFrame_Open") end
    add("Trainer","ClassTrainerFrame","ClassTrainerFrame_Show","ClassTrainerFrame_Hide",ClassTrainerFrame_LoadUI)
    add("AlliedRaceDetailsGiver","AlliedRacesFrame",nop,nil,AlliedRaces_LoadUI)
    add("GuildBanker","GuildBankFrame",nil,nil,GuildBankFrame_LoadUI)
    add("Registrar","GuildRegistrarFrame")
    add("GuildTabardVendor","TabardFrame","TabardFrame_Open")
    add("PersonalTabardVendor","TabardFrame","TabardFrame_Open")
    add("MailInfo","MailFrame","MailFrame_Show","MailFrame_Hide")
    add("Auctioneer","AuctionHouseFrame",function()
        if GameLimitedMode_IsActive() then
            UIErrorsFrame:AddExternalErrorMessage(ERR_FEATURE_RESTRICTED_TRIAL)
            C_AuctionHouse.CloseAuctionHouse()
        else ShowUIPanel(AuctionHouseFrame) end
    end)
    add("Transmogrifier","TransmogFrame",nil,nil,Transmog_LoadUI)
    add("BlackMarketAuctioneer","BlackMarketFrame","BlackMarketFrame_Show","BlackMarketFrame_Hide",BlackMarket_LoadUI)
    add("WorldMap","WorldMapFrame",nop)
    add("GarrArchitect","GarrisonBuildingFrame",nil,nil,Garrison_LoadUI)
    add("Trophy","GarrisonMonumentFrame",function()
        if C_Trophy and C_Trophy.MonumentLoadList then C_Trophy.MonumentLoadList() end
    end,nil,Garrison_LoadUI)
    add("ObliterumForge","ObliterumForgeFrame",nil,nil,ObliterumForgeFrame_LoadUI)
    add("ScrappingMachine","ScrappingMachineFrame",nil,nil,ScrappingMachineFrame_LoadUI)
    add("ContributionCollector","ContributionCollectionFrame",nil,nil,function() UIParentLoadAddOn("Blizzard_Contribution") end)
    add("AzeriteRespec","AzeriteRespecFrame",nil,nil,AzeriteRespecFrame_LoadUI)
    add("IslandQueue","IslandsQueueFrame",nil,nil,IslandsQueue_LoadUI)
    add("ItemInteraction","ItemInteractionFrame",nil,nil,ItemInteraction_LoadUI)
    add("ChromieTime","ChromieTimeFrame",nil,nil,ChromieTimeFrame_LoadUI)
    add("WeeklyRewards","WeeklyRewardsFrame",nil,nil,WeeklyRewards_LoadUI,true)
    add("Renown","CovenantRenownFrame",nil,nil,CovenantRenown_LoadUI)
    add("ItemUpgrade","ItemUpgradeFrame","ItemUpgradeFrame_Show","ItemUpgradeFrame_Hide",ItemUpgrade_LoadUI)
    add("AdventureJournal","EncounterJournal",function()
        if C_AdventureJournal.CanBeShown() then ShowUIPanel(EncounterJournal) EJSuggestFrame_OpenFrame() end
    end,nil,EncounterJournal_LoadUI)
else
    RegisterPlayerInteraction(kinds.GuildRename,{frame="GuildRenameFrame",showFunc=function() GuildRenameFrame:BeginInteraction() end})
    -- Use the stock bootstrap when the local UI source provides it.
    bind(_G,"WeeklyRewards_LoadUI",function() return LoadAddOnWithErrorHandling("Blizzard_WeeklyRewards") end)
    bind(_G,"WeeklyRewards_ShowUI",function()
        if WeeklyRewards_LoadUI() then ShowUIPanel(WeeklyRewardsFrame,true) end
    end)
    RegisterPlayerInteraction(kinds.WeeklyRewards,{frame="WeeklyRewardsFrame",loadFunc=WeeklyRewards_LoadUI,showFunc=WeeklyRewards_ShowUI})
end
-- Source import suppresses event registration. Keep one active manager per client.
local frame=Mixin(CreateFrame("Frame"),mixin)
frame:SetScript("OnEvent",mixin.OnEvent)
frame:OnLoad()
