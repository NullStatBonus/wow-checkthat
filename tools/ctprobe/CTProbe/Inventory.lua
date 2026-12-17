-- Reviewed, argument-free queries from Game API documentation. Never derive a
-- function name from a saved variable, a command argument or an imported plan.
local _, ns = ...
local revision = 1
local catalog = [[
C_AchievementInfo AreGuildAchievementsEnabled
C_ActionBar HasAssistedCombatActionButtons HasBonusActionBar HasExtraActionBar HasOverrideActionBar HasTempShapeshiftActionBar HasVehicleActionBar IsPossessBarVisible ShouldOverrideBarShowHealthBar ShouldOverrideBarShowManaBar ShouldShowKeyring
C_AddOns IsAddonVersionCheckEnabled
C_AzeriteEmpoweredItem IsHeartOfAzerothEquipped
C_AzeriteEssence CanOpenUI GetNumUnlockedEssences GetNumUsableEssences HasNeverActivatedAnyEssences HasPendingActivationEssence IsAtForge
C_AzeriteItem HasActiveAzeriteItem IsAzeriteItemAtMaxLevel IsUnlimitedLevelingUnlocked
C_Bank AreAnyBankTypesViewable ShouldUsePlayerBagsInBank
C_BattleNet AreFriendTagsEnabled AreHighResTexturesInstalled AreRealIDFriendsEnabled AreTitleFriendCustomNamesEnabled AreTitleFriendsEnabled CanToggleHighResTexturesWithoutClientReload IsBattleNetFriendsListEnabled IsBattleNetFriendsListSupported
C_CVar AreCVarsLoaded
C_ChallengeMode HasSlottedKeystone IsChallengeModeActive IsChallengeModeEnabled IsChallengeModeResettable
C_ChatInfo AreOutgoingAddonChatMessagesRestricted GetGeneralChannelID GetGeneralChannelLocalID GetMentorChannelID GetNumActiveChannels GetNumReservedChatWindows IsLoggingChat IsLoggingCombat IsRegionalServiceAvailable
C_ClassTalents CanCreateNewConfig GetHasStarterBuild HasUnspentHeroTalentPoints HasUnspentTalentPoints
C_ClubFinder IsCommunityFinderEnabled IsEnabled ShouldShowClubFinder
C_CombatAudioAlert IsEnabled
C_CombatLog AreFilteredEventsEnabled GetMessageLimit IsCombatLogRestricted
C_ContentTracking GetCollectableSourceTrackingEnabled
C_CovenantCallings AreCallingsUnlocked
C_CraftingOrders AreOrderNotesDisabled GetNumFavoriteCustomerOptions HasFavoriteCustomerOptions ShouldShowCraftingOrderTab
C_CurrencyInfo DoesCurrentFilterRequireAccountCurrencyData GetAzeriteCurrencyID GetCurrencyFilter GetDragonIslesSuppliesCurrencyID GetWarResourcesCurrencyID IsAccountCharacterCurrencyDataReady IsCurrencyTransferInProgress IsCurrencyTransferTransactionDataReady
C_DelvesUI GetCurrentDelvesSeasonNumber GetDelveEntranceBackgroundWidgetSetID GetDelvesFactionForSeason HasActiveDelve HasActiveLFGLair HasActiveLair IsInLair
C_EncounterTimeline HasActiveEvents HasAnyEvents HasPausedEvents HasVisibleEvents IsFeatureEnabled
C_EncounterWarnings IsFeatureAvailable IsFeatureEnabled
C_EquipmentSet CanUseEquipmentSets GetNumEquipmentSets
C_EventScheduler CanShowEvents HasData HasSavedReminders
C_Flyout GetNumFlyouts
C_GamePad GetAllowHoverEventsWithFreeLook IsEnabled
C_GameRules GetActiveGameMode GetCurrentEventRealmQueues GetCurrentGameModeRecordID GetForeverExperiencePreset GetNumDisplayedGameModes IsCharacterlessLoginActive IsHardcoreActive IsMultiActionBarVisibilityForced IsPersonalResourceDisplayEnabled IsPlunderstorm IsSDHDToggleEnabled IsSelfFoundAllowed IsStandard IsWoWHack
C_Garrison GetCurrentCypherEquipmentLevel GetMaxCypherEquipmentLevel HasAdventures IsAtGarrisonMissionNPC
C_GuildBank IsGuildBankEnabled
C_GuildInfo AreGuildEventsEnabled CanEditOfficerNote CanSpeakInGuildChat CanViewOfficerNote IsDiscordStreamSeparate IsEncounterGuildNewsEnabled IsGuildOfficer IsGuildReputationEnabled
C_HeirloomInfo AreAllCollectionFiltersChecked AreAllSourceFiltersChecked IsUsingDefaultFilters
C_InstanceEncounter IsEncounterInProgress IsEncounterLimitingResurrections IsEncounterSuppressingRelease ShouldShowTimelineForEncounter
C_InstanceLeaver IsPlayerLeaver
C_InvasionInfo AreInvasionsAvailable
C_LFGInfo IsGroupFinderEnabled IsInLFGFollowerDungeon IsInMatchmadeRaidWithoutRoleRequirements IsLFDEnabled IsLFREnabled
C_LFGList CanActiveEntryUseAutoAccept HasActiveEntryInfo IsCensoredActiveEntryUnresolved IsPlayerValidForEndgameFieldEdits IsPremadeGroupFinderEnabled
C_Loot IsLegacyLootModeEnabled
C_Macro GetNumIcons
C_Mail CanCheckInbox IsCODEnabled IsCommandPending
C_Map HasUserWaypoint
C_MerchantFrame IsSellAllJunkEnabled
C_Minimap CanTrackBattlePets GetNumQuestPOIWorldEffects GetNumTrackingTypes IsRotateMinimapIgnored IsTrackingAccountCompletedQuests IsTrackingBattlePets IsTrackingHiddenQuests ShouldUseHybridMinimap
C_MountJournal AreMountEquipmentEffectsSuppressed GetNumDisplayedMounts GetNumMounts GetNumMountsNeedingFanfare HasDisplayableMount IsDragonridingUnlocked IsMountEquipmentApplied IsUsingDefaultFilters
C_MythicPlus GetCurrentSeason GetCurrentSeasonValues GetCurrentUIDisplaySeason IsMythicPlusActive
C_Navigation HasValidScreenPosition
C_PaperDollInfo CanAutoEquipCursorItem IsRangedSlotShown
C_PartyInfo CanFormCrossFactionParties CanInvite CanStartInstanceAbandonVote IsChallengeModeActive IsChallengeModeKeystoneOwner IsDelveComplete IsDelveInProgress IsPartyInJailersTower IsPartyWalkIn IsRaidListEnabled IsRaidListSupported
C_PetInfo IsPetOrderMoveToPending
C_PetJournal HasFavoritePets IsUsingDefaultFilters
C_Ping IsPingSystemEnabled
C_PlayerInfo CanPlayerEnterChromieTime CanPlayerUseAreaLoot HasAccountInventoryLock IsAccountBankEnabled IsCharacterBankEnabled IsDisplayRaceNative IsMirrorImage IsPlayerInChromieTime IsPlayerInRPE IsPlayerInTimerunningHeroicWorldTier IsPlayerNPERestricted IsReturningCharacter IsSelfFoundActive IsTradingPostAvailable IsTravelersLogAvailable IsTutorialsTabAvailable IsXPUserDisabled ShouldDisplaySurname
C_PlayerInteractionManager IsReplacingUnit
C_PlayerMentorship IsActivePlayerConsideredNewcomer IsMentorRestricted
C_ProfSpecs ShouldShowPointsReminder ShouldShowSpecTab
C_PvP ArePvpTalentsUnlocked AreTrainingGroundsEnabled CanDisplayDeaths CanDisplayHonorableKills CanSurrenderArena CanToggleWarModeInArea DoesMatchOutcomeAffectRating GetPVPSeasonRewardAchievementID GetPvpTalentsUnlockedLevel GetSeasonBestInfo GetUIDisplaySeason GetWarModeRewardBonus GetWarModeRewardBonusDefault HasArenaSkirmishWinToday HasMatchStarted HasRandomTrainingGroundArenaWinToday HasRandomTrainingGroundBGWinToday IsActiveBattlefield IsActiveMatchRegistered IsArena IsBattleground IsBattlegroundEnlistmentBonusActive IsBrawlSoloRBG IsBrawlSoloShuffle IsInBrawl IsInRatedMatchWithDeserterPenalty IsMatchActive IsMatchComplete IsMatchConsideredArena IsMatchFactional IsPVPMap IsRatedArena IsRatedBattleground IsRatedMap IsRatedSoloRBG IsRatedSoloShuffle IsSoloRBG IsSoloShuffle IsSubZonePVPPOI IsWarModeActive IsWarModeDesired IsWarModeFeatureEnabled
C_QuestLog GetMaxNumQuests GetMaxNumQuestsCanAccept GetNumQuestLogEntries GetNumQuestWatches GetNumWorldQuestWatches GetTrivialRange HasActiveThreats
C_QuestSession CanStart CanStop HasJoined HasPendingCommand
C_RaidLocks IsRaidLockExtendFeatureEnabled IsRaidLockExtendFeatureSupported
C_RecentAllies IsSystemEnabled IsSystemSupported
C_RecruitAFriend IsEnabled IsRecruitingEnabled IsSystemEnabled IsSystemSupported
C_Reputation AreLegacyReputationsShown GetNumFactions
C_Soulbinds CanModifySoulbind CanSwitchActiveSoulbindTreeBranch HasAnyPendingConduits
C_SpecializationInfo HasPlayerEarnedATalentPoint IsInitialized
C_SpellBook GetNumSpellBookSkillLines
C_SuperTrack IsSuperTrackingAnything IsSuperTrackingContent IsSuperTrackingCorpse IsSuperTrackingMapPin IsSuperTrackingQuest IsSuperTrackingUserWaypoint
C_ToyBoxInfo HasAnyToy IsUsingDefaultFilters
C_TradeInfo ShouldShowTradeOfferWarning
C_TradeSkillUI HasFavoriteOrderRecipes IsGuildTradeSkillsEnabled IsNPCCrafting IsRuneforging
C_Traits GetLoadoutSerializationVersion HasValidInspectData IsReadyForCommit
C_Transmog IsAtTransmogNPC
C_TransmogCollection AreAllCollectionTypeFiltersChecked AreAllSourceTypeFiltersChecked GetNumMaxCustomSets GetNumTransmogSources HasAnyAppearance HasFavorites IsSearchDBLoading IsUsingDefaultFilters
C_TransmogOutfitInfo GetMaxNumberOfUsableOutfits GetOutfitSituationsEnabled HasPendingOutfitSituations HasPendingOutfitTransmogs IsEquippedGearOutfitDisplayed IsEquippedGearOutfitLocked IsTransmogEnabled IsUsableDiscountAvailable
C_TransmogSets HasAnyValidSets HasAvailableSets HasUsableSets IsUsingDefaultBaseSetsFilters IsUsingDefaultSetsFilters
C_UI DoesAnyDisplayHaveNotch ShouldUIParentAvoidNotch
C_UIWidgetManager GetBelowMinimapWidgetSetID GetObjectiveTrackerWidgetSetID GetPowerBarWidgetSetID GetTopCenterWidgetSetID
C_VideoOptions AreHighResTexturesAvailable IsLinearEnabledOnStart IsOutlineModeSupported IsPBRWaterSupported IsSecondaryLightingSupported IsSpellVisualDensitySystemSupported
C_VoiceChat CanAccessSettings CanPlayerUseVoiceChat GetCurrentVoiceChatConnectionStatusCode IsDeafened IsEnabled IsLoggedIn IsMuted IsParentalDisabled IsParentalMuted IsSilenced IsSpeakForMeActive IsSpeakForMeAllowed IsTranscribing IsTranscriptionAllowed IsVoiceChatConnected ShouldDiscoverChannels
C_WeeklyRewards AreRewardsForCurrentRewardPeriod CanClaimRewards HasAvailableRewards HasGeneratedRewards HasInteraction IsWeeklyChestRetired ShouldShowFinalRetirementMessage ShouldShowRetirementMessage
Frame GetRaisedFrameLevel IsPreventingSecretValues
]]
local jobs = {}
for line in catalog:gmatch("[^\n]+") do
    local owner, members = line:match("^(%S+) (.+)$")
    for member in members:gmatch("%S+") do
        jobs[#jobs + 1] = { owner, member, owner .. "." .. member }
    end
end

-- Keep nil positions, no-value results, booleans and small finite numbers.
-- Never persist text, error messages, table fields or secret values.
local function observe(...)
    local n = select("#", ...)
    if n > 32 then return { error = true } end
    local row = { n = n }
    for i = 1, n do
        local v = select(i, ...)
        if issecretvalue and issecretvalue(v) then
            row[i] = "secret"
        elseif type(v) == "boolean" or (type(v) == "number" and math.abs(v) <= 2147483647) then
            row[i] = v
        else
            row[i] = type(v)
        end
    end
    return row
end

local frame, run
function ns.inventoryRunning() return run ~= nil end
local function read(job)
    local receiver = job[1] == "Frame"
    local owner = receiver and frame or _G[job[1]]
    local fn = owner and owner[job[2]]
    if type(fn) ~= "function" then return { missing = true } end
    if receiver then return observe(fn(owner)) end
    return observe(fn())
end

local function step()
    if InCombatLockdown() then return end
    for _ = 1, 3 do
        local queryIndex = run.checked + 1
        local job = jobs[queryIndex]
        if not job then
            frame:SetScript("OnUpdate", nil)
            run.complete = true
            CTProbeDB.inventory[run.build] = run
            local count = run.checked
            run = nil
            ns.say(("inventory: done, %d checked. Type /reload to save."):format(count))
            return
        end
        -- Native faults bypass pcall. Keep both scalars live in the caller
        -- so a client stack can identify the query without another attempt.
        local queryName = job[3]
        local ok, result = pcall(read, job)
        run.calls[queryName] = ok and result or { error = true }
        run.checked = queryIndex
    end
end

function ns.inventory(arg)
    if arg == "stop" then
        if frame then frame:SetScript("OnUpdate", nil) end
        run = nil
        ns.say("inventory: stopped. Previous results are unchanged.")
        return
    end
    if run then
        ns.say(("inventory: %d of %d checked%s"):format(run.checked, run.total, InCombatLockdown() and ", paused in combat" or ""))
        return
    end
    if not CTProbeDB then ns.say("inventory: wait for login") return end
    local v, b, _, toc = GetBuildInfo()
    local key = v .. "." .. b
    CTProbeDB.inventory = CTProbeDB.inventory or {}
    local saved = CTProbeDB.inventory[key]
    if arg ~= "refresh" and saved and saved.complete and saved.revision == revision then
        ns.say("inventory: done for this build. Type /reload to save.")
        return
    end
    if arg == "status" then ns.say("inventory: no complete results for this build") return end
    if arg ~= "" and arg ~= "refresh" then ns.say("inventory: use /ctp inventory, status, stop or refresh") return end
    frame = frame or CreateFrame("Frame")
    run = { build = key, interface = toc, revision = revision, total = #jobs, checked = 0, calls = {} }
    frame:SetScript("OnUpdate", step)
    ns.say(("inventory: checking %d queries. Combat pauses the scan."):format(#jobs))
end

-- Same-frame context for readings that the paced inventory samples separately.
function ns.inventoryContext()
    if not CTProbeDB or InCombatLockdown() then return end
    local calls = {}
    local function capture(fn, ...)
        return observe(fn(...))
    end
    local function sample(key, fn, ...)
        if type(fn) ~= "function" then calls[key] = { missing = true }; return end
        local ok, row = pcall(capture, fn, ...)
        calls[key] = ok and row or { error = true }
    end
    local function group(owner, names)
        local api = _G[owner]
        for name in names:gmatch("%S+") do sample(owner .. "." .. name, api and api[name]) end
    end
    group("C_TransmogCollection", "IsUsingDefaultFilters AreAllCollectionTypeFiltersChecked AreAllSourceTypeFiltersChecked IsSearchDBLoading HasAnyAppearance")
    group("C_TransmogOutfitInfo", "IsEquippedGearOutfitDisplayed")
    group("C_ChatInfo", "GetNumActiveChannels GetGeneralChannelID GetGeneralChannelLocalID")
    group("C_PaperDollInfo", "IsRangedSlotShown CanAutoEquipCursorItem")
    sample("rangedItemID", GetInventoryItemID, "player", 18)
    sample("cursorKindType", GetCursorInfo and function() return (GetCursorInfo()) end)
    sample("UnitClass", UnitClass, "player")
    sample("UnitLevel", UnitLevel, "player")
    group("C_QuestLog", "GetNumQuestLogEntries GetNumQuestWatches GetTrivialRange")
    group("C_MountJournal", "GetNumMounts GetNumDisplayedMounts HasDisplayableMount IsUsingDefaultFilters")

    if ns.gaps.build() == "1.60.1.71427" then sample("frameStrata100", C_GameRules and C_GameRules.GetGameRuleAsFrameStrata, 100) end
    local scratch = {}
    sample("table.isfrozen.before", table.isfrozen, scratch)
    local function result(...)
        local first = ...
        if not (issecretvalue and issecretvalue(first)) then calls.freezeIdentity = observe(first == scratch) end
        return ...
    end
    sample("table.freeze", table.freeze and function() return result(table.freeze(scratch)) end)
    sample("table.isfrozen.after", table.isfrozen, scratch)

    CTProbeDB.inventoryContext = CTProbeDB.inventoryContext or {}
    CTProbeDB.inventoryContext[ns.gaps.build()] = { calls = calls }
end
