-- Blizzard_Game/Blizzard_Game.toc loads Shared, Mainline, Camelot and Hardcore in order.
local methods, force, api = ...

-- Blizzard_HardcoreUI/HardcoreUI.lua
api("GetDeathStaticPopup", function()
    return C_GameRules.IsHardcoreActive() and "HARDCORE_DEATH" or "DEATH"
end)
api("CheckHardcoreGuildLeadStatus", function()
    return C_GameRules.IsHardcoreActive() and IsGuildLeader()
end)
api("ShowHardcoreGuildHandoff", function()
    local name = GetGuildInfo("player")
    if name and name ~= "" then StaticPopup_Show("HARDCORE_DEATH_GUILD_HANDOFF", name) end
end)

-- Blizzard_FrameXML/GhostFrame.lua, Blizzard_StaticPopup_Game/GameDialogDefs.lua,
-- Blizzard_LFGUtil/Camelot/LFGUtil.lua and Blizzard_UIPanels_Game/Mainline/GroupLootFrame.lua.
api("SetGhostFrameShown", function(shown) GhostFrame:SetShown(shown and CanPortGraveyard()) end)
api("UpdateQuestAcceptLogFullDialog", function()
    local frame = StaticPopup_Visible("QUEST_ACCEPT_LOG_FULL")
    if frame then
        local _, quests = C_QuestLog.GetNumQuestLogEntries()
        _G[frame]:GetButton1():SetEnabled(quests < MAX_QUESTS)
    end
end)
api("SetLookingForGroupUIAvailable", function(available)
    if C_LFGList.GetPremadeGroupFinderStyle() == Enum.PremadeGroupFinderStyle.Vanilla then
        if available then GroupFinderVanillaStyle_LoadUI() end
    else LFDMicroButton:SetShown(available) end
end)
api("GroupLootContainer_RefreshRolls", function()
    for _, id in ipairs(GetActiveLootRollIDs()) do GroupLootContainer_AddRoll(id, C_Loot.GetLootRollDuration(id)) end
end)

-- Shared/EventImplementation.lua
function methods.HandleReportPlayerResult(_, _, result)
    local code = Enum.SendReportResult
    local message = result == code.Success and ERR_REPORT_SUBMITTED_SUCCESSFULLY
        or result == code.TooManyReports and REPORT_RESULT_TOO_MANY_REPORTS
        or result == code.RequiresChatLine and REPORT_RESULT_REQUIRES_CHAT
        or result == code.RequiresChatLineOrVoice and REPORT_RESULT_REQUIRES_CHAT_OR_VOICE
        or ERR_REPORT_SUBMISSION_FAILED
    UIErrorsFrame:AddExternalErrorMessage(message)
    ChatFrameUtil.AddSystemMessage(result == code.Success and COMPLAINT_ADDED or message)
end
function methods.HandlePlayerControlLost()
    if UnitOnTaxi("player") then return true end
    CloseAllWindows_WithExceptions()
    return false
end
local function hideResurrection()
    StaticPopup_Hide("RESURRECT")
    StaticPopup_Hide("RESURRECT_NO_SICKNESS")
    StaticPopup_Hide("RESURRECT_NO_TIMER")
end
function methods.HandlePlayerSkinned()
    hideResurrection()
    UIErrorsFrame:AddMessage(DEATH_CORPSE_SKINNED, 1, .1, .1, 1)
end
function methods.HandleQuestLogUpdate() UpdateQuestAcceptLogFullDialog() end

-- Mainline/EventImplementation.lua
function methods.HandlePerksProgramOpen() ShowPerksProgramFrame() end
function methods.HandleRemixArtifactUpdate() ShowRemixArtifactFrame() end
function methods.HandleRuneforgeLegendaryCraftingOpened(_, _, upgrade) ShowRuneforgeFrame(upgrade) end
function methods.HandlePlayerChoiceUpdate() ShowPendingPlayerChoiceResponseUI() end
function methods.HandleProductDistributionsUpdated(_, event) CheckActiveStoreForFree(event) end
function methods.HandleScriptedAnimationsUpdate() ScriptedAnimationEffectsUtil.ReloadDB() end
function methods.HandleScenarioUpdate()
    if IsBoostTutorialScenario() then BoostTutorial_LoadUI() end
