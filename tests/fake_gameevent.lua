-- Level 9 Forever. Blizzard_Game/{Shared,Mainline,Camelot,Hardcore}/EventRouting.lua.
-- Startup is explicit. Registering a route does not claim its handler is modeled.
local st, installed, era, events, here, loadfile = ...
if era or not GameEvent then return end

local routes = {
    Shared = {
        TRADE_REQUEST = "TradeRequest",
        CHANNEL_INVITE_REQUEST = "ChannelInviteRequest",
        CHANNEL_PASSWORD_REQUEST = "ChannelPasswordRequest",
        ACTION_WILL_BIND_ITEM = "ActionWillBindItem",
        ADDON_ACTION_FORBIDDEN = "AddonActionForbidden",
        AUCTION_HOUSE_SCRIPT_DEPRECATED = "AuctionHouseScriptDeprecated",
        ALERT_REGIONAL_CHAT_DISABLED = "AlertRegionalChatDisabled",
        ALERT_AGE_VERIFICATION_RESTRICTED = "AlertAgeVerificationRestricted",
        AREA_SPIRIT_HEALER_IN_RANGE = "AreaSpiritHealerInRange",
        AREA_SPIRIT_HEALER_OUT_OF_RANGE = "AreaSpiritHealerOutOfRange",
        BARBER_SHOP_OPEN = "BarberShopOpen",
        BIND_ENCHANT = "BindEnchant",
        CONFIRM_BEFORE_USE = "ConfirmBeforeUse",
        CORPSE_IN_INSTANCE = "CorpseInInstance",
        CURSOR_CHANGED = "CursorChanged",
        DUEL_FINISHED = "DuelFinished",
        END_BOUND_TRADEABLE = "EndBoundTradeable",
        EXPERIMENTAL_CVAR_CONFIRMATION_NEEDED = "ExperimentalCVarConfirmationNeeded",
        GROUP_ROSTER_UPDATE = "GroupRosterUpdate",
        PARTY_INVITE_CANCEL = "PartyInviteCancel",
        NOTCHED_DISPLAY_MODE_CHANGED = "NotchedDisplayModeChanged",
        PLAYER_CAMPING = "PlayerCamping",
        PLAYER_CONTROL_LOST = "PlayerControlLost",
        PLAYER_LOGIN = "PlayerLogin",
        PLAYER_ENTERING_WORLD = "PlayerEnteringWorld",
        PLAYER_SKINNED = "PlayerSkinned",
        PLAYER_QUITING = "PlayerQuiting",
        QUEST_LOG_UPDATE = "QuestLogUpdate",
        UNIT_QUEST_LOG_CHANGED = "QuestLogUpdate",
        REPLACE_ENCHANT = "ReplaceEnchant",
        SAVED_VARIABLES_TOO_LARGE = "SavedVariablesTooLarge",
        BAG_OVERFLOW_WITH_FULL_INVENTORY = "BagOverflowWithFullInventory",
        TRADE_REPLACE_ENCHANT = "TradeReplaceEnchant",
        USE_BIND_CONFIRM = "UseBindConfirm",
        USE_NO_REFUND_CONFIRM = "UseNoRefundConfirm",
        WOW_MOUSE_NOT_FOUND = "WowMouseNotFound",
        DUEL_REQUESTED = "DuelRequested",
        DUEL_OUTOFBOUNDS = "DuelOutOfBounds",
        DUEL_INBOUNDS = "DuelInBounds",
        TRADE_REQUEST_CANCEL = "TradeRequestCancel",
        CONFIRM_LOOT_ROLL = "ConfirmLootRoll",
        INSTANCE_BOOT_START = "InstanceBootStart",
        INSTANCE_BOOT_STOP = "InstanceBootStop",
        INSTANCE_LOCK_START = "InstanceLockStart",
        INSTANCE_LOCK_STOP = "InstanceLockStop",
        INSTANCE_LOCK_WARNING = "InstanceLockWarning",
        CONFIRM_BINDER = "ConfirmBinder",
        CONFIRM_SUMMON = "ConfirmSummon",
        CANCEL_SUMMON = "CancelSummon",
        BILLING_NAG_DIALOG = "BillingNagDialog",
        IGR_BILLING_NAG_DIALOG = "IgrBillingNagDialog",
        GOSSIP_CONFIRM = "GossipConfirm",
        GOSSIP_CONFIRM_CANCEL = "GossipConfirmCancel",
        GOSSIP_CLOSED = "GossipConfirmCancel",
        GOSSIP_ENTER_CODE = "GossipEnterCode",
        TAXIMAP_OPENED = "TaxiMapOpened",
        REPORT_PLAYER_RESULT = "ReportPlayerResult",
        SURVEY_DELIVERED = "SurveyDelivered",
        TRIAL_CAP_REACHED_MONEY = "TrialCapReached",
        TRIAL_CAP_REACHED_LEVEL = "TrialCapReached",
        BEHAVIORAL_NOTIFICATION = "BehavioralNotification",
        SHARD_TRANSFER = "ShardTransferEvent",
    },
    Mainline = {
        ADDON_ACTION_BLOCKED = "ActionBlocked",
        ADVENTURE_MAP_OPEN = "AdventureMapOpen",
        ALLIED_RACE_OPEN = "AlliedRaceOpen",
        ANIMA_DIVERSION_OPEN = "AnimaDiversionOpen",
        ARCHAEOLOGY_SURVEY_CAST = "ArchaeologySurveyCast",
        ARCHAEOLOGY_TOGGLE = "ArchaeologyToggle",
        ARTIFACT_ENDGAME_REFUND = "ArtifactEndgameRefund",
        ARTIFACT_RELIC_FORGE_UPDATE = "ArtifactRelicForgeUpdate",
        ARTIFACT_RESPEC_PROMPT = "ArtifactRespecPrompt",
        ARTIFACT_UPDATE = "ArtifactUpdate",
        AUCTION_HOUSE_CLOSED = "AuctionHouseClosed",
        AUCTION_HOUSE_DISABLED = "AuctionHouseDisabled",
        AUCTION_HOUSE_SHOW = "AuctionHouseShow",
        AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION = "AuctionHouseNotification",
        AUCTION_HOUSE_SHOW_NOTIFICATION = "AuctionHouseNotification",
        BARBER_SHOP_CLOSE = "BarberShopClose",
        CHALLENGE_MODE_COMPLETED = "ChallengeModeCompleted",
        CHALLENGE_MODE_KEYSTONE_RECEPTABLE_OPEN = "ChallengeModeKeystoneReceptableOpen",
        CONFIRM_DISENCHANT_ROLL = "ConfirmDisenchantRoll",
        CONFIRM_TALENT_WIPE = "ConfirmTalentWipe",
        CONFIRM_XP_LOSS = "ConfirmXpLoss",
        CONVERT_TO_BIND_TO_ACCOUNT_CONFIRM = "ConvertToBindToAccountConfirm",
        CORPSE_IN_INSTANCE = "CorpseInInstance",
        CORPSE_IN_RANGE = "CorpseInRange",
        CORPSE_OUT_OF_RANGE = "CorpseOutOfRange",
        COVENANT_PREVIEW_OPEN = "CovenantPreviewOpen",
        CRAFTING_HOUSE_DISABLED = "CraftingHouseDisabled",
        CRAFTINGORDERS_HIDE_CUSTOMER = "CraftingOrdersHideCustomer",
        CRAFTINGORDERS_SHOW_CUSTOMER = "CraftingOrdersShowCustomer",
        CURRENT_SPELL_CAST_CHANGED = "CurrentSpellCastChanged",
        CVAR_UPDATE = "CvarUpdate",
        DAILY_RESET_INSTANCE_WELCOME = "DailyResetInstanceWelcome",
        DELETE_ITEM_CONFIRM = "DeleteItemConfirm",
        DISABLE_TAXI_BENCHMARK = "DisableTaxiBenchmark",
        DUEL_FINISHED = "DuelFinished",
        ENABLE_TAXI_BENCHMARK = "EnableTaxiBenchmark",
        ENCHANT_SPELL_SELECTED = "EnchantSpellSelected",
        EQUIP_BIND_CONFIRM = "EquipBindConfirm",
        EQUIP_BIND_REFUNDABLE_CONFIRM = "EquipBindRefundableConfirm",
        EQUIP_BIND_TRADEABLE_CONFIRM = "EquipBindTradeableConfirm",
        GARRISON_MISSION_NPC_CLOSED = "GarrisonMissionNpcClosed",
        GARRISON_MISSION_NPC_OPENED = "GarrisonMissionNpcOpened",
        GARRISON_RECRUITMENT_NPC_OPENED = "GarrisonRecruitmentNpcOpened",
        GARRISON_SHIPYARD_NPC_CLOSED = "GarrisonShipyardNpcClosed",
        GARRISON_SHIPYARD_NPC_OPENED = "GarrisonShipyardNpcOpened",
        GARRISON_TALENT_NPC_OPENED = "GarrisonTalentNpcOpened",
        GLOBAL_MOUSE_DOWN = "GlobalMouseEvent",
        GLOBAL_MOUSE_UP = "GlobalMouseEvent",
        GROUP_INVITE_CONFIRMATION = "GroupInviteConfirmation",
        HEIRLOOM_UPGRADE_TARGETING_CHANGED = "HeirloomUpgradeTargetingChanged",
        HEIRLOOMS_UPDATED = "HeirloomsUpdated",
        HIDE_HYPERLINK_TOOLTIP = "HideHyperlinkTooltip",
        INSTANCE_RESET_WARNING = "InstanceResetWarning",
        INVITE_TO_PARTY_CONFIRMATION = "InviteToPartyConfirmation",
        ISLAND_COMPLETED = "IslandCompleted",
        LEAVING_TUTORIAL_AREA = "LeavingTutorialArea",
        LOADING_SCREEN_DISABLED = "LoadingScreenDisabled",
        LOADING_SCREEN_ENABLED = "LoadingScreenEnabled",
        LOOT_BIND_CONFIRM = "LootBindConfirm",
        LOGOUT_CANCEL = "LogoutCancel",
        MACRO_ACTION_BLOCKED = "ActionBlocked",
        MACRO_ACTION_FORBIDDEN = "MacroActionForbidden",
        NOTCHED_DISPLAY_MODE_CHANGED = "NotchedDisplayModeChanged",
        PARTY_INVITE_REQUEST = "PartyInviteRequest",
        PERKS_PROGRAM_DISABLED = "PerksProgramDisabled",
        PERKS_PROGRAM_OPEN = "PerksProgramOpen",
        PET_BATTLE_PVP_DUEL_REQUEST_CANCEL = "PetBattlePvpDuelRequestCancel",
        PET_BATTLE_PVP_DUEL_REQUESTED = "PetBattlePvpDuelRequested",
        PET_BATTLE_QUEUE_PROPOSAL_ACCEPTED = "PetBattleQueueProposalResult",
        PET_BATTLE_QUEUE_PROPOSAL_DECLINED = "PetBattleQueueProposalResult",
        PET_BATTLE_QUEUE_PROPOSE_MATCH = "PetBattleQueueProposeMatch",
        PING_SYSTEM_ERROR = "PingSystemError",
        PLAYER_ALIVE = "PlayerAlive",
        PLAYER_CHOICE_UPDATE = "PlayerChoiceUpdate",
        PLAYER_DEAD = "PlayerDead",
        PLAYER_SOFT_INTERACT_CHANGED = "PlayerSoftInteractChanged",
        PLAYER_UNGHOST = "PlayerUnghost",
        PRODUCT_DISTRIBUTIONS_UPDATED = "ProductDistributionsUpdated",
        PROFESSION_EQUIPMENT_CHANGED = "ProfessionEquipmentChanged",
        PROFESSION_RESPEC_CONFIRMATION = "ProfessionRespecConfirmation",
        PVP_BRAWL_INFO_UPDATED = "UpdateBattlefieldStatus",
        QUEST_ACCEPT_CONFIRM = "QuestAcceptConfirm",
        RAID_INSTANCE_WELCOME = "RaidInstanceWelcome",
        RAISED_AS_GHOUL = "PlayerAlive",
        REMIX_ARTIFACT_UPDATE = "RemixArtifactUpdate",
        REMIX_END_OF_EVENT = "RemixEndOfEvent",
        REPLACE_TRADESKILL_ENCHANT = "ReplaceTradeskillEnchant",
        RESURRECT_REQUEST = "ResurrectRequest",
        RUNEFORGE_LEGENDARY_CRAFTING_OPENED = "RuneforgeLegendaryCraftingOpened",
        SCENARIO_UPDATE = "ScenarioUpdate",
        SCRIPTED_ANIMATIONS_UPDATE = "ScriptedAnimationsUpdate",
        SELF_RES_SPELL_CHANGED = "SelfResSpellChanged",
        SETTINGS_LOADED = "SettingsLoaded",
        SHIPMENT_CRAFTER_OPENED = "ShipmentCrafterOpened",
        SHOW_HYPERLINK_TOOLTIP = "ShowHyperlinkTooltip",
        SHOW_JOURNEYS_UI = "ShowJourneysUi",
        SHOW_PARTY_POSE_UI = "ShowPartyPoseUi",
        SOCKET_INFO_UPDATE = "SocketInfoUpdate",
        SPEC_INVOLUNTARILY_CHANGED = "SpecInvoluntarilyChanged",
        SPELL_CONFIRMATION_PROMPT = "SpellConfirmationPrompt",
        SPELL_CONFIRMATION_TIMEOUT = "SpellConfirmationTimeout",
        START_LOOT_ROLL = "StartLootRoll",
        TAXIMAP_OPENED = "TaxiMapOpened",
        TOKEN_AUCTION_SOLD = "TokenAuctionSold",
        TOYS_UPDATED = "ToysUpdated",
        TRADE_SKILL_SHOW = "TradeSkillShow",
        TRAIT_SYSTEM_INTERACTION_STARTED = "TraitSystemInteractionStarted",
        TRANSMOG_COLLECTION_UPDATED = "TransmogCollectionUpdated",
        UI_ERROR_POPUP = "UiErrorPopup",
        UI_SCALE_CHANGED = "UiScaleChanged",
        UPDATE_BATTLEFIELD_STATUS = "UpdateBattlefieldStatus",
        UPDATE_SPELL_TARGET_ITEM_CONTEXT = "UpdateSpellTargetItemContext",
        USE_GLYPH = "UseGlyph",
        VARIABLES_LOADED = "VariablesLoaded",
        WARFRONT_COMPLETED = "WarfrontCompleted",
        WORLD_CURSOR_TOOLTIP_UPDATE = "WorldCursorTooltipUpdate",
    },
    Camelot = {
        CORPSE_IN_RANGE = "CorpseInRange",
        CORPSE_OUT_OF_RANGE = "CorpseOutOfRange",
        CURSOR_CHANGED = "CursorChanged",
        DELETE_ITEM_CONFIRM = "DeleteItemConfirm",
        DUEL_TO_THE_DEATH_REQUESTED = "DuelToTheDeathRequested",
        LFG_ENABLED_STATE_CHANGED = "LFGEnabledStateChanged",
        PLAYER_ALIVE = "PlayerAlive",
        PLAYER_DEAD = "PlayerDead",
        PLAYER_ENTERING_WORLD = "PlayerEnteringWorld",
        PLAYER_GUILD_UPDATE = "PlayerGuildUpdate",
        SELF_RES_SPELL_CHANGED = "SelfResSpellChanged",
        TRAINER_SHOW = "TrainerShow",
    },
    Hardcore = {
        CORPSE_IN_RANGE = "CorpseInRange",
        CORPSE_OUT_OF_RANGE = "CorpseOutOfRange",
        PLAYER_DEAD = "PlayerDead",
        PLAYER_GUILD_UPDATE = "PlayerGuildUpdate",
    },
}
local methods, handlers, dispatcher = {}, {}
function methods.RegisterInternalEvent(event, callback)
    if not dispatcher then
        dispatcher = CreateFrame("Frame")
        dispatcher:SetScript("OnEvent", function(frame, name, ...)
            local fn = handlers[name]
            if fn then fn(frame, name, ...) end
        end)
    end
    if handlers[event] == nil then dispatcher:RegisterEvent(event) end
    handlers[event] = callback
