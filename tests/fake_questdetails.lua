-- Classic QuestFrame, Vanilla QuestInfo, Wrath QuestMapFrame and shared QuestDataProvider.
local st,installed,era=...
local function bind(name,methods)
    local t=name and rawget(_G,name) or (not name and _G)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_questdetails.lua"
            installed[#installed+1]=path
        end
    end
end
local function quests() return st.character.state().quests or {} end
local function logged(id)
    for _,q in ipairs(quests()) do
        if not q.header and q.id==id then return q end
    end
end
local function giver() return st.character.state().questgiver or {} end
local function current() return giver().current or {} end
local currencies={required="requiredCurrencies",reward="rewardCurrencies",choice="choiceCurrencies"}
local function currency(kind,i)
    local row=(current()[currencies[kind]] or {})[i]
    if type(row)=="number" then return row end
    if row then return row.currencyID,row end
end
-- Mainline AutoQuestPopUpTracker passes a quest ID. No Vanilla call site.
if not era then
    bind(nil,{
        ShowQuestOffer=function(id)
            local q=logged(id)
            if not q then return end
            local state=st.character.state()
            state.questgiver=state.questgiver or {available={},active={}}
            local offer=CopyTable(q)
            -- The tracker click reopens the dialog without the original area trigger.
            offer.fromAreaTrigger=nil
            state.questgiver.current=offer
            st.fireEvent("QUEST_DETAIL")
        end,
        AcknowledgeAutoAcceptQuest=function()
            if QuestGetAutoAccept() then CloseQuest() end
        end,
    })
end
bind(nil,{
    IsAvailableQuestTrivial=function(i) return GetAvailableQuestInfo(i)==true end,
    IsActiveQuestLegendary=function(i) return ((giver().active or {})[i] or {}).legendary==true end,
    GetQuestPortraitGiver=function()
        local q=current()
        if q.portraitGiver then
            return q.portraitGiver,q.portraitGiverText,q.portraitGiverName,q.portraitGiverMount,q.portraitGiverModelSceneID
        end
    end,
    GetQuestPortraitTurnIn=function()
        local q=current()
        if q.portraitTurnIn then return q.portraitTurnIn,q.portraitTurnInText,q.portraitTurnInName end
    end,
    GetQuestBackgroundMaterial=function() return current().backgroundMaterial end,
    QuestFlagsPVP=function() return current().pvp==true end,
    GetQuestCurrencyID=function(kind,i) return (currency(kind,i)) end,
    GetQuestCurrencyInfo=function(kind,i)
        local id,row=currency(kind,i)
        row=row or id and C_CurrencyInfo.GetCurrencyInfo(id)
        if row then return row.name,row.texture or row.iconFileID,row.totalRewardAmount or row.quantity,row.quality end
    end,
    GetNumQuestItemDrops=function(i)
        local n=0
        while GetQuestLogItemDrop(n+1,i) do n=n+1 end
        return n
    end,
    GetQuestPOILeaderBoard=function(n,i) return GetQuestLogLeaderBoard(n,i) end,
    GetQuestFactionGroup=function(id) return (logged(id) or {}).factionGroup end,
    QuestMapUpdateAllQuests=function() return #C_QuestLog.GetQuestsOnMap(C_QuestLog.GetMapForQuestPOIs()) end,
    GetQuestIndexForTimer=function(n)
        for i=1,GetNumQuestLogEntries() do
            if (GetQuestLogTimeLeft(i) or 0)>0 then
                n=n-1
                if n==0 then return i end
            end
        end
    end,
    IsUnitOnQuestByQuestID=function(id,unit)
        local q=logged(id)
        return q~=nil and (unit=="player" or (q.party or {})[unit]==true)
    end,
    CanAbandonQuest=function(id)
        local q=logged(id)
        return q~=nil and q.canAbandon~=false
    end,
})
-- QuestTaskInfoDocumentation. A map with active task pins shows their objectives.
bind("C_TaskQuest",{
    GetQuestZoneID=function(id) if C_TaskQuest.IsActive(id) then return GetQuestUiMapID(id,true) end end,
    GetQuestProgressBarInfo=function(id) if C_TaskQuest.IsActive(id) then return logged(id).progress end end,
    DoesMapShowTaskQuestObjectives=function(map) return #C_TaskQuest.GetQuestsOnMap(map)>0 end,
    GetThreatQuests=function()
        local out={}
        for _,q in ipairs(quests()) do
            if q.isThreat and not q.header and (not q.expiresAt or q.expiresAt>GetTime()) then out[#out+1]=q.id end
        end
        return out
    end,
})