end
function methods.HandleProfessionEquipmentChanged(_, _, skill, tool)
    local key = tool and "professionToolSlotsExampleShown" or "professionAccessorySlotsExampleShown"
    if not GetCVarBool(key) then
        SetCVar(key, "1")
        ShowProfessionEquipmentHelpTip(skill)
    end
end
function methods.HandlePlayerSoftInteractChanged(_, _, previous, current)
    if not GetCVarBool("softTargettingInteractKeySound") then return end
    if not current then
        if previous then PlaySound(SOUNDKIT.UI_SOFT_TARGET_INTERACT_NOT_AVAILABLE) end
    elseif previous ~= current then PlaySound(SOUNDKIT.UI_SOFT_TARGET_INTERACT_AVAILABLE) end
end
function methods.HandlePetBattleQueueProposeMatch()
    PlaySound(SOUNDKIT.UI_PET_BATTLES_PVP_THROUGH_QUEUE)
    StaticPopupSpecial_Show(PetBattleQueueReadyFrame)
end
function methods.HandlePetBattleQueueProposalResult() StaticPopupSpecial_Hide(PetBattleQueueReadyFrame) end
function methods.HandleQuestAcceptConfirm(_, _, sender, title)
    local _, quests = C_QuestLog.GetNumQuestLogEntries()
    StaticPopup_Show(quests >= MAX_QUESTS and "QUEST_ACCEPT_LOG_FULL" or "QUEST_ACCEPT", sender, title)
end
function methods.HandleRaidInstanceWelcome(_, _, name, expires, locked, extended)
    if locked ~= 0 and expires == 0 then
        ChatFrameUtil.AddSystemMessage(RAID_INSTANCE_WELCOME_EXTENDED:format(name))
        return
    end
    local fmt = locked == 0 and RAID_INSTANCE_WELCOME or extended == 0 and RAID_INSTANCE_WELCOME_LOCKED
        or RAID_INSTANCE_WELCOME_LOCKED_EXTENDED
    ChatFrameUtil.AddSystemMessage(fmt:format(name, SecondsToTime(expires, nil, 1)))
end
function methods.HandlePlayerUnghost()
    hideResurrection()
    StaticPopup_Hide("SKINNED")
    StaticPopup_Hide("SKINNED_REPOP")
    SetGhostFrameShown(false)
end
local function resurrect(name)
    local key = ResurrectHasSickness() and "RESURRECT" or ResurrectHasTimer() and "RESURRECT_NO_SICKNESS" or "RESURRECT_NO_TIMER"
    StaticPopup_Show(key, name)
end
function methods.HandleResurrectRequest(_, _, name)
    if C_GameRules.IsHardcoreActive() then return true end
    resurrect(name)
    return false
end

-- Camelot/EventImplementation.lua then Hardcore/EventImplementation.lua
function methods.HandleSelfResSpellChanged()
    if StaticPopup_Visible(GetDeathStaticPopup()) then StaticPopup_Show(GetDeathStaticPopup()) end
end
function methods.HandlePlayerAlive()
    StaticPopup_Hide("DEATH")
    StaticPopup_Hide("HARDCORE_DEATH")
    StaticPopup_Hide("HARDCORE_DEATH_GUILD_HANDOFF")
    StaticPopup_Hide("RESURRECT_NO_SICKNESS")
    StaticPopup_Hide("RESURRECT_NO_TIMER")
    StaticPopup_Hide("RESURRECT")
    SetGhostFrameShown(CanPortGraveyard() and UnitIsGhost("player"))
end
function methods.HandlePlayerGuildUpdate()
    if CheckHardcoreGuildLeadStatus() and (UnitIsDead("player") or UnitIsGhost("player")) then ShowHardcoreGuildHandoff() end