end
function methods.UnregisterInternalEvent(event)
    if handlers[event] ~= nil then
        dispatcher:UnregisterEvent(event)
        handlers[event] = nil
    end
end
function methods.RegisterInternalEvents(callbacks)
    for event, fn in pairs(callbacks) do GameEvent.RegisterInternalEvent(event, fn) end
end
for family, names in pairs(routes) do
    local callbacks = {}
    for event, suffix in pairs(names) do
        -- Only internal subscriptions are bounded by the offline event inventory.
        if not events or events[event] then
            local key = "Handle"..suffix
            callbacks[event] = function(...) GameEvent[key](...) end
        end
    end
    if family == "Shared" then
        callbacks.CHAT_MSG_WHISPER = function(frame, event, ...)
            if select(6, ...) == "GM" then GameEvent.HandleGMChatWhisper(frame, event, ...) end
        end
    end
    methods["Register"..family.."Events"] = function()
        GameEvent.RegisterInternalEvents(callbacks)
        if family == "Mainline" then
            EventUtil.RegisterOnceFrameEventAndCallback("SETTINGS_LOADED", function() GameEvent.CheckNPETutorial() end)
        end
    end
end
function methods.InitEvents()
    GameEvent.RegisterSharedEvents()
    GameEvent.RegisterMainlineEvents()
    GameEvent.RegisterCamelotEvents()
