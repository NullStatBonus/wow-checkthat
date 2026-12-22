-- Forever Blizzard_Game/{Shared,Mainline,Hardcore}/EventImplementation.lua.
-- Resolve UI delegates on dispatch. A missing load-on-demand dependency must remain observable.
local methods, _, _, st = ...

function methods.CheckPlayerEnteringWorldDeath()
    if CheckHardcoreGuildLeadStatus() and (UnitIsDead("player") or UnitIsGhost("player")) then
        ShowHardcoreGuildHandoff()
    elseif GetReleaseTimeRemaining() > 0 or GetReleaseTimeRemaining() == -1 then
        StaticPopup_Show(GetDeathStaticPopup())
    end
end

function methods.HandleActionBlocked(_, _, addon)
    AddonTooltip_ActionBlocked(addon)
    DisplayInterfaceActionBlockedMessage()
end
function methods.HandleAdventureMapOpen(_, _, followerType) ShowAdventureMapFrameForFollowerType(followerType) end
function methods.HandleAlertAgeVerificationRestricted()
    local minor = C_SocialRestrictions.IsAgeVerificationRestrictedMinor()
    StaticPopup_Show(minor and "AGE_VERIFICATION_RESTRICTED_MINOR" or "AGE_VERIFICATION_RESTRICTED_UNVERIFIED")
end
function methods.HandleAlliedRaceOpen(_, _, race) AlliedRacesFrame_TryShow(race) end
function methods.HandleAnimaDiversionOpen(_, _, ...) TryShowAnimaDiversionFrame(...) end
function methods.HandleArchaeologySurveyCast(frame, event, ...)
    ArcheologyDigsiteProgressBar_OnSurveyCast(event, ...)
    frame:UnregisterEvent("ARCHAEOLOGY_SURVEY_CAST")
end
function methods.HandleArchaeologyToggle() ArchaeologyFrame_ToggleUI() end
function methods.HandleAreaSpiritHealerInRange()
    AcceptAreaSpiritHeal()
    StaticPopup_Show("AREA_SPIRIT_HEAL")
end
function methods.HandleArtifactEndgameRefund(_, _, count, tier) ArtifactFrame_OnTraitsRefunded(count, tier) end
function methods.HandleArtifactRelicForgeUpdate() ShowArtifactRelicForgeFrame() end
function methods.HandleArtifactRespecPrompt()
    ShowArtifactFrame()
    local short = C_ArtifactUI.GetPointsRemaining() < C_ArtifactUI.GetRespecCost()
    StaticPopup_Show(short and "NOT_ENOUGH_POWER_ARTIFACT_RESPEC" or "CONFIRM_ARTIFACT_RESPEC",
        BreakUpLargeNumbers(C_ArtifactUI.GetRespecCost()))
end
function methods.HandleArtifactUpdate() ShowArtifactFrame() end
function methods.HandleAuctionHouseClosed(_, event)
    if st and st.auctionHostEvents and event == "AUCTION_HOUSE_CLOSED" then return end
    HideAuctionHouseFrame()
end
function methods.HandleAuctionHouseNotification(_, _, notice, arg)
    ChatFrameUtil.AddSystemMessage(ChatFrameUtil.GetAuctionHouseNotificationText(notice, arg))
end
local function restricted()
    if not GameLimitedMode_IsActive() then return false end
    UIErrorsFrame:AddExternalErrorMessage(ERR_FEATURE_RESTRICTED_TRIAL)
    return true
end
function methods.HandleAuctionHouseShow(_, event)
    if st and st.auctionHostEvents and event == "AUCTION_HOUSE_SHOW" then return end
    if restricted() then C_AuctionHouse.CloseAuctionHouse() else ShowAuctionHouseFrame() end
end
function methods.HandleBarberShopClose() HideBarberShopFrame() end
function methods.HandleBarberShopOpen() ShowBarberShopFrame() end
function methods.HandleBehavioralNotification(frame, event, ...)
    frame:UnregisterEvent("BEHAVIORAL_NOTIFICATION")
    BehavioralMessagingTray_OnNotification(event, ...)
