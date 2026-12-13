-- Blizzard_UnitPopupShared, Classic/Vanilla and Mainline overrides, DifficultyUtil.
local st,installed,era=...
local function bind(name,methods)
    local t=name and rawget(_G,name) or (not name and _G)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_popupdifficulty.lua"
            installed[#installed+1]=path
        end
    end
end
local function button(name,methods) bind("UnitPopup"..name.."ButtonMixin",methods) end
local function member() return IsInGroup() and not UnitIsGroupLeader("player") end
local function restricted() return IsInGroup(LE_PARTY_CATEGORY_INSTANCE) or member() end
local function toggle()
    local _,_,id,_,_,_,dynamic=GetInstanceInfo()
    if dynamic and CanChangePlayerDifficulty() then return (select(7,GetDifficultyInfo(id))) end
end
local function legacy(id)
    if IsLegacyDifficulty~=st.generated.IsLegacyDifficulty then return IsLegacyDifficulty(id) end
    return id==3 or id==4 or id==5 or id==6
end
local function primary(id)
    if id==3 or id==4 then return 14 end
    if id==5 or id==6 then return 15 end
end
bind(nil,{
    NormalizeLegacyDifficultyID=function(id)
        if legacy(id) and id>4 then return id-2 end
        return id
    end,
    CheckToggleDifficulty=function(nextID,id)
        if legacy(nextID) then
            if legacy(id) then return NormalizeLegacyDifficultyID(id)==NormalizeLegacyDifficultyID(nextID) end
            return primary(nextID)==id
        end
        -- Vanilla checks legacy targets here, Mainline checks nonlegacy targets.
        if legacy(id)==era then return nextID==id end
    end,
})
bind("DifficultyUtil",{
    InStoryRaid=function() return select(3,GetInstanceInfo())==220 end,
    IsDungeonDifficultyEnabled=function()
        local inside,kind=IsInInstance()
        return not inside and kind~="raid" and not member() and not UnitPopupSharedUtil.HasLFGRestrictions()
    end,
    IsRaidDifficultyEnabled=function(id)
        if IsInInstance() or restricted() then return false end
        local nextID=toggle()
        if nextID then return CheckToggleDifficulty(nextID,id) end
        return true
    end,
    DoesCurrentRaidDifficultyMatch=function(id)
        local _,_,current,_,_,_,dynamic=GetInstanceInfo()
        if not dynamic then return GetBaseDifficultyID(GetRaidDifficultyID())==GetBaseDifficultyID(id) end
        current=GetBaseDifficultyID(current)
        if legacy(current) then return primary(current)==GetBaseDifficultyID(id) end
        return current==GetBaseDifficultyID(id)
    end,
})
local function storyTooltip() return RED_FONT_COLOR:WrapTextInColorCode(DIFFICULTY_LOCKED_REASON_STORY_RAID) end
for _,kind in ipairs({"DungeonDifficulty","RaidDifficulty"}) do
    button(kind,{IsEnabled=function() return not DifficultyUtil.InStoryRaid() end,GetTooltipText=storyTooltip})
end
button("DungeonDifficulty",{GetEntries=function()
    local entries={}
    for _,entry in ipairs({UnitPopupDungeonDifficulty1ButtonMixin,UnitPopupDungeonDifficulty2ButtonMixin,UnitPopupDungeonDifficulty3ButtonMixin}) do
        if not era or entry:IsSupported() then entries[#entries+1]=entry end
    end
    return entries
end})
for i,id in ipairs({1,2,era and 8 or 23}) do
    button("DungeonDifficulty"..i,{
        GetDifficultyID=function() return id end,
        IsSupported=function(self) return GetDifficultyInfo(self:GetDifficultyID()) end,
        IsChecked=function(self) return GetDungeonDifficultyID()==self:GetDifficultyID() end,
        IsEnabled=function(self) return DifficultyUtil.IsDungeonDifficultyEnabled(self:GetDifficultyID()) end,
        isDisabled=function()
            if member() then return true end
            return IsInInstance()
        end,
        OnClick=function(self)
            SetDungeonDifficultyID(self:GetDifficultyID())
            return MenuResponse.Close
        end,
    })
end
local function raidDisabled(self)
    if not era then return not DifficultyUtil.IsRaidDifficultyEnabled(self:GetDifficultyID()) end
    if restricted() then return true end
    return IsInInstance() and not toggle() or false
end
local function raidEnabled(self)
    local id=self:GetDifficultyID()
    if not era then return DifficultyUtil.IsRaidDifficultyEnabled(id) end
    local inside,kind=IsInInstance()
    if restricted() or inside and kind~="raid" then return false end
    local nextID=toggle()
    if inside and not nextID or nextID and not CheckToggleDifficulty(nextID,id) then return false end
    if id~=16 then return true end
    local minimum=MAX_PLAYER_LEVEL_TABLE and MAX_PLAYER_LEVEL_TABLE[LE_EXPANSION_MISTS_OF_PANDARIA]
    return minimum~=nil and UnitLevel("player")>=minimum
end
local function raidChecked(self)
    -- Vanilla's final comparison uses the button's own ID on both sides.
    if era then return not not select(7,GetInstanceInfo()) end
    return DifficultyUtil.DoesCurrentRaidDifficultyMatch(self:GetDifficultyID())
end
local function delegate(method)
    return function(self,context) return UnitPopupRaidDifficulty1ButtonMixin[method](self,context) end
end
for i,id in ipairs({14,15,16}) do
    button("RaidDifficulty"..i,{
        GetDifficultyID=function() return id end,
        IsEnabled=i==1 and raidEnabled or delegate("IsEnabled"),
        IsChecked=i==1 and raidChecked or delegate("IsChecked"),
        [i==1 and "IsDisabled" or "isDisabled"]=i==1 and raidDisabled or delegate("IsDisabled"),
        OnClick=function(self)
            SetRaidDifficulties(true,self:GetDifficultyID())
            return MenuResponse.Close
        end,
    })
end
local function legacyLocked() return IsInInstance() or restricted() or GetRaidDifficultyID()==16 end
for i,id in ipairs({3,4}) do
    button("LegacyRaidDifficulty"..i,{
        GetDifficultyID=function() return id end,
        IsDisabled=legacyLocked,
        IsEnabled=function() return not legacyLocked() and not toggle() end,
        IsChecked=function(self)
            local _,_,current,_,_,_,dynamic=GetInstanceInfo()
            if not dynamic then current=GetLegacyRaidDifficultyID() end
            return NormalizeLegacyDifficultyID(current)==self:GetDifficultyID()
        end,
        OnClick=function(self) SetRaidDifficulties(false,self:GetDifficultyID()) end,
    })
end
button("PartyInstanceLeave",{OnClick=function() ConfirmOrLeaveParty() end})
button("ResetInstances",{OnClick=function() StaticPopup_Show("CONFIRM_RESET_INSTANCES") end})
button("PartyInstanceAbandon",{
    CanShow=function() return C_PartyInfo.ChallengeModeRestrictionsActive() end,
    IsEnabled=function() return C_PartyInfo.CanStartInstanceAbandonVote() end,
    OnClick=function() C_PartyInfo.StartInstanceAbandonVote() end,
    GetTooltipText=function()
        local _,left=C_PartyInfo.GetInstanceAbandonVoteCooldownTime()
        if left then
            local formatter=CreateFromMixins(SecondsFormatterMixin)
            formatter:Init(0,SecondsFormatter.Abbreviation.None,false,true)
            return VOTE_TO_ABANDON_ON_COOLDOWN:format(formatter:Format(left))
        end
        if C_InstanceEncounter.IsEncounterInProgress() then return ERR_VOTE_TO_ABANDON_ENCOUNTER end
    end,
})
bind("UnitPopupInstanceSubsectionTitle",{ShouldQueueDivider=function() return true end})