end

-- EventImplementation.lua. Keep the popup's format arguments separate from its data.
local function popupNames(names, action)
    for suffix, dialog in pairs(names) do
        methods["Handle"..suffix] = function(_, _, a, b) action(dialog, a, b) end
    end
end
popupNames({
    ExperimentalCVarConfirmationNeeded = "EXPERIMENTAL_CVAR_WARNING",
    ActionWillBindItem = "ACTION_WILL_BIND_ITEM", AuctionHouseScriptDeprecated = "AUCTION_HOUSE_DEPRECATED",
    AlertRegionalChatDisabled = "REGIONAL_CHAT_DISABLED", BindEnchant = "BIND_ENCHANT",
    ConfirmBeforeUse = "CONFIM_BEFORE_USE", CorpseInInstance = "RECOVER_CORPSE_INSTANCE",
    PlayerCamping = "CAMP", PlayerQuiting = "QUIT", BagOverflowWithFullInventory = "CLIENT_INVENTORY_FULL_OVERFLOW",
    UseBindConfirm = "USE_BIND", UseNoRefundConfirm = "USE_NO_REFUND_CONFIRM", WowMouseNotFound = "WOW_MOUSE_NOT_FOUND",
    DuelOutOfBounds = "DUEL_OUTOFBOUNDS", IgrBillingNagDialog = "IGR_BILLING_NAG",
    RemixEndOfEvent = "REMIX_END_OF_EVENT_NOTICE", LeavingTutorialArea = "LEAVING_TUTORIAL_AREA",
    PlayerPlunderstormTransfering = "PLUNDERSTORM_LEAVE", ConvertToBindToAccountConfirm = "CONVERT_TO_BIND_TO_ACCOUNT_CONFIRM",
    AuctionHouseDisabled = "AUCTION_HOUSE_DISABLED", CraftingHouseDisabled = "CRAFTING_HOUSE_DISABLED",
    PerksProgramDisabled = "PERKS_PROGRAM_DISABLED", SpecInvoluntarilyChanged = "SPEC_INVOLUNTARILY_CHANGED",
}, function(d) StaticPopup_Show(d) end)
popupNames({
    TradeRequest = "TRADE", SavedVariablesTooLarge = "SAVED_VARIABLES_TOO_LARGE",
    DuelRequested = "DUEL_REQUESTED", ConfirmBinder = "CONFIRM_BINDER", BillingNagDialog = "BILLING_NAG",
    PetBattlePvpDuelRequested = "PET_BATTLE_PVP_DUEL_REQUESTED", ProfessionRespecConfirmation = "CONFIRM_PROFESSION_RESPEC",
}, function(d, a) StaticPopup_Show(d, a) end)
popupNames({
    TradeReplaceEnchant = "TRADE_REPLACE_ENCHANT", ReplaceEnchant = "REPLACE_ENCHANT",
    ReplaceTradeskillEnchant = "REPLACE_TRADESKILL_ENCHANT",
}, function(d, a, b) StaticPopup_Show(d, a, b) end)
popupNames({ EndBoundTradeable = "END_BOUND_TRADEABLE", GossipEnterCode = "GOSSIP_ENTER_CODE" },
    function(d, a) StaticPopup_Show(d, nil, nil, a) end)
