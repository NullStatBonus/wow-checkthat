-- Blizzard_UnitPopupShared/UnitPopupSharedButtonMixins and Classic/Mainline overrides.
local st,installed,era=...
local U=rawget(_G,"UnitPopupSharedUtil")
if not U then return end
local function bind(name,methods,live)
    local key="UnitPopup"..name
    local t=rawget(_G,key)
    if not t then return end
    for method,fn in pairs(methods) do
        local path=key.."."..method
        if st.generated[path] and st.generated[path]==t[method] or live and st.installedFrom[path]=="blizzard-ui" then
            t[method]=fn
            st.generated[path],st.installedFrom[path]=nil,"fake_unitpopupshared.lua"
            installed[#installed+1]=path
        end
    end
end
local function button(name,methods,live) bind(name.."ButtonMixin",methods,live) end
local function constant(v) return function() return v end end
local function cooperate(_,c)
    if not U.CanCooperate(c) then return false end
    return U.IsPlayer(c)
end
local function control(_,c)
    if not HasFullControl() or UnitIsDeadOrGhost("player") then return false end
    return not UnitIsDeadOrGhost(c.unit)
end
local function inspect(_,c)
    if not c.unit or UnitCanAttack("player",c.unit) then return false end
    return U.IsPlayer(c)
end
local function canInspect(_,c)
    return not UnitIsDeadOrGhost("player") and (era or CanInspect(c.unit))
end
button("Trade",{CanShow=cooperate,IsEnabled=control})
button("Follow",{CanShow=cooperate,IsEnabled=function() return not UnitIsDead("player") end})
button("Inspect",{CanShow=inspect,IsEnabled=canInspect})
if not era then
    button("InspectTalents",{CanShow=inspect,IsEnabled=canInspect,GetText=function() return INSPECT_TALENTS end})
end
button("Duel",{CanShow=function(_,c)
    if UnitCanAttack("player",c.unit) then return false end
    return U.IsPlayer(c)
end,IsEnabled=control})
button("PetBattleDuel",{IsEnabled=control})
button("Target",{CanShow=function(_,c)
    if not issecure() or c.isMobile or not c.unit then return false end
    return not InCombatLockdown()
end})
button("Ignore",{
    CanShow=function(_,c) return c.name~=UnitNameUnmodified("player") and (not c.unit or U.IsPlayer(c)) end,
    GetText=function(_,c) return C_FriendList.IsOnIgnoredList(c.name) and IGNORE_REMOVE or IGNORE end,
})
button("Whisper",{IsEnabled=function(_,c) return not c.unit or UnitIsConnected(c.unit) and UnitIsHumanPlayer(c.unit) end})
button("CopyCharacterName",{CanShow=function(_,c)
    if U.GetIsLocalPlayer(c) then return false end
    local loc=U.TryCreatePlayerLocation(c)
    return not (loc and loc:IsBattleNetGUID())
end})
local function hasAccount(_,c) return c.accountInfo and c.accountInfo.bnetAccountID end
local function canBlock(_,c) return c.bnetIDAccount and not U.IsInGroupWithPlayer(c) end
button("BnetBlock",{CanShow=era and hasAccount or function(_,c)
    if not hasAccount(nil,c) then return false end
    return c.accountInfo.friendLevel~=Enum.BattleNetFriendLevel.Title
end,IsEnabled=canBlock})
button("BnetUnblock",{CanShow=hasAccount,IsEnabled=canBlock})

local function leader() return UnitIsGroupLeader("player") end
local function outsidePvp()
    local _,kind=IsInInstance()
    return kind~="pvp" and kind~="arena"
end
local function grouped() return IsInGroup() end
local function instanceGroup() return IsInGroup(LE_PARTY_CATEGORY_INSTANCE) end
local function unrestricted() return not C_PartyInfo.ChallengeModeRestrictionsActive() end
button("Uninvite",{CanShow=era and unrestricted or function(_,c)
    if not U.IsPlayer(c) then return false end
    return leader() and outsidePvp() and not U.HasLFGRestrictions()
end,IsEnabled=not era and unrestricted or nil})
button("VoteToKick",{CanShow=function(_,c)
    if not IsInGroup() or era and not C_LFGInfo.IsGroupFinderEnabled() or not U.IsPlayer(c) then return false end
    if not U.HasLFGRestrictions() then return false end
    return outsidePvp() and not IsInActiveWorldPVP()
end})
button("Promote",{
    CanShow=function(_,c) return leader() and not U.HasLFGRestrictions() and U.IsPlayer(c) end,
    IsEnabled=function(_,c) return leader() and (not c.unit or UnitIsConnected(c.unit)) end,
})
button("PromoteGuide",{CanShow=function(_,c)
    if not leader() or not U.HasLFGRestrictions() then return false end
    return U.IsPlayer(c)
end})
button("PartyLeave",{CanShow=function() return IsInGroup() and not instanceGroup() and outsidePvp() end,IsEnabled=grouped})
button("PartyInstanceLeave",{
    GetText=function() return C_PartyInfo.IsPartyWalkIn() and INSTANCE_WALK_IN_LEAVE or INSTANCE_PARTY_LEAVE end,
    CanShow=function() return PartyUtil.CanLeaveInstance() end,IsEnabled=grouped,
})
button("ConvertToRaid",{CanShow=function() return not IsInRaid() and not instanceGroup() and leader() end})
button("ConvertToParty",{
    CanShow=function() return IsInRaid() and not instanceGroup() and leader() end,
    IsEnabled=function() return GetNumGroupMembers()<=MEMBERS_PER_RAID_GROUP end,
})
local function resettable() return not IsInInstance() and (not IsInGroup() or leader()) end
button("ResetInstances",{CanShow=resettable,IsEnabled=function() return resettable() and not U.HasLFGRestrictions() end})
button("SetRaidLeader",{CanShow=function(_,c)
    if not c.name or UnitIsGroupLeader(c.unit) or not leader() then return false end
    return U.IsPlayer(c)
end})
button("SetRaidAssist",{CanShow=function(_,c)
    if not leader() or not U.IsPlayer(c) or IsEveryoneAssistant() then return false end
    return not UnitIsGroupAssistant(c.unit)
end})
-- Both source buttons check the main tank assignment.
local function canAssign(_,c)
    if not issecure() or not (leader() or UnitIsGroupAssistant("player")) or not U.IsPlayer(c) then return false end
    return not GetPartyAssignment("MAINTANK",c.unit)
end
button("SetRaidMainTank",{CanShow=canAssign})
button("SetRaidMainAssist",{CanShow=canAssign})
button("SetRaidDemote",{CanShow=function(_,c)
    if not c.name or not (leader() or UnitIsGroupAssistant("player")) or not U.IsPlayer(c) then return false end
    local u=c.unit
    if GetPartyAssignment("MAINTANK",u) or GetPartyAssignment("MAINASSIST",u) then return true end
    return leader() and not UnitIsGroupLeader(u) and UnitIsGroupAssistant(u) and not IsEveryoneAssistant()
end})
button("SetRaidRemove",{CanShow=function(_,c)
    if not c.name or not U.IsPlayer(c) or U.HasLFGRestrictions() then return false end
    if UnitIsGroupAssistant("player") then return not UnitIsGroupAssistant(c.unit) and not UnitIsGroupLeader(c.unit) end
    return leader() and not UnitIsUnit(c.unit,"player")
end})

local function chat(c,demote)
    if c.channelType~=Enum.ChatChannelType.Custom or c.owner or (not not c.moderator)~=demote then return false end
    if not IsDisplayChannelOwner() then return false end
    return c.name~=UnitNameUnmodified("player")
end
local function promote(_,c) return chat(c,false) end
button("ChatOwner",{CanShow=promote})
button("ChatPromote",{CanShow=promote})
button("ChatDemote",{CanShow=function(_,c) return chat(c,true) end})
local function localVoice(_,c) return C_VoiceChat.CanPlayerUseVoiceChat() and U.GetIsLocalPlayer(c) end
local function voice(c,allowSelf)
    if not C_VoiceChat.CanPlayerUseVoiceChat() then return false end
    if U.GetIsLocalPlayer(c) then return allowSelf end
    local loc=U.TryCreatePlayerLocation(c)
    if not U.IsValidPlayerLocation(loc) then return false end
    return C_VoiceChat.IsPlayerUsingVoice(loc)
end
button("VoiceChat",{CanShow=function(_,c) return voice(c,true) end})
button("VoiceChatUserVolume",{CanShow=function(_,c) return voice(c,false) end})
for _,suffix in ipairs({"MicrophoneVolume","SpeakerVolume","Settings"}) do button("VoiceChat"..suffix,{CanShow=localVoice}) end

button("LootThreshold",{
    GetText=function() return _G["ITEM_QUALITY"..GetLootThreshold().."_DESC"] end,
    CanShow=function()
        if not IsInGroup() then return false end
        if era then return true end
        local method=C_PartyInfo.GetLootMethod()
        return C_PartyInfo.IsLootMethodAvailable(method) and method~=Enum.LootMethod.Personal
    end,
})
-- Source closures retain private tables. Return the installed menu buttons.
button("LootThreshold",{GetEntries=function()
    if leader() then
        return {UnitPopupItemQuality2DescButtonMixin,UnitPopupItemQuality3DescButtonMixin,
            UnitPopupItemQuality4DescButtonMixin,UnitPopupCancelButtonMixin}
    end
    return nil
end},true)
for i=2,4 do button("ItemQuality"..i.."Desc",{GetID=constant(i)}) end
button("ItemQuality2Desc",{
    GetColor=function(self)
        local data=ColorManager.GetColorDataForItemQuality(self:GetID())
        if data then return data.color:GetRGB() end
        return 1,1,1
    end,
    OnClick=function(self) SetLootThreshold(self:GetID()) end,
    IsChecked=function(self) return GetLootThreshold()==self:GetID() end,
})
bind("SelfHighlightCommonMixin",{
    GetCVarName=constant("findYourselfMode"),
    IsChecked=function(self) return GetCVarBool(self:GetCVarName()) end,
    SetFindSelfAnywhere=function()
        SetCVar("findYourselfAnywhere",GetCVarBool("findYourselfModeCircle") or GetCVarBool("findYourselfModeIcon"))
    end,
})
button("SelfHighlightCircle",{GetCVarName=constant("findYourselfModeCircle")})
button("SelfHighlightIcon",{GetCVarName=constant("findYourselfModeIcon")})
if not era then button("PvpFlag",{IsEnabled=function() return not U.IsInWarModeState() end}) end
local function pvpEnabled(self) return UnitPopupPvpFlagButtonMixin.IsEnabled(self) end
button("PvpEnable",{IsEnabled=pvpEnabled,IsChecked=function() return GetPVPDesired() end})
button("PvpDisable",{IsEnabled=pvpEnabled,IsChecked=function() return not GetPVPDesired() end})

button("PetAbandon",{CanShow=function() return PetCanBeAbandoned() and PetHasActionBar() end})
button("PetRename",{CanShow=function() return PetCanBeAbandoned() and (not era or PetCanBeRenamed()) end})
button("PetDismiss",{CanShow=function()
    if PetCanBeAbandoned() and not C_SpellBook.IsSpellKnown(Constants.SpellBookSpellIDs.SPELL_ID_DISMISS_PET) then return false end
    return PetCanBeDismissed()
end})
button("Report",{CanShow=function(_,c)
    local loc=U.TryCreatePlayerLocation(c)
    return U.IsValidPlayerLocation(loc) and C_ReportSystem.CanReportPlayer(loc)
end})
local function reportFromChat(self,c,chat)
    if not UnitPopupReportButtonMixin.CanShow(self,c) then return false end
    local loc=U.TryCreatePlayerLocation(c)
    if not loc then return false end
    return (loc:IsChatLineID() or loc:IsCommunityData())==chat
end
local function reportFriend(self,c) return reportFromChat(self,c,false) end
button("ReportChat",{CanShow=function(self,c) return reportFromChat(self,c,true) end})
button("ReportFriend",{CanShow=reportFriend})
button("ReportRecentAlly",{CanShow=reportFriend})
local function groupReport(self,c,pvp)
    if (not not UnitInBattleground("player"))~=pvp then return false end
    if c.unit then
        if UnitIsUnit(c.unit,"player") or (not not (UnitInBattleground(c.unit) or IsInActiveWorldPVP(c.unit)))~=pvp then return false end
    elseif c.name and (c.name==UnitName("player") or (not not UnitInBattleground(c.name))~=pvp) then return false end
    return UnitPopupReportButtonMixin.CanShow(self,c)
end
button("ReportGroupMember",{CanShow=function(self,c) return groupReport(self,c,false) end})
button("PvpReportGroupMember",{CanShow=function(self,c) return groupReport(self,c,true) end})

local function spec(index)
    if index then return C_SpecializationInfo.GetSpecializationInfo(index,false,false,nil,UnitSex("player")) end
end
local function selected(self) return GetLootSpecialization()==self:GetSpecID() end
local function choose(self)
    SetLootSpecialization(self:GetSpecID())
    return MenuResponse.Close
end
button("LootSpecializationDefault",{
    GetText=function()
        local _,name=spec(C_SpecializationInfo.GetSpecialization())
        return name and format(LOOT_SPECIALIZATION_DEFAULT,name) or ""
    end,
    GetSpecID=constant(0),IsChecked=selected,OnClick=choose,
})
for i=1,4 do button("LootSpecialization"..i,{GetSpecIndex=constant(i)}) end
button("LootSpecialization1",{
    GetText=function(self) local _,name=spec(self:GetSpecIndex()); return name or "" end,
    GetSpecID=function(self) return spec(self:GetSpecIndex()) or 0 end,
    CanShow=function(self) return self:GetSpecID()>0 end,IsChecked=selected,OnClick=choose,
})

-- Vanilla hides the difficulty submenus. Mainline IDs come from DifficultyUtil_Base.
if not era then
    for name,id in pairs({DungeonDifficulty1=1,DungeonDifficulty2=2,DungeonDifficulty3=8,
        RaidDifficulty1=14,RaidDifficulty2=15,RaidDifficulty3=16,LegacyRaidDifficulty1=3,LegacyRaidDifficulty2=4}) do
        button(name,{GetDifficultyID=constant(id)})
    end
    local function outsideStoryRaid() return select(3,GetInstanceInfo())~=220 end
    local function lockedText() return RED_FONT_COLOR:WrapTextInColorCode(DIFFICULTY_LOCKED_REASON_STORY_RAID) end
    for _,kind in ipairs({"DungeonDifficulty","RaidDifficulty"}) do
        button(kind,{IsEnabled=outsideStoryRaid,GetTooltipText=lockedText})
    end
    button("DungeonDifficulty1",{
        IsChecked=function(self) return GetDungeonDifficultyID()==self:GetDifficultyID() end,
        IsSupported=function(self) return GetDifficultyInfo(self:GetDifficultyID()) end,
        isDisabled=function()
            if IsInGroup() and not leader() then return true end
            return IsInInstance()
        end,
        IsEnabled=function()
            local inside,kind=IsInInstance()
            return not inside and kind~="raid" and (not IsInGroup() or leader()) and not U.HasLFGRestrictions()
        end,
    })
    local function legacyLocked() return not resettable() or instanceGroup() or GetRaidDifficultyID()==16 end
    button("LegacyRaidDifficulty1",{
        IsDisabled=legacyLocked,
        IsEnabled=function()
            if legacyLocked() then return false end
            local _,_,id,_,_,_,dynamic=GetInstanceInfo()
            if dynamic and CanChangePlayerDifficulty() and select(7,GetDifficultyInfo(id)) then return false end
            return true
        end,
    })
end
