-- Classic/UnitPopupButtons_Shared.lua, Vanilla and Mainline UnitPopupButtons.lua, UnitPopupSharedButtonMixins.lua.
local st,installed,era=...
local function bind(name,methods)
    local t=name and rawget(_G,name) or (not name and _G)
    if not t then return end
    for key,fn in pairs(methods) do
        local path=name and name.."."..key or key
        if st.generated[path] and t[key]==st.generated[path] then
            t[key]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_popuploot.lua"
            installed[#installed+1]=path
        end
    end
end
local optOut
bind(nil,{
    GetOptOutOfLoot=function() return optOut end,
    SetOptOutOfLoot=function(value) optOut=not not value end,
})
local function canManage() return IsInGroup() and UnitIsGroupLeader("player") end
local function assign(_,context)
    C_PartyInfo.SetLootMethod(Enum.LootMethod.Masterlooter,UnitPopupSharedUtil.GetFullPlayerName(context),2)
end
local function choose(self) C_PartyInfo.SetLootMethod(self:GetLootMethod()) end
local function checked(self) return C_PartyInfo.GetLootMethod()==self:GetLootMethod() end
local function visible(self)
    return not not (canManage() and (era or C_PartyInfo.IsLootMethodAvailable(self:GetLootMethod())))
end
local methods={LootFreeForAll="Freeforall",LootRoundRobin="Roundrobin",MasterLooter="Masterlooter",
    GroupLoot="Group",NeedBeforeGreed="Needbeforegreed"}
if not era then methods.PersonalLoot="Personal" end
for name,key in pairs(methods) do
    bind("UnitPopup"..name.."ButtonMixin",{
        GetLootMethod=function() return Enum.LootMethod[key] end,
        CanShow=visible,IsChecked=checked,OnClick=key=="Masterlooter" and assign or choose,
    })
end
bind("UnitPopupLootMethodButtonMixin",{
    CanShow=function()
        if era then return IsInGroup() end
        local available=C_PartyInfo.GetAvailableLootMethods()
        return IsInGroup() and #available>1
    end,
    IsEnabled=function() return UnitIsGroupLeader("player") end,
    GetSelectedLootMixin=function(self)
        local method=C_PartyInfo.GetLootMethod()
        for _,entry in ipairs(self:GetEntries()) do
            if entry:GetLootMethod()==method then return entry end
        end
        return nil
    end,
    GetText=function(self,c)
        local item=self:GetSelectedLootMixin()
        if item then return item:GetText(c) end
        return LOOT_METHOD
    end,
    GetTooltipText=function(self,c)
        local item=self:GetSelectedLootMixin()
        if item then return item:GetTooltipText(c) end
        return nil
    end,
})
bind("UnitPopupLootThresholdButtonMixin",{GetColor=function()
    local color=ITEM_QUALITY_COLORS[GetLootThreshold()]
    if not era then color=color.color end
    return color.r,color.g,color.b
end})
if era then
    bind("UnitPopupLootPromoteButtonMixin",{
        CanShow=function(_,c)
            if not canManage() then return false end
            local method,party,raid=C_PartyInfo.GetLootMethod()
            if method~=Enum.LootMethod.Masterlooter then return false end
            if c.which=="RAID" or c.which=="RAID_PLAYER" then return not raid or c.unit~="raid"..raid end
            if c.which=="SELF" then return party~=0 end
            return not party or c.unit~="party"..party
        end,
        IsEnabled=function(_,c)
            if not canManage() then return false end
            local method,party,raid=C_PartyInfo.GetLootMethod()
            if method~=Enum.LootMethod.Masterlooter then return false end
            local unit=party==0 and "player" or party and "party"..party or raid and "raid"..raid
            return not (c.unit and unit and UnitIsUnit(c.unit,unit))
        end,
        OnClick=assign,
    })
end
bind("UnitPopupSelectLootSpecializationButtonMixin",{CanShow=function()
    return HasLootSpecializations() and C_SpecializationInfo.GetSpecialization()
end})
bind("UnitPopupOptOutLootTitleMixin",{
    GetText=function() return OPT_OUT_LOOT_TITLE:format(GetOptOutOfLoot() and YES or NO) end,
    CanShow=not era and function() return C_PartyInfo.GetLootMethod()~=Enum.LootMethod.Personal end or nil,
})
bind("UnitPopupOptOutLootEnableMixin",{
    IsChecked=function() return GetOptOutOfLoot() end,
    OnClick=function() SetOptOutOfLoot(era and 1 or true) return MenuResponse.Close end,
})
bind("UnitPopupOptOutLootDisableMixin",{
    IsChecked=function() return not GetOptOutOfLoot() end,
    OnClick=function()
        if era then SetOptOutOfLoot(nil) else SetOptOutOfLoot(false) end
        return MenuResponse.Close
    end,
})

local function button(name,click,enabled,show)
    bind("UnitPopup"..name.."ButtonMixin",{OnClick=click,IsEnabled=enabled,CanShow=show})
end
local function full(c) return UnitPopupSharedUtil.GetFullPlayerName(c) end
local function remove(_,c) C_PartyInfo.UninviteUnit(full(c),nil,true) end
local function promote(_,c) C_PartyInfo.PromoteToLeader(c.unit,true) end
button("Promote",promote)
button("PromoteGuide",promote)
button("PartyLeave",function() if era then LeaveParty() else C_PartyInfo.LeaveParty() end end)
button("Uninvite",remove,function() return not C_PartyInfo.ChallengeModeRestrictionsActive() end)
button("VoteToKick",remove,function()
    if era and not C_LFGInfo.IsGroupFinderEnabled() then return false end
    return IsInGroup() and HasLFGRestrictions()
end)
button("VehicleLeave",function() VehicleExit() end,nil,function() return CanExitVehicle() end)
button("ConvertToRaid",function() if era then ConvertToRaid() else C_PartyInfo.ConvertToRaid() end end)
button("ConvertToParty",function() if era then ConvertToParty() else C_PartyInfo.ConvertToParty() end end)
button("SetRaidLeader",function(_,c) C_PartyInfo.PromoteToLeader(full(c),true) end)
button("SetRaidAssist",function(_,c) C_PartyInfo.PromoteToAssistant(full(c),true) end)
button("SetRaidMainTank",function(_,c) SetPartyAssignment("MAINTANK",full(c),true) end)
button("SetRaidMainAssist",function(_,c) SetPartyAssignment("MAINASSIST",full(c),true) end)
button("SetRaidRemove",remove)
button("SetRaidDemote",function(_,c)
    local name=full(c)
    if UnitIsGroupLeader("player") and UnitIsGroupAssistant(c.unit) then C_PartyInfo.DemoteAssistant(name,true) end
    if GetPartyAssignment("MAINTANK",name,true) then ClearPartyAssignment("MAINTANK",name,true)
    elseif GetPartyAssignment("MAINASSIST",name,true) then ClearPartyAssignment("MAINASSIST",name,true) end
end)