popupNames({ ChannelPasswordRequest = "CHAT_CHANNEL_PASSWORD", AddonActionForbidden = "ADDON_ACTION_FORBIDDEN" },
    function(d, a) StaticPopup_Show(d, a, nil, a) end)
popupNames({
    AreaSpiritHealerOutOfRange = "AREA_SPIRIT_HEAL", ShardTransferEvent = "SHARD_TRANSFER_IMMINENT_EVENT",
    DuelInBounds = "DUEL_OUTOFBOUNDS", TradeRequestCancel = "TRADE", PetBattlePvpDuelRequestCancel = "PET_BATTLE_PVP_DUEL_REQUESTED",
}, function(d) StaticPopup_Hide(d) end)
local bind = {
    EquipBindConfirm = "EQUIP_BIND", EquipBindRefundableConfirm = "EQUIP_BIND_REFUNDABLE",
    EquipBindTradeableConfirm = "EQUIP_BIND_TRADEABLE",
}
popupNames(bind, function(d, slot, location)
    for _, other in pairs(bind) do if other ~= d then StaticPopup_Hide(other) end end
    StaticPopup_Show(d, nil, nil, {slot = slot, itemLocation = location})
end)
function methods.HandleLogoutCancel()
    CancelLogout()
    StaticPopup_Hide("CAMP")
    StaticPopup_Hide("PLUNDERSTORM_LEAVE")
    StaticPopup_Hide("QUIT")