end
function methods.HandleCancelSummon() HideSummonConfirmationDialogs() end
function methods.HandleChallengeModeCompleted(frame, event, ...)
    ChallengeModeCompleteBanner_OnChallengeModeCompleted(event, ...)
    frame:UnregisterEvent("CHALLENGE_MODE_COMPLETED")
end
function methods.HandleChallengeModeKeystoneReceptableOpen() ShowChallengesKeystoneFrame() end
function methods.HandleConfirmDisenchantRoll(_, _, id, kind) ConfirmDisenchantRollDialog_Show(id, kind) end
function methods.HandleConfirmLootRoll(_, _, id, kind) ConfirmLootRollDialog_Show(id, kind) end
function methods.HandleConfirmSummon(_, _, a, b) ShowSummonConfirmationDialog(a, b) end
function methods.HandleConfirmTalentWipe(_, _, a, b)
    HideGossipFrame()
    ConfirmTalentWipeDialog_Show(a, b)
end
function methods.HandleConfirmXpLoss()
    local duration = GetResSicknessDuration()
    if duration then
        local low = UnitLevel("player") < Constants.LevelConstsExposed.MIN_RES_SICKNESS_LEVEL
        StaticPopup_Show(low and "XP_LOSS_NO_SICKNESS_NO_DURABILITY" or "XP_LOSS", duration, nil, duration)
    end
end
function methods.HandleCovenantPreviewOpen(_, _, ...) TryShowCovenantPreviewFrame(...) end
function methods.HandleCraftingOrdersHideCustomer() HideProfessionsCustomerOrdersFrame() end
function methods.HandleCraftingOrdersShowCustomer()
    if not restricted() then ShowProfessionsCustomerOrdersFrame() end
end
function methods.HandleCurrentSpellCastChanged(_, _, reset)
    GameEvent.HandleGarrisonFollowerTargetSpell()
    if StaticPopup_IsAnyDialogShown() then
        if reset then
            StaticPopup_Hide("BIND_ENCHANT")
            StaticPopup_Hide("REPLACE_ENCHANT")
            StaticPopup_Hide("ACTION_WILL_BIND_ITEM")
        end
        StaticPopup_Hide("TRADE_REPLACE_ENCHANT")
        StaticPopup_Hide("END_BOUND_TRADEABLE")
        StaticPopup_Hide("REPLACE_TRADESKILL_ENCHANT")
        if not SpellCanTargetGarrisonFollower(0) then
            StaticPopup_Hide("CONFIRM_FOLLOWER_UPGRADE")
            StaticPopup_Hide("CONFIRM_FOLLOWER_TEMPORARY_ABILITY")
        end
    end
    ItemButtonUtil.TriggerEvent(ItemButtonUtil.Event.ItemContextChanged)
end
function methods.HandleCvarUpdate(_, _, key)
    if key == "showTutorials" and GetCVarBool(key) and not NPE_InitializeIfLoaded() then NPE_LoadUI() end
end
function methods.HandleDailyResetInstanceWelcome(_, _, name, seconds)
    ChatFrameUtil.AddSystemMessage(format(DAILY_RESET_INSTANCE_WELCOME, name, SecondsToTime(seconds, nil, 1)))
end
function methods.HandleDisableTaxiBenchmark()
    FramerateFrame:EndBenchmark()
    ChatFrameUtil.AddSystemMessage(BENCHMARK_TAXI_MODE_OFF)
end
function methods.HandleEnableTaxiBenchmark()
    FramerateFrame:BeginBenchmark()
    ChatFrameUtil.AddSystemMessage(BENCHMARK_TAXI_MODE_ON)
end
function methods.HandleEnchantSpellSelected(frame)
    PlaySound(SOUNDKIT.ENCHANTMENT_SELECTED)
    if ItemButtonUtil.ShouldOpenBagsForEnchantSelection() then ItemButtonUtil.OpenAndFilterBags(frame) end
    if ItemButtonUtil.ShouldOpenCharacterFrameForEnchantSelection() then
        ItemButtonUtil.OpenAndFilterCharacterFrame()
        ItemButtonUtil.ConsumePendingItemSelectionSource()
    end
end