end
local function canRelease()
    local remaining = GetReleaseTimeRemaining()
    return remaining > 0 or remaining == -1
end
function methods.HandlePlayerDead()
    if not StaticPopup_Visible("DEATH") then CloseAllWindows(1) end
    if canRelease() and (not ResurrectGetOfferer() or C_GameRules.IsHardcoreActive()) then
        if CheckHardcoreGuildLeadStatus() then ShowHardcoreGuildHandoff()
        else StaticPopup_Show(GetDeathStaticPopup()) end
    end
end
local function confirmSpell(info)
    if not info.spellID then return end
    local kind, types = info.confirmType, Enum.ConfirmationPromptUIType
    if kind == types.BonusRoll then
        BonusRollFrame_StartBonusRoll(info.spellID, info.text, info.duration, info.currencyID, info.currencyCost,
            info.difficultyID, info.displayItemID, info.itemContext, info.treasureContextLevel)
    elseif kind == types.StaticText or kind == types.StaticTextAlert then
        StaticPopup_Show(kind == types.StaticText and "SPELL_CONFIRMATION_PROMPT" or "SPELL_CONFIRMATION_PROMPT_ALERT",
            info.text, info.duration, info.spellID)
    elseif kind == types.SimpleWarning or kind == types.SimpleWarningAlert then
        StaticPopup_Show(kind == types.SimpleWarning and "SPELL_CONFIRMATION_WARNING" or "SPELL_CONFIRMATION_WARNING_ALERT",
            info.text, nil, info.spellID)
    end
end
function methods.HandlePlayerEnteringWorld(_, _, initial, reload)
    -- Each layer captures and calls the preceding implementation first.
    CloseAllWindows(1)
    StaticPopup_Hide("CONFIRM_LEAVE_BATTLEFIELD")
    UpdateMicroButtons()
    UpdateUIParentPosition()
    if C_Commentator.IsSpectating() then Commentator_LoadUI() end
    if Kiosk.IsEnabled() then Kiosk_HandlePlayerEnteringWorld(initial, reload) end
    if C_PlayerChoice.IsWaitingForPlayerChoiceResponse() and not UnitIsDeadOrGhost("player") then ShowPendingPlayerChoiceResponseUI() end
    if not C_GameRules.IsGameRuleActive(Enum.GameRule.ReleaseSpiritGhostDisabled) then
        SetGhostFrameShown(UnitIsGhost("player"))
        if canRelease() then StaticPopup_Show("DEATH") end
    end
    local name = ResurrectGetOfferer()
    if name then resurrect(name) end
    if not IsSummonConfirmationDialogVisible() and C_SummonInfo.GetSummonConfirmTimeLeft() > 0 then
        ShowSummonConfirmationDialog(C_SummonInfo.GetSummonReason(), C_SummonInfo.IsSummonSkippingStartExperience())
    end
    PrintLootSpecialization()
    for _, info in ipairs(GetSpellConfirmationPromptsInfo()) do confirmSpell(info) end
    if IsBoostTutorialScenario() then BoostTutorial_LoadUI() end
    if IsTrialAccount() or IsVeteranTrialAccount() then SubscriptionInterstitial_LoadUI() end
    if GetExpansionTrialInfo() then ExpansionTrial_LoadUI() end
    if PlayerIsTimerunning() then RemixArtifactTutorialUI_LoadUI() end
    if C_Housing.IsInsideHouseOrPlot() then HousingControls_LoadUI() end
    GroupLootContainer_RefreshRolls()
    GameEvent.CheckPlayerEnteringWorldDeath()
    SetLookingForGroupUIAvailable(C_LFGInfo.IsGroupFinderEnabled())
    return true
end

-- The source sandbox retains a private chat utility.
force.HandleReportPlayerResult = true
force.HandleRaidInstanceWelcome = true
-- World entry must dispatch through the active bonus-roll callback.
force.HandlePlayerEnteringWorld = true