end
function methods.HandleDuelFinished()
    StaticPopup_Hide("DUEL_REQUESTED")
    StaticPopup_Hide("DUEL_OUTOFBOUNDS")
end
function methods.HandleGossipConfirmCancel()
    StaticPopup_Hide("GOSSIP_CONFIRM")
    StaticPopup_Hide("GOSSIP_ENTER_CODE")
end
function methods.HandleDuelToTheDeathRequested(_, _, name)
    StaticPopup_Show("DUEL_TO_THE_DEATH_REQUESTED", name, name)
end
function methods.HandleChannelInviteRequest(_, _, channel, player)
    if GetCVarBool("blockChannelInvites") then DeclineChannelInvite(channel)
    else StaticPopup_Show("CHAT_CHANNEL_INVITE", channel, player, channel) end
end
function methods.HandleCursorChanged()
    if not CursorHasItem() and not InputUtil.IsGamepadUIEnabled() then
        StaticPopup_Hide("EQUIP_BIND")
        StaticPopup_Hide("EQUIP_BIND_TRADEABLE")
    end
end
function methods.HandleDeleteItemConfirm(_, _, name, quality, _, quest, guid)
    local good = quality >= Enum.ItemQuality.Rare and quality ~= Enum.ItemQuality.Heirloom
    local dialog = "DELETE_"..(good and "GOOD_" or "")..(quest == 1 and "QUEST_ITEM" or "ITEM")
    if good and InputUtil.IsGamepadUIEnabled() then dialog = dialog.."_GAMEPAD" end
    StaticPopup_Show(dialog, name, nil, { itemGUID = guid })
end
function methods.HandleCorpseInRange()
    if not C_GameRules.IsHardcoreActive() then StaticPopup_Show("RECOVER_CORPSE")
    elseif not IsGuildLeader() then StaticPopup_Show("HARDCORE_RECOVER_CORPSE") end
end
function methods.HandleCorpseOutOfRange()
    StaticPopup_Hide("HARDCORE_RECOVER_CORPSE")
    StaticPopup_Hide("HARDCORE_CORPSE_INSTANCE")
    StaticPopup_Hide("RECOVER_CORPSE")
    StaticPopup_Hide("RECOVER_CORPSE_INSTANCE")
    StaticPopup_Hide("XP_LOSS")
end
function methods.HandlePingSystemError(_, _, message)
    UIErrorsFrame:AddMessage(message, RED_FONT_COLOR:GetRGBA())
end
function methods.CheckNPETutorial()
    if C_PlayerInfo.IsPlayerNPERestricted() and UnitLevel("player") == 1 then SetCVar("showTutorials", 1) end
    NPE_LoadUI()
end
function methods.HandleVariablesLoaded(_, event)
    LocalizeFrames()
    if GetCVar("timeMgrAlarmEnabled") == "1" then TimeManager_LoadUI() end
    if GetCVar("showBattlefieldMinimap") == "1" then BattlefieldMap_LoadUI() end
    if not C_ChatInfo.AreOutgoingAddonChatMessagesRestricted() then CooldownBroadcaster_LoadUI() end
    local gm = GetCVar("lastTalkedToGM")
    if gm ~= "" then RestoreGMChatFrameSession(gm) end
    CheckActiveStoreForFree(event)
    EventUtil.TriggerOnVariablesLoaded()
end
function methods.HandlePlayerLogin()
    TimeManager_LoadUI()
    CombatLog_LoadUI()
end

-- Camelot overrides Mainline's handler with an empty body.
st.clientHooks = st.clientHooks or {}
st.clientHooks["GameEvent.HandleUpdateBattlefieldStatus"] = true
function methods.HandleUpdateBattlefieldStatus() end

local function api(key, fn)
    if st.generated[key] and rawget(_G, key) == st.generated[key] then
        _G[key] = fn
        st.generated[key], st.installedFrom[key] = nil, "fake_gameevent.lua"
        installed[#installed+1] = key
    end
end
-- Blizzard_StaticPopup_Game/GameDialogDefs. Pass through the actual roll,
-- option and summon identifiers so the pooled dialog can reply to the caller.
local function confirmRoll(id, choice, fmt)
    local _, name, _, quality = GetLootRollItemInfo(id)
    local color = ColorManager.GetColorDataForItemQuality(quality)
    if color then name = color.hex..name.."|r" end
    local d = StaticPopup_Show("CONFIRM_LOOT_ROLL",name)
    if d then
        d:SetFormattedText(fmt,name)
        d.data, d.data2 = id, choice
    end
end
api("ConfirmLootRollDialog_Show",function(id,choice) confirmRoll(id,choice,LOOT_NO_DROP) end)
api("ConfirmDisenchantRollDialog_Show",function(id,choice) confirmRoll(id,choice,LOOT_NO_DROP_DISENCHANT) end)
api("ConfirmTalentWipeDialog_Show",function(cost,kind)
    return StaticPopup_Show("CONFIRM_TALENT_WIPE",_G["CONFIRM_TALENT_WIPE_"..kind],nil,{cost=cost})
end)
api("GossipConfirmDialog_Show",function(id,text,cost)
    return StaticPopup_Show("GOSSIP_CONFIRM",text,nil,{optionID=id,cost=cost or 0})
end)
api("IsSummonConfirmationDialogVisible",function()
    return StaticPopup_Visible("CONFIRM_SUMMON_STARTING_AREA") or StaticPopup_Visible("CONFIRM_SUMMON_SCENARIO")
        or StaticPopup_Visible("CONFIRM_SUMMON")
end)
api("ShowSummonConfirmationDialog",function(reason,skip)
    if skip then return StaticPopup_Show("CONFIRM_SUMMON_STARTING_AREA") end
    return StaticPopup_Show(reason == Enum.SummonReason.Scenario and "CONFIRM_SUMMON_SCENARIO" or "CONFIRM_SUMMON")
end)
api("HideSummonConfirmationDialogs",function()
    StaticPopup_Hide("CONFIRM_SUMMON")
    StaticPopup_Hide("CONFIRM_SUMMON_SCENARIO")
    StaticPopup_Hide("CONFIRM_SUMMON_STARTING_AREA")
end)
api("ShowInstanceBootDialog",function()
    local garrison = C_Garrison and C_Garrison.IsOnGarrisonMap and C_Garrison.IsOnGarrisonMap()
    return StaticPopup_Show(garrison and "GARRISON_BOOT" or "INSTANCE_BOOT")
end)
api("HideInstanceBootDialog",function()
    StaticPopup_Hide("INSTANCE_BOOT")
    StaticPopup_Hide("GARRISON_BOOT")
end)
api("ShowInstanceLockDialog",function(enforce)
    return StaticPopup_Show("INSTANCE_LOCK",nil,nil,{enforceTime=enforce})
end)
api("HideInstanceLockDialog",function() StaticPopup_Hide("INSTANCE_LOCK") end)

local force = {}
-- Mainline and Camelot EventImplementation. Prompt timeouts identify the spell,
-- not just the popup type, so an older timeout cannot dismiss a newer prompt.
local kind = Enum.ConfirmationPromptUIType
local prompts = {
    [kind.StaticText]="SPELL_CONFIRMATION_PROMPT", [kind.StaticTextAlert]="SPELL_CONFIRMATION_PROMPT_ALERT",
    [kind.SimpleWarning]="SPELL_CONFIRMATION_WARNING", [kind.SimpleWarningAlert]="SPELL_CONFIRMATION_WARNING_ALERT",
}
function methods.HandleSpellConfirmationPrompt(_, _, spell, form, text, duration, currency, cost, difficulty, item, context, level)
    if form == kind.BonusRoll then
        BonusRollFrame_StartBonusRoll(spell, text, duration, currency, cost, difficulty, item, context, level)
    elseif prompts[form] then
        if form == kind.SimpleWarning or form == kind.SimpleWarningAlert then duration = nil end
        StaticPopup_Show(prompts[form], text, duration, spell)
    end
end
function methods.HandleSpellConfirmationTimeout(_, _, spell, form)
    if form == kind.BonusRoll then BonusRollFrame_CloseBonusRoll()
    elseif prompts[form] then StaticPopup_Hide(prompts[form], spell) end
end
function methods.HandleStartLootRoll(_, _, id, duration)
    if not InputUtil.IsGamepadUIEnabled() then GroupLootContainer_AddRoll(id, duration) end
end
function methods.HandleSurveyDelivered(dispatcher, event)
    WowSurveyStatusFrame_OnSurveyDelivered(event)
    dispatcher:UnregisterEvent("SURVEY_DELIVERED")
end
function methods.HandleTalentsInvoluntarilyReset(_, _, pet)
    if not C_PlayerInfo.IsReturningCharacter() then
        StaticPopup_Show(pet and "TALENTS_INVOLUNTARILY_RESET_PET" or "TALENTS_INVOLUNTARILY_RESET")
    end
end
function methods.HandleTokenAuctionSold()
    local item = Item:CreateFromItemID(WOW_TOKEN_ITEM_ID)
    item:ContinueOnItemLoad(function()
        ChatFrameUtil.AddSystemMessage(ERR_AUCTION_SOLD_S:format(item:GetItemName()))
    end)
end
function methods.HandleToysUpdated(dispatcher, _, id, isNew)
    if not CollectionsJournal and id and isNew then
        dispatcher.newToys = dispatcher.newToys or {}
        dispatcher.newToys[id] = true
        dispatcher.autoPageToCollectedToyID = id
        SetCVar("petJournalTab", COLLECTIONS_JOURNAL_TAB_INDEX_TOYS)
    end
end
function methods.HandleTransmogCollectionUpdated(dispatcher)
    if CollectionsJournal then return end
    local id = C_TransmogCollection.GetLatestAppearance()
    if id and id ~= dispatcher.latestAppearanceID then
        dispatcher.latestAppearanceID = id
        SetCVar("petJournalTab", 5)
    end
end
function methods.HandleTrialCapReached(dispatcher, event)
    if not GameLimitedMode_IsActive() then return end
    if event == "TRIAL_CAP_REACHED_LEVEL" then ChatFrameUtil.AddSystemMessage(CAPPED_LEVEL_TRIAL)
    elseif event == "TRIAL_CAP_REACHED_MONEY" then ChatFrameUtil.AddSystemMessage(CAPPED_MONEY_TRIAL) end
    dispatcher:UnregisterEvent("TRIAL_CAP_REACHED_MONEY")
    dispatcher:UnregisterEvent("TRIAL_CAP_REACHED_LEVEL")
end
function methods.HandleUpdateSpellTargetItemContext()
    if not C_Spell.TargetSpellIsEnchanting() then ItemButtonUtil.ClearPendingItemSelectionSource() end
    ItemButtonUtil.TriggerEvent(ItemButtonUtil.Event.ItemContextChanged)
end
function methods.HandleUseGlyph(dispatcher, event, ...)
    dispatcher:UnregisterEvent("USE_GLYPH")
    OpenPlayerSpellsToGlyphTarget(event, ...)
end
function methods.HandleTaxiMapOpened(_, _, system)
    if system == Enum.UIMapSystem.Taxi then ShowTaxiMapFrame() else ShowFlightMapFrame() end
end
function methods.HandleTrainerShow()
    ClassTrainerFrame_LoadUI()
    ShowUIPanel(ClassTrainerFrame)
end
function methods.HandleSettingsLoaded() MultiActionBar_Update() end
function methods.HandleShipmentCrafterOpened() ShowGarrisonCapacitiveDisplayFrame() end
function methods.HandleShowHyperlinkTooltip(_, _, link) GameTooltip_ShowEventHyperlink(link) end
function methods.HandleShowJourneysUi(_, _, faction) OpenEncounterJournalToJourney(faction) end
function methods.HandleShowPartyPoseUi(_, _, id, won) ShowMatchCelebrationPartyPoseFrame(id, won) end
function methods.HandleSocketInfoUpdate() ShowItemSocketingFrame() end
function methods.HandleTradeSkillShow() ShowProfessionsFrame() end
function methods.HandleTraitSystemInteractionStarted(_, _, id) TraitUtil.OpenTraitFrame(id) end
function methods.HandleUiErrorPopup(_, _, kind, text) StaticPopup_ShowNotification("UI_ERROR_", kind, text) end
function methods.HandleUiScaleChanged() UpdateScaleForFitForOpenPanels() end
function methods.HandleWarfrontCompleted(_, _, map, winner) WarfrontsPartyPoseFrame_TryShow(map, winner) end
function methods.HandleWorldCursorTooltipUpdate(_, _, anchor) GameTooltip:SetWorldCursor(anchor) end

-- The private source environment caches UI objects before the fixture installs
-- its item callbacks, bar settings, chat and load-on-demand panels.
-- GameDialogDefs runs in a separate environment with private helpers and
-- expects the full XML Resize implementation before attaching loot identifiers.
for _, name in ipairs({"ConfirmLootRoll","ConfirmDisenchantRoll","GossipConfirm","InstanceBootStart","InstanceBootStop",
    "InstanceLockStart","InstanceLockStop","InstanceLockWarning","SpellConfirmationPrompt","SpellConfirmationTimeout","TrialCapReached","TokenAuctionSold",
    "StartLootRoll","TalentsInvoluntarilyReset","TrainerShow","SettingsLoaded","UiScaleChanged","SocketInfoUpdate","TradeSkillShow","TaxiMapOpened"}) do
    force["Handle"..name] = true
end
-- The pinned auction model subscribes before addons and owns the session edge.
if st.auctionHostEvents then
    force.HandleAuctionHouseShow, force.HandleAuctionHouseClosed = true, true
end

for _, section in ipairs({"start", "group", "player"}) do
    assert(loadfile(here .. "/fake_gameevent_" .. section .. ".lua"))(methods, force, api, st)
end
for key, fn in pairs(methods) do
    local path = "GameEvent."..key
    if st.generated[path] and GameEvent[key] == st.generated[path]
        or force[key] and st.installedFrom[path] == "blizzard-ui" then
        GameEvent[key] = fn
        installed[#installed+1] = path
        st.generated[path], st.installedFrom[path] = nil, "fake_gameevent.lua"
    end
end
