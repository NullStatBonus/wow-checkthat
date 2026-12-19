-- Record actual fixture callbacks. No direct event injection or synthetic handler calls.
local Runner = dofile("tools/entry_runner.lua")
local write = io.write
local interface = assert(tonumber(arg[1]))
local rows = {}
local function exercise(ctx)
    local function collect(trigger, ns)
        for _, event in ipairs(ns.received) do
            rows[#rows + 1] = trigger .. "\t" .. event.name .. "\t" .. event.count .. "\t" .. event.types .. "\n"
        end
        ns.received = {}
    end
    local function action(trigger, fn, ...)
        fn(...)
        ctx.advance(0)
        collect(trigger, ctx.ns)
    end
    local function change(trigger, patch) action(trigger, ctx.character, patch) end
    collect("load", ctx.ns)
    action("render", ctx.advance, 1/32)
    change("profiles-loading", { raidProfiles = { loaded = false } })
    change("profiles-loaded", { raidProfiles = { loaded = true, { name = "Group" } } })
    change("expansion-before", { player = { expansion = 0, accountExpansion = 1 } })
    change("expansion-unlocked", { player = { expansion = 1, accountExpansion = 1 } })
    if SetAllowRecentAlliesSeeLocation then
        action("location-privacy", SetAllowRecentAlliesSeeLocation, not GetAllowRecentAlliesSeeLocation())
    end
    change("incoming-ping", { location = { minimapPing = { unitTarget = "player", x = 0.2, y = -0.1 } } })
    action("incoming-diagnostic", ctx.state, { incomingWarning = "Example exceeded its execution limit",
        incomingForbidden = { addon = "Example", call = "UseAction()" } })
    action("incoming-blocked-macro", ctx.state, { incomingMacro = { call = "UseAction()", forbidden = false } })
    action("incoming-forbidden-macro", ctx.state, { incomingMacro = { call = "UseAction()", forbidden = true } })
    action("incoming-save-limit", ctx.state, { incomingSaveFailure = "Example" })
    action("incoming-system-message", ctx.state, { incomingSystem = { text = "Ready", r = 0, g = .5, b = 1 } })
    action("incoming-report-result", ctx.state, { incomingReportResult = {
        result = Enum.SendReportResult.GeneralError, reportType = Enum.ReportType.Chat,
    } })
    if C_Ping and C_Ping.SendMacroPing then
        action("ping-settings", ctx.state, { ping = { cooldownMs = 500 } })
        action("ping", C_Ping.SendMacroPing, { type = 1 })
        action("ping-retry", C_Ping.SendMacroPing, { type = 1 })
    end
    action("timer-start", ctx.state, { worldTimers = { [9] = { name = "Timer", elapsed = 0, type = 1 } } })
    action("timer-stop", ctx.state, { worldTimers = false })
    action("played", RequestTimePlayed)
    action("barber-visit", ctx.state, { barber = { open = true, character = { sex = 2 } } })
    action("barber-zoom", C_BarberShop.SetCameraZoomLevel, 1)
    action("barber-preview", C_BarberShop.SetSelectedSex, 3)
    action("barber-apply", C_BarberShop.ApplyCustomizationChoices)
    action("barber-cancel", C_BarberShop.Cancel)
    action("aura-edit", C_UnitAuras.SwitchAuraDataProvider)
    action("aura-reset", C_UnitAuras.ResetAuraDataProvider)
    action("adventure-map", ctx.state, { adventureMap = { followerTypeID = 2, mapID = 1 } })
    if C_AdventureMap then
        action("adventure-close", C_AdventureMap.Close)
    end
    if C_LoreText then
        change("campaign-setup", { quests = { campaigns = { [3] = { lore = { { text = "Title", isHeader = true } } } } } })
        action("campaign-lore", C_LoreText.RequestLoreTextForCampaignID, 3)
    end
    action("screenshot", Screenshot)
    action("duel", ctx.state, { duel = { name = "Rival" } })
    action("duel-accept", AcceptDuel)
    action("incoming-duel-out-of-bounds", ctx.state, { duel = { outOfBounds = true } })
    action("incoming-duel-in-bounds", ctx.state, { duel = { outOfBounds = false } })
    action("duel-end", ctx.state, { duel = false })
    action("hardcore-duel", ctx.state, { gameRules = { HardcoreRuleset = true }, duel = { name = "Scout", toTheDeath = true } })
    action("hardcore-end", ctx.state, { gameRules = { HardcoreRuleset = false }, duel = false })
    action("quest-notice", ctx.state, { incomingInfo = { id = LE_GAME_ERR_QUEST_ACCEPTED_S, args = { "Errand" } } })
    action("navigation", ctx.state, { systemVisibility = { [Enum.UISystemType.InGameNavigation] = true } })
    action("immersive-start", ctx.state, { immersiveInteraction = true })
    action("immersive-end", ctx.state, { immersiveInteraction = false })
    if C_InputInterfaceStyle then
        action("controller", ctx.state, { inputInterfaceStyle = Enum.InputDeviceInterfaceType.Gamepad })
        action("keyboard", ctx.state, { inputInterfaceStyle = Enum.InputDeviceInterfaceType.Mkb })
        action("player-swing", ctx.state, { playerSwing = { swingDuration = 2.5, swingType = Enum.PlayerSwingType.OffHand } })
    end
    action("cooldowns-loaded", ctx.state, { cooldownViewer = { [8] = { spellID = 20 } } })
    action("cooldown-hotfix", ctx.state, { cooldownViewerHotfix = { [8] = { spellID = 20, name = "Revised" } } })
    action("cooldown-override", ctx.state, { cooldownViewer = { [8] = { spellID = 20, overrideSpellID = 21 } } })
    action("toast", ctx.state, { toasts = { { title = "Ready" } } })
    action("widget-set", ctx.state, { uiWidgets = { setIDs = { TopCenter = 22 } } })
    action("widget-row", ctx.state, { uiWidgets = { widgetID = 51, widgetSetID = 22, widgetType = 2, visualization = {} } })
    if C_ColorOverrides then
        action("override", C_ColorOverrides.SetColorOverride, Enum.ColorOverride.ItemQualityPoor, CreateColor(0, 1, 0))
        action("reset-colors", C_ColorOverrides.ClearColorOverrides)
    else
        action("override", ctx.state, { colorOverrides = { [Enum.ColorOverride.ItemQualityPoor] = { 0, 1, 0 } } })
        action("reset-colors", ctx.state, { colorOverrides = false })
    end
    action("redock-chat", RedockChatWindows)
    action("reset-chat", ResetChatWindows, 16)
    action("chat-color", ChangeChatColor, "SAY", 0.8, 0.7, 0.6)
    GameTooltip:SetOwner(UIParent, "ANCHOR_NONE")
    GameTooltip:SetItemByID(6948)
    assert(C_Item.GetItemInfo(6948) == nil, "expected a cold item lookup")
    ctx.advance(0)
    collect("item-info", ctx.ns)
    assert(C_Item.GetItemInfo(6948), "item info was not cached after delivery")
    action("item-load", C_Item.RequestLoadItemDataByID, 6948)
    if C_TooltipInfo and C_TooltipInfo.GetWorldCursor then
        action("world-hover", ctx.state, { tooltipData = { worldCursor = { name = "Chest", anchorType = Enum.WorldCursorAnchorType.Cursor } } })
        action("world-leave", ctx.state, { tooltipData = false })
    end
    local locked = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    ctx.combat(true)
    local ok, err = pcall(locked.Hide, locked)
    assert(not ok and tostring(err):find("protected frame", 1, true), "expected combat lockdown")
    ctx.combat(false)
    collect("combat", ctx.ns)
    ctx.modifier("shift", true)
    ctx.modifier("shift", false)
    collect("modifier", ctx.ns)
    SetCVar("autoLootDefault", "1")
    ctx.advance(0)
    collect("settings", ctx.ns)
    local inventoryBags = { [0] = { slots = { { id = 2589, isNew = true } } }, [1] = {} }
    local bankTab = Enum.BagIndex.CharacterBankTab_1
    if bankTab then inventoryBags[bankTab] = { bankFlagSlot = 1 } end
    change("inventory", { bags = inventoryBags,
        money = 100, equipment = { [16] = 25, [1] = { id = 12640, itemLevel = 48, durability = 20, maxDurability = 30 } } })
    action("clear-new", C_NewItems.RemoveNewItem, 0, 1)
    action("incoming-item", ctx.state, { itemPrompt = { event = "TRADE_REPLACE_ENCHANT",
        location = ItemLocation:CreateFromEquipmentSlot(16), existing = "Old", replacement = "New" } })
    action("cancel-enchant", ctx.state, { itemPrompt = false })
    action("pickup", C_Container.PickupContainerItem, 0, 1)
    action("return-item", C_Container.PickupContainerItem, 0, 1)
    action("pickup-for-delete", C_Container.PickupContainerItem, 0, 1)
    action("delete-request", ctx.click, "WorldFrame")
    action("cancel-delete", ClearCursor)
    action("bag-search", C_Container.SetItemSearch, "cloth")
    action("bag-filter", C_Container.SetBagSlotFlag, 1, 1, true)
    if bankTab or C_Container.IsBagSlotFlagEnabledOnOtherBankBags then
        action("bank-filter", C_Container.SetBagSlotFlag, bankTab or NUM_BAG_SLOTS + 1, 1, true)
    end
    C_Container.PickupContainerItem(0, 1)
    ctx.advance(0)
    PutItemInBag(20)
    ctx.advance(0)
    collect("transfer", ctx.ns)
    action("bag-open", OpenBag, 1)
    change("bag-resize", { bags = { [0] = {}, [1] = { size = 8 } } })
    action("close-resized-bag", CloseBag, 1)
    local guard = "Creature-0-0-0-0-2-0000000002"
    change("units", { player = { health = 50, maxHealth = 100, honor = 20, honorMax = 100, honorLevel = 2, level = 20, maxLevel = 50, pvpRank = 3, pvpName = "Scout", chargedPowerPoints = { 2 },
        screenshotFails = true, comboTargetGUID = guard, comboPoints = 2, percentMaxHealthAdjusted = 0.25,
        absorb = 12, incomingHeal = 8, healAbsorb = 4, powerType = 3, power = 20, maxPower = 120,
        threatByMob = { [guard] = { status = 2, value = 50 } } },
        target = { name = "Guard", guid = guard, powerType = 0, power = 60, faction = "Horde", distance = 249 },
        softenemy = { name = "Guard", guid = guard }, softfriend = { name = "Friend", guid = "Player-1-4" },
        softinteract = { name = "Guard", guid = guard },
        pet = { name = "Pet", guid = "Pet-1", canRename = true, actions = { { name = "Bite", spellID = 17, usable = false } } }, mouseover = { name = "Mouseover" }, markers = { target = 8 },
        auras = { player = { { name = "Shield", spellId = 17 } } } })
    action("screenshot-failure", Screenshot)
    action("combat-hit", ctx.state, { combatHit = { target = "player", amount = 42, schoolMask = 4, flagText = "CRITICAL" } })
    action("party-kill", ctx.state, { combatHit = { attacker = "player", target = "target", amount = 10, schoolMask = 1, partyKill = true } })
    change("focus", { focus = { name = "Focus", guid = "Player-1-3", player = true }, targettarget = { name = "Target of target" } })
    action("inspect", NotifyInspect, "focus")
    change("unit-status", { target = { name = "Guard", guid = guard, powerType = 0, power = 55, distance = 250, faction = "Alliance", classification = "elite", targetable = false },
        focus = { name = "Focus", guid = "Player-1-3", player = true, connected = false, pvp = true } })
    change("nameplates", { nameplates = { { name = "Boar", guid = "Creature-0-0-0-0-1-0000000001" } } })
    change("incoming-camera-turn", { nameplates = {
        { name = "Boar", guid = "Creature-0-0-0-0-1-0000000001", behindCamera = true },
    } })
    change("nameplates", { nameplates = {} })
    change("restricted-plate", { nameplates = { { name = "Scout", guid = "Creature-0-0-0-0-2-0000000002", forbidden = true } } })
    change("restricted-plate", { nameplates = {} })
    local trainingPet = { name = "Pet", guid = "Pet-1", specialization = "Ferocity", specializations = { { id = 11 }, { id = 12 } }, selectedSpec = 1, xp = 5, totalPoints = 5, usedPoints = 1, happiness = 2, canRename = true,
        talents = { unspent = 1, tabs = { { name = "Ferocity", talents = { { id = 122, rank = 0 } } } } },
        actions = { { name = "Bite", spellID = 17 } } }
    change("pet-training", { pet = trainingPet })
    if SetPreviewPrimaryTalentTree then
        action("preview-pet", AddPreviewTalentPoints, 1, 1, 1, true, 1)
        action("learn-pet", LearnPreviewTalents, true)
    end
    action("drag-pet", PickupPetAction, 1)
    action("clear-pet", ClearCursor)
    if C_SpecializationInfo.SetPetSpecialization then
        action("pet-specialization", C_SpecializationInfo.SetPetSpecialization, 2)
    else
        trainingPet.specialization = "Tenacity"
        change("pet-specialization", { pet = trainingPet })
    end
    action("pet-rename", C_PetInfo.PetRename or PetRename, "Scout")
    action("pet-mode", PetPassiveMode)
    action("mount-collection", ctx.state, { mounts = { { mountID = 10, name = "Horse" } } })
    action("mount", C_MountJournal.SummonByID, 10)
    action("dismount", Dismount)
    change("group", { group = { type = "party", partyGUID = "Party-1-1", player = { leader = true }, members = { { name = "Member", class = "PRIEST" } } } })
    action("place-raid-marker", PlaceRaidMarker, 1)
    action("clear-raid-marker", ClearRaidMarker, 1)
    action("summon", ctx.state, { summons = { party1 = true } })
    action("summon-end", ctx.state, { summons = false })
    action("role", UnitSetRole, "player", "TANK")
    action("role-poll", InitiateRolePoll)
    action("ready", DoReadyCheck)
    action("countdown", C_PartyInfo.DoCountdown, 5)
    change("disconnect", { group = { partyGUID = "Party-1-1", player = { leader = true }, members = { { name = "Member", connected = false, outOfRange = true, otherParty = true } } } })
    change("reconnect", { group = { partyGUID = "Party-1-1", player = { leader = true }, members = { { name = "Member" } } } })
    change("leave-inn", { rest = { resting = false, id = 2, name = "Normal", multiplier = 1 } })
    change("flight-master", { location = { mapID = 1411, taxiMapID = 1411, maps = { [1411] = { taxiNodes = {
        { nodeID = 5, state = 0 }, { nodeID = 6, state = 1, cost = 0, legSeconds = 2 } } } } } })
    action("flight", TakeTaxiNode, 2)
    action("landing", ctx.advance, 2)
    C_CombatText.SetActiveUnit("player")
    change("stats", { stats = { combatText = { unit = "player", kind = "HEAL", data = { "Scout", 12 } },
        mastery = 5, avoidance = GetAvoidance and 2, lifesteal = GetLifesteal and 3,
        attributes = { 4, 8 }, attackSpeed = { 2, 3 }, attackBothHands = { 5 },
        attackPower = { 8 }, damage = { 9 }, rangedDamage = { 10 }, rangedAttackPower = { 11 },
        resistance = { [2] = { 13 } }, defense = { 14 }, spellHaste = 15, rating = { 16 }, spellDamage = { 20 } } })
    change("travel", { instance = { loading = true } })
    change("zone", { location = { zone = "Elwynn Forest", subzone = "Goldshire", mapID = 1429, indoors = false },
        instance = { name = "Dungeon", type = "party", isDynamic = true, difficultyID = 1, instanceID = 5, groupSize = 3 } })
    change("resize-instance", { instance = { name = "Dungeon", type = "party", isDynamic = true,
        difficultyID = 1, instanceID = 5, groupSize = 4 } })
    change("flyout", { flyouts = { [12] = { slots = { { spellID = 78, isKnown = false } } } } })
    change("learn-flyout", { flyouts = { [12] = { slots = { { spellID = 78, isKnown = true } } } } })
    if C_PetBattles and C_PetBattles.GetActivePet then
        local pet = { health = 100, maxHealth = 100, xp = 20, level = 2, petType = 1, auras = {
            { auraID = 42, instanceID = 11, turnsRemaining = 2 }, { auraID = 42, instanceID = 12, turnsRemaining = 2 },
        } }
        local battle = { [1] = { active = 1, pet, {} }, [2] = { active = 1, {} } }
        action("pet-opening", ctx.state, { petBattle = battle })
        battle.openingDone = true
        action("pet-ready", ctx.state, { petBattle = battle })
        pet.health, pet.maxHealth, pet.xp, pet.level, pet.petType = 80, 120, 25, 3, 2
        pet.auras = { { auraID = 42, instanceID = 12, turnsRemaining = 1 }, { auraID = 42, instanceID = 13, turnsRemaining = 3 } }
        action("incoming-pet-battle-stats", ctx.state, { petBattle = battle })
        if interface == 16001 then
            for index, distribution in ipairs({ "PET_BATTLE_COMBAT_LOG", "PET_BATTLE_INFO" }) do
                action("incoming-pet-battle-chat", ctx.state, { incomingChat = { distribution = distribution,
                    text = "Pet battle update", lineID = 7900 + index } })
            end
        end
        battle[1].active, battle.playbackRound = 2, 1
        action("pet-round", ctx.state, { petBattle = battle })
        battle.over = true
        action("pet-finish", ctx.state, { petBattle = battle })
        action("pet-close", ctx.state, { petBattle = false })
    end
    if C_ChallengeMode and C_ChallengeMode.SlotKeystone then
        local c = C_ChallengeMode
        action("keystone-frame", ctx.state, { challenge = { frameOpen = true }, keystone = { mapID = 375, level = 8 } })
        action("slot-key", c.SlotKeystone)
        action("start-challenge", c.StartChallengeMode)
        action("challenge-death", ctx.state, { challenge = { active = { mapID = 375, level = 8, deaths = 1, timeLost = 5 } } })
        action("reset-challenge", c.Reset)
        action("challenge-retry", ctx.state, { challenge = { active = { mapID = 375, level = 8 } } })
        action("complete-challenge", ctx.state, { challenge = { completion = { mapChallengeModeID = 375, level = 8 } }, keystone = false })
    end
    if C_CovenantCallings then
        action("calling-board", ctx.state, { progression = { covenantID = 1,
            covenants = { { ID = 1, callingsUnlocked = true, callings = {} } },
            soulbinds = { [6] = { covenantID = 1, unlocked = true } } } })
        action("callings", C_CovenantCallings.RequestCallings)
        action("soulbind", C_Soulbinds.ActivateSoulbind, 6)
        action("subscription", ctx.state, { account = { subscriptionInterstitial = Enum.SubscriptionInterstitialType.MaxLevel } })
        change("anima-channel", { traits = { covenantSanctum = { renownCatchUp = false } },
            interaction = { type = Enum.PlayerInteractionType.AnimaDiversion,
                animaFrame = { textureKit = "NightFae", title = "Channel", mapID = 15 } } })
        action("catch-up", C_CovenantSanctumUI.RequestCatchUpState)
        action("close-channel", C_AnimaDiversion.CloseUI)
    end
    if C_Weather then
        action("rain", ctx.state, { weather = { type = Enum.WeatherType.Rain, intensity = 0.5 } })
        action("day-night", ctx.state, { dielCycle = not C_DateAndTime.IsDayTime() })
    end
    if C_Garrison and C_Garrison.IsAtGarrisonMissionNPC then
        local g = C_Garrison
        local board = { landingPageShown = true, atMissionNPC = true, missionNPCFollowerTypeID = 1,
            followers = { { followerID = "a", followerTypeID = 1 }, { followerID = "b", followerTypeID = 1 } },
            abilities = { [12] = { name = "Tracker", isTrait = true, icon = 7, description = "Trail" } },
            recruiter = { traits = { 12 }, candidates = { { followerID = "x", garrFollowerID = 8, name = "Scout",
                className = "Hunter", level = 90, quality = 2, textureKit = "GarrMission", followerTypeID = 1, abilities = { 12 } } } },
            currentTreeID = 40, sites = { [3] = {}, [2] = { plots = { { id = 1, size = 2 } },
                blueprints = { { buildingID = 11, size = 2, name = "Mill", rank = 1, buildTime = 1 } } } }, trees = {
                { treeID = 40, garrisonType = 3, talents = { { id = 41, researchDuration = 1 } } } },
            missions = {}, shipmentsReceived = 0, shipmentContainerID = 2,
            shipments = { { containerID = 2, shipmentCapacity = 3, duration = 3600 } } }
        action("mission-board", ctx.state, { garrison = board })
        board.missions[1] = { missionID = 7, followerTypeID = 1, isRandom = true, durationSeconds = 1 }
        board.shipmentsReceived = 1
        action("mission-offer", ctx.state, { garrison = board })
        action("follower-categories", g.RequestClassSpecCategoryInfo)
        action("dismiss-follower", g.RemoveFollower, "b")
        action("assign-mission", g.AddFollowerToMission, 7, "a")
        action("send-mission", g.StartMission, 7)
        action("recruits", g.GenerateRecruits, 0, 12)
        action("hire", g.RecruitFollower, 1)
        action("research", g.ResearchTalent, 41, 1)
        action("place-building", g.PlaceBuilding, 1, 11)
        action("board-tick", ctx.advance, 1)
        action("leave-board", g.CloseMissionNPC)
        action("shipments", g.RequestLandingPageShipmentInfo)
        action("shipment-crafter", g.RequestShipmentInfo)
        action("place-order", g.RequestShipmentCreation, 1)
        action("leave-garrison", ctx.state, { garrison = false })
    end
    if C_DelvesUI then
        action("delve-tier", ctx.state, { delves = { activeTier = { tier = 3 }, eligible = { player = true } } })
        action("delve-exit", ctx.state, { delves = false })
    end
    if C_TalkingHead and C_TalkingHead.GetCurrentLineInfo then
        change("dialogue", { talkingHead = { displayInfo = 9, text = "Halt", duration = 5, lineNumber = 1, numLines = 1 } })
        change("end-dialogue", { talkingHead = false })
    end
    if C_PlayerChoice and C_PlayerChoice.OnUIClosed then
        change("player-choice", { interaction = { type = Enum.PlayerInteractionType.PlayerChoice,
            choice = { choiceID = 5, options = { { id = 1, text = "Continue" } } } } })
        action("close-choice", C_PlayerChoice.OnUIClosed)
    end
    action("difficulty", SetDungeonDifficultyID, 2)
    do
        local field = { zone = "Elwynn Forest", subzone = "Goldshire", mapID = 1429, indoors = false,
            gliding = false, canGlide = false, forwardSpeed = 0 }
        if not C_PlayerInfo.GetGlidingInfo then change("grounded", { location = field }) end
        field.gliding, field.canGlide, field.forwardSpeed = true, true, 12
        change("glide", { location = field })
        field.gliding, field.canGlide, field.forwardSpeed = false, false, 0
        change("land", { location = field })
    end
    change("enter-building", { location = { wmoChunk = "Inn", farsightFocus = "Window", zone = "Elwynn Forest", subzone = "Goldshire", mapID = 1429, indoors = true } })
    change("explore", { location = { zone = "Elwynn Forest", subzone = "Goldshire", mapID = 1429, indoors = true,
        maps = { [1429] = { pois = { { areaPoiID = 11 } },
            explored = { { areaID = 8, left = 0, top = 0, right = 1, bottom = 1 } } } } } })
    change("meter-session", { encounters = { damageMeter = { currentID = 7, running = true, sessions = {
        { sessionID = 7, durationSeconds = 8, metrics = { [Enum.DamageMeterType.DamageDone] = { { sourceCreatureID = 4, totalAmount = 60 } } } },
    } } } })
    action("meter-reset", C_DamageMeter.ResetAllCombatSessions)
    change("engage", { encounters = { bosses = { { name = "Keeper", guid = "Creature-0-0-0-0-300-0000000001" } },
        lifecycle = { encounterID = 42, encounterName = "Keeper", difficultyID = 2, groupSize = 2 } } })
    change("victory", { encounters = { lifecycle = { encounterID = 42, encounterName = "Keeper", difficultyID = 2, groupSize = 2,
        success = 1, encounterUnitStatus = { { creatureID = 300, creatureName = "Keeper", remainingHealthPercent = 0 } } } } })
    change("promote", { group = { partyGUID = "Party-1-1", members = { { name = "Member", leader = true } } } })
    action("leave-party", C_PartyInfo.LeaveParty or LeaveParty)
    local invitation = { name = "Leader", guid = "Player-1-2", partyGUID = "Party-1-2", leader = true }
    change("party-invite", { invitation = invitation })
    change("cancel-invite", { invitation = false })
    change("party-invite", { invitation = invitation })
    action("accept-invite", AcceptGroup)
    change("incoming-ready", { group = { members = { invitation }, readyInitiator = invitation.name } })
    action("confirm-ready", C_PartyInfo.ConfirmReadyCheck, true)
    action("bar", ChangeActionBarPage, 2)
    change("spells", { known = { 78 }, actionbars = { [1] = { type = "spell", id = 78 } },
        cooldowns = { spells = { [78] = { start = 1, duration = 10 } } } })
    action("drag-action", PickupAction, 1)
    action("drop-action", PlaceAction, 1)
    C_ActionBar.EnableActionRangeCheck(1, true)
    change("action-unusable", { actionbars = { [1] = { type = "spell", id = 78, usable = false, inRange = false } } })
    C_ActionBar.EnableActionRangeCheck(1, false)
    change("charges", { cooldowns = { spells = { [78] = { charges = { current = 1, max = 2 } } } } })
    change("learn-spell", { spellbook = { tabs = { { spells = { { id = 100, introSlot = 65 }, { id = 75, autoRepeat = true }, { id = 92, groundTarget = true } } } } } })
    action("instant-cast", CastSpellByID, 100)
    action("reticle", CastSpellByID, 92)
    action("cancel-reticle", SpellStopTargeting)
    change("spell-usability", { spellbook = { tabs = { { spells = { { id = 100, disabled = true, icon = 42, rank = "Two", useCount = 3 }, { id = 75, autoRepeat = true } } } } } })
    change("auto-start", { active = { 75 } })
    change("auto-stop", { active = false })
    for _, kind in ipairs({ "cast", "channel", "empower" }) do
        local cast = { name = "Spell", spellID = 78, castID = "Cast-" .. kind, channel = kind ~= "cast", duration = 2 }
        if kind == "empower" then cast.empower = { stages = { 1, 1 } } end
        change(kind, { casting = { player = cast } })
        cast.duration = 3
        change(kind .. "-delay", { casting = { player = cast } })
        if not cast.channel then
            cast.notInterruptible = true
            change("shield-cast", { casting = { player = cast } })
            cast.notInterruptible = false
            change("unshield-cast", { casting = { player = cast } })
        end
        change(kind, { casting = {} })
    end
    for _, outcome in ipairs({ "succeeded", "interrupted", "failed", "failed_quiet" }) do
        change("cast", { casting = { player = { name = "Fireball", spellID = 133, castID = "Cast-" .. outcome } } })
        change(outcome, { castResult = { unit = "player", outcome = outcome,
            interruptedBy = outcome == "interrupted" and "Creature-1" or nil } })
    end
    change("talents", { talents = { involuntaryReset = "player", involuntarySpecChange = "pet", failedLearn = "talent",
        unspent = 1, tabs = { { name = "Arms", talents = { { name = "Talent", rank = 1 } } },
            { name = "Fury", talents = { { name = "Second", rank = 0 } } } } } })
    if SetPreviewPrimaryTalentTree then
        action("preview-tree", SetPreviewPrimaryTalentTree, 2, 1)
        action("preview-player", AddPreviewTalentPoints, 2, 1, 1, false, 1)
        local tabs = { { role = "DAMAGER", talents = { { rank = 1 } } },
                       { role = "TANK", talents = { { rank = 0 } } } }
        change("role-baseline", { talents = { tabs = tabs } })
        tabs[2].talents[1].rank = 2
        change("talent-role", { talents = { tabs = tabs } })
    end
    action("talent-groups", ctx.state, { numSpecGroups = 2 })
    action("talent-group", C_SpecializationInfo.SetActiveSpecGroup, 2)
    change("skills", { skills = { { name = "Cooking", rank = 10, max = 75 } } })
    change("reputation", { reputation = { factions = { { id = 11, name = "City", standingID = 4, value = 50 } } } })
    change("standing", { reputation = { factions = { { id = 11, name = "City", standingID = 4, value = 60 } } } })
    do
        local criterion = { criteriaID = 3, criteriaString = "Explore", quantity = 0 }
        local a = { available = true, [7] = { name = "Explore", criteria = { criterion } } }
        change("achievements", { achievements = a })
        if SetAchievementSearchString then action("achievement-search", SetAchievementSearchString, "explore") end
        if AddTrackedAchievement then
            action("track-achievement", AddTrackedAchievement, 7)
            a.tracked = { 7 }
        else
            action("tracked-list", ctx.state, { contentTracking = { tracked = { [Enum.ContentTrackingType.Achievement] = { [6] = true } } } })
            action("track-achievement", C_ContentTracking.StartTracking, Enum.ContentTrackingType.Achievement, 7)
        end
        criterion.completed, criterion.quantity = true, 1
        change("criterion", { achievements = a })
        a[7].completed = true
        change("earn-achievement", { achievements = a })
    end
    change("quests", { quests = { { id = 7, title = "Quest", objectives = {} } } })
    if AddQuestWatch then
        AddQuestWatch(1)
        RemoveQuestWatch(1)
    else
        C_QuestLog.AddQuestWatch(7)
        C_QuestLog.RemoveQuestWatch(7)
    end
    ctx.advance(0)
    collect("watch", ctx.ns)
    change("quest-progress", { quests = { { id = 7, title = "Quest", isAutoComplete = true, waypoint = { mapID = 84, x = .2, y = .3 },
        objectives = { { text = "Gather", done = true } } } } })
    change("questgiver", { player = { webTicket = false, level = 9, xp = 95, xpMax = 100 },
        questgiver = { active = { { id = 7, title = "Quest", rewardXP = 25, rewardMoney = 10, rewards = { 118 } } } } })
    action("web-ticket", GetWebTicket)
    SelectActiveQuest(1)
    CompleteQuest()
    GetQuestReward()
    ctx.advance(0)
    collect("turn-in", ctx.ns)
    change("available", { questgiver = { available = { { id = 8, title = "Follow-up" } } } })
    action("offer", SelectAvailableQuest, 1)
    action("accept", AcceptQuest)
    if C_QuestLog and C_QuestLog.AbandonQuest then
        C_QuestLog.SetSelectedQuest(8)
        C_QuestLog.SetAbandonQuest()
        action("abandon", C_QuestLog.AbandonQuest)
    else
        SelectQuestLogEntry(1)
        SetAbandonQuest()
        action("abandon", AbandonQuest)
    end
    change("shared-quest", { quests = { sharedQuest = { id = 413, title = "Shared Errand", name = "Guide" } } })
    action("read", ctx.state, { itemText = { pages = { "First", "Second" }, translationDelay = .1 } })
    action("translated", ctx.advance, .1)
    action("next-page", ItemTextNextPage)
    assert(ItemTextGetText() == "Second")
    action("close-book", CloseItemText)
    change("merchant", { money = 0, bags = { [0] = { size = 8, slots = { { id = 2589, sellPrice = 5 } } } },
        merchant = { canRepair = true, items = { { id = 118, price = 10 } } } })
    action("purchase", BuyMerchantItem, 1)
    action("sell", C_Container.UseContainerItem, 0, 1)
    change("repair-funds", { money = 100, equipment = { [1] = { id = 12640, itemLevel = 48, durability = 0, maxDurability = 20, repairCost = 1 } } })
    action("repair", RepairAllItems)
    action("close-merchant", CloseMerchant)
    change("gossip", { gossip = { options = { { name = "Train" } } } })
    change("confirm-gossip", { gossip = { options = { { name = "Train" } }, confirmation = { id = 1, text = "Train?", cost = 5 } } })
    change("cancel-gossip", { gossip = { options = { { name = "Train" } } } })
    change("gossip", { gossip = {} })
    action("money-notice", LootMoneyNotify, 50, true)
    change("loot", { loot = { { id = 2592, count = 3, name = "Cloth", bindConfirm = true } } })
    action("loot-slot", LootSlot, 1)
    action("confirm-loot", ConfirmLootSlot, 1)
    action("close-loot", CloseLoot)
    local master = { handle = 55, { id = 2589, count = 1, candidates = { { name = "Lee", class = "Mage", className = "MAGE" } } } }
    change("master-loot", { loot = master })
    action("open-master-loot", LootSlot, 1)
    master[1].count, master[1].candidates[1].name = 2, "Pat"
    change("update-master-loot", { loot = master })
    action("close-loot", CloseLoot)
    change("incoming-loot", { lootNotifications = {
        itemAvailable = { itemTooltip = "Cloth", lootHandle = 42 },
        rollWon = { itemLink = "item:2589", rollQuantity = 2, rollType = 1, roll = 84, upgraded = false },
        historyAutoShow = ctx.client == "era" and { rollID = 61, isMasterLoot = true } or nil,
    } })
    action("loot-threshold", SetLootThreshold, 3)
    change("roll", { lootRolls = { { item = 2589, timeLeft = 5000, confirmReason = "bind", lootHandle = 42 } } })
    action("roll-need", RollOnLoot, 1, 1)
    action("confirm-roll", ConfirmLootRoll, 1, 1)
    change("incoming-item", { itemNotifications = { enchanted = { successful = true, enchantedItem = { equipmentSlot = 16 } } } })
    change("roll-batch-ended", { lootRolls = {} })
    if interface == 11509 then
        local row = { rollID = 9, players = { { name = "Roller" } } }
        action("history", ctx.state, { lootHistory = { row } })
        row.players[1].roll, row.isDone = 72, true
        action("resolve-roll", ctx.state, { lootHistory = { row } })
    else
        local drop = { lootListKey = 3, rollInfos = { { roll = 12 } } }
        local patch = { lootHistory = { encounters = { [7] = { drop } },
            encounterInfos = { { encounterID = 7, encounterName = "Keeper", startTime = 0, duration = 60 } } } }
        action("history", ctx.state, patch)
        drop.rollInfos[1].roll = 72
        action("resolve-roll", ctx.state, patch)
        action("history-select", ctx.state, { lootHistoryEncounter = 7 })
        action("clear-history", ctx.state, { lootHistory = false })
    end
    action("incoming-bonus-enabled", ctx.state, { bonusRoll = { active = true } })
    action("incoming-bonus-disabled", ctx.state, { bonusRoll = { active = false } })
    action("incoming-bonus-failure", ctx.state, { bonusRoll = { failed = true } })
    action("incoming-loot", ctx.state, { bonusRoll = { started = true, result = {
        typeIdentifier = "item", itemLink = "item:2589", quantity = 1, specID = 71, sex = 2,
        personalLootToast = false, isSecondaryResult = true, corrupted = false } } })
    -- Explicit offline service fixture only. Do not infer live availability.
    do
        local h = C_Housing
        action("incoming-item", ctx.state, { housing = { enabled = true,
            owned = { { houseGUID = "H", neighborhoodGUID = "N", plotID = 1 } },
            favor = { H = { houseLevel = 2, houseFavor = 45 } },
            acquiredItem = { itemType = Enum.HousingItemToastType.Decor, itemName = "Chair" } } })
        action("housing-list", h.GetPlayerOwnedHouses)
        action("housing-track", h.SetTrackedHouseGuid, "H")
        action("housing-favor", h.GetCurrentHouseLevelFavor, h.GetTrackedHouseGuid())
        action("housing-enter", h.VisitHouse, "N", "H", 1)
        action("housing-edit", C_HouseEditor.EnterHouseEditor)
        action("housing-leave", h.ReturnAfterVisitingHouse)
        local snapshot = { enabled = true, inside = true, houseGUID = "H",
            editorReady = false, catalog = { categories = {}, subcategories = {} } }
        action("incoming-housing-catalog", ctx.state, { housing = snapshot })
        snapshot.market, snapshot.editorReady = true, true
        snapshot.catalog.categories[4] = { name = "Lighting" }
        snapshot.catalog.subcategories[6] = { name = "Lamps", parentCategoryID = 4 }
        action("incoming-housing-catalog-update", ctx.state, { housing = snapshot })
        action("incoming-housing-reset", ctx.state, { housing = false })
    end
    do
        local h, n, i = C_Housing, C_HousingNeighborhood, C_NeighborhoodInitiative
        local district = { neighborhoodGUID = "N", neighborhoodName = "Glen", ownerGUID = "P",
            plots = { { plotID = 5, plotName = "Hill", ownerType = 0, houseGUID = "H" } },
            roster = { { playerGUID = "P", residentType = 2 }, { playerGUID = "Q", residentType = 0 } } }
        action("incoming-housing-services-fixture", ctx.state, { housing = { enabled = true, expansion = true,
            playerGUID = "P", playerName = "Example", neighborhoodGUID = "N", neighborhoods = { district },
            characters = { { playerGUID = "P", playerName = "Example" } },
            others = { Friend = { { houseGUID = "G", neighborhoodGUID = "N", plotID = 2 } } },
            friends = { { name = "Friend", neighborhoods = { district } } },
            invitation = { neighborhoodGUID = "M" }, rewards = { [2] = { { asset = 12 } } },
            initiative = { enabled = true, active = "N", level = 20, requiredLevel = 15,
                neighborhoods = { N = { title = "Build", tasks = { { ID = 3, taskName = "Gather" } } } },
                logs = { N = { taskActivity = { { taskID = 3 } } } } },
            guildSizeValid = true, charter = { neighborhoodGUID = "C" } } })
        action("housing-request-others", h.GetOthersOwnedHouses, "Friend")
        action("housing-request-characters", h.RequestPlayerCharacterList)
        action("housing-request-level-rewards", h.GetHouseLevelRewardsForLevel, 2)
        action("housing-finder-request-list", h.HouseFinderRequestNeighborhoods)
        action("housing-finder-request-data", h.RequestHouseFinderNeighborhoodData, "N", "Glen")
        action("housing-finder-search-friend", h.SearchBNetFriendNeighborhoods, "Friend")
        action("housing-finder-decline", h.HouseFinderDeclineNeighborhoodInvitation)
        action("housing-finder-reserve", h.HouseFinderRequestReservationAndPort, "N", 5)
        action("housing-purchase-plot", n.TryPurchasePlot)
        action("housing-cornerstone-close", n.OnCornerstoneClosed)
        action("housing-current-info", h.RequestCurrentHouseInfo)
        action("housing-save-settings", h.SaveHouseSettings, "P", 7)
        action("housing-neighborhood-request-info", n.RequestNeighborhoodInfo)
        action("housing-neighborhood-invite", n.InvitePlayerToNeighborhood, "Friend")
        action("housing-neighborhood-request-invites", n.RequestPendingNeighborhoodInvites)
        action("housing-neighborhood-cancel-invite", n.CancelInviteToNeighborhood, "Friend")
        action("housing-neighborhood-promote", n.PromoteToManager, "Q")
        action("housing-neighborhood-request-roster", n.RequestNeighborhoodRoster)
        action("housing-neighborhood-rename", h.TryRenameNeighborhood, "Vale")
        if h.HouseFinderIgnoreNeighborhood then action("housing-finder-ignore", h.HouseFinderIgnoreNeighborhood, "N") end
        action("housing-initiative-request-info", i.RequestNeighborhoodInitiativeInfo)
        action("housing-initiative-request-log", i.RequestInitiativeActivityLog)
        action("housing-initiative-track", i.AddTrackedInitiativeTask, 3)
        action("housing-neighborhood-validate-name", h.ValidateNeighborhoodName, "Garden")
        action("housing-neighborhood-validate-size", h.ValidateCreateGuildNeighborhoodSize)
        action("housing-charter-create", h.CreateNeighborhoodCharter, "Garden")
        action("housing-charter-request-signature", h.OnRequestSignatureClicked)
        action("housing-charter-confirm", h.OnCharterConfirmationAccepted)
        action("housing-charter-confirmation-close", h.OnCharterConfirmationClosed)
        action("housing-charter-creation-close", h.OnCreateCharterNeighborhoodClosed)
        action("housing-guild-neighborhood-creation-close", h.OnCreateGuildNeighborhoodClosed)
        action("incoming-housing-charter-signature-fixture", ctx.state, { housing = { enabled = true, playerGUID = "Q", playerName = "Friend",
            charter = { neighborhoodGUID = "C", neighborhoodName = "Garden", ownerGUID = "P", requiredSignatures = 1 } } })
        action("housing-charter-sign", h.OnSignCharterClicked, "P")
        action("incoming-housing-services-reset", ctx.state, { housing = false })
    end
    do
        local editor, mode = C_HouseEditor, Enum.HouseEditorMode
        local decor, basic, expert = C_HousingDecor, C_HousingBasicMode, C_HousingExpertMode
        local catalog, customize, inspect = C_HousingCatalog, C_HousingCustomizeMode, C_HousingInspectMode
        local variant = { recordID = 9, entryType = Enum.HousingCatalogEntryType.Decor, variantIdentifier = 0 }
        action("incoming-decor-setup", ctx.state, { housing = { enabled = true, inside = true, houseGUID = "H",
            editorMode = mode.BasicDecor, gridVisible = false, freePlace = false, gridSnap = true, previewState = false,
            catalog = { entries = { { recordID = 9, name = "Lamp", totalNumStored = 2, canCustomize = true,
                dyeSlots = { { ID = 1 } } } }, previewCart = { P = { productID = 99 } } },
            decor = { P = { decorID = 9, preview = true } },
        } })
        action("decor-grid-visibility", basic.SetGridVisible, true)
        action("decor-grid-snap", basic.SetGridSnapEnabled, false)
        action("decor-free-placement", basic.SetFreePlaceEnabled, true)
        action("decor-preview-enter", decor.EnterPreviewState)
        action("decor-preview-exit", decor.ExitPreviewState)
        action("decor-preview-delete", catalog.DeletePreviewCartDecor, "P")
        action("decor-pick-from-storage", basic.StartPlacingNewDecor, variant)
        action("decor-place", basic.FinishPlacingNewDecor)
        local guid = decor.GetAllPlacedDecor()[1].decorGUID
        action("decor-expert-mode", editor.ActivateHouseEditorMode, mode.ExpertDecor)
        action("decor-precision-submode", expert.SetPrecisionSubmode, Enum.HousingPrecisionSubmode.Rotate)
        action("decor-customize-mode", editor.ActivateHouseEditorMode, mode.Customize)
        action("decor-select-for-dye", decor.SetPlacedDecorEntrySelected, guid, true)
        action("decor-preview-dye", customize.ApplyDyeToSelectedDecor, 1, 14)
        action("decor-commit-dye", customize.CommitDyesForSelectedDecor)
        action("decor-basic-mode", editor.ActivateHouseEditorMode, mode.BasicDecor)
        action("decor-return-to-storage", decor.RemovePlacedDecorEntry, guid)
        action("decor-destroy-from-storage", catalog.DestroyEntry, variant, false)
        action("decor-inspect-enter", inspect.EnterInspectMode)
        action("decor-inspect-exit", inspect.ExitInspectMode)

        local exterior, door = C_HouseExterior, Enum.HousingFixtureType.Door
        local detach = Enum.HousingFixtureDecorAction.Detach
        action("incoming-decor-exterior-setup", ctx.state, { housing = { enabled = true, inside = true, onPlot = true,
            editorMode = mode.ExteriorCustomization, exterior = { selectedPoint = 19, hoveredFixtureGUID = "F",
                points = { [19] = { selectedFixtureID = 7, fixtureOptions = { { fixtureID = 7 }, { fixtureID = 8 } } } },
                core = { [door] = { selectedStyleFixtureID = 11, styleOptions = { { fixtureID = 11 }, { fixtureID = 12 } } } },
            },
        } })
        action("decor-fixture-select", exterior.SelectFixtureOption, 8, detach)
        action("decor-core-fixture-select", exterior.SelectCoreFixtureOption, 12, detach)
        action("decor-exterior-hide", exterior.SetExteriorDecorHidden, true)
        action("decor-fixture-clear-selection", exterior.CancelActiveExteriorEditing)
        action("incoming-decor-reset", ctx.state, { housing = false })
    end
    if C_Housing and C_HouseEditor and C_HousingLayout then
        local editor, layout = C_HouseEditor, C_HousingLayout
        local modes, results = Enum.HouseEditorMode, Enum.HousingResult
        local house = {
            enabled = true, inside = true, houseGUID = "H",
            modeFailures = { [modes.Layout] = results.PermissionDenied },
            layout = { baseRoomGUID = "Base", viewedFloor = 0, selectedRoomGUID = "Side",
                rooms = {
                    Base = { roomID = 1, floor = 0, components = { [3] = {} } },
                    Side = { roomID = 2, floor = 1, components = { [1] = {} } },
                } },
        }
        action("incoming-housing-layout", ctx.state, { housing = house })
        action("housing-layout-editor-enter", editor.EnterHouseEditor)
        action("housing-layout-mode-failure", editor.ActivateHouseEditorMode, modes.Layout)

        house.modeFailures, house.editorMode = nil, modes.BasicDecor
        action("incoming-housing-layout-ready", ctx.state, { housing = house })
        action("housing-layout-mode", editor.ActivateHouseEditorMode, modes.Layout)
        action("housing-layout-viewed-floor", layout.SetViewedFloor, 1)
        action("housing-layout-drag", layout.StartDrag)
        action("housing-layout-invalid-move", layout.MoveDraggedRoom, 1, "Base", 4)
        action("housing-layout-move", layout.MoveDraggedRoom, 1, "Base", 3)
        action("housing-layout-remove-room", layout.RemoveRoom, "Side")
        action("housing-layout-floorplan", layout.SelectFloorplan, 7)

        house.editorMode, house.layout.selectedRoomGUID = modes.Layout, nil
        house.layout.selectedDoor = { roomGUID = "Base", componentID = 3 }
        action("incoming-housing-door-selection", ctx.state, { housing = house })
        action("housing-layout-deselect-door", layout.DeselectRoomOrDoor)
        action("housing-layout-editor-leave", editor.LeaveHouseEditor)
        if C_HousingInspectMode then
            action("housing-inspect-enter", C_HousingInspectMode.EnterInspectMode)
            action("housing-inspect-exit", C_HousingInspectMode.ExitInspectMode)
        end

        local blueprint = C_HousingBlueprint
        if blueprint then
            local kinds = Enum.HousingBlueprintType
            house.editorMode, house.layout.selectedDoor = nil, nil
            house.blueprints = { availability = results.PermissionDenied }
            action("incoming-blueprint-collection-failure", ctx.state, { housing = house })
            action("housing-blueprint-collection-failure", blueprint.RequestBlueprintCollection)
            house.blueprints = {
                groups = { { name = "Blueprints", entries = {
                    { blueprintID = 9, name = "Hall", blueprintType = kinds.Room, shareCode = "room", roomID = 8 },
                    { blueprintID = 10, name = "Home", blueprintType = kinds.Interior, shareCode = "home" },
                } } },
                contents = {
                    room = { contentGroups = {}, blockingRequirementFlags = 0 },
                    home = { contentGroups = {}, blockingRequirementFlags = 0, layout = house.layout },
                },
                nextExport = { blueprintID = 11, shareCode = "base" },
            }
            action("incoming-blueprints", ctx.state, { housing = house })
            action("housing-blueprint-collection", blueprint.RequestBlueprintCollection)
            action("housing-blueprint-missing-contents", blueprint.RequestBlueprintContentsForContext, "missing", "H")
            action("housing-blueprint-contents", blueprint.RequestBlueprintContentsForContext, "room", "H")
            action("housing-blueprint-rename-failure", blueprint.RenameBlueprint, 99, "Study")
            action("housing-blueprint-rename", blueprint.RenameBlueprint, 9, "Study")
            action("housing-blueprint-delete-failure", blueprint.DeleteBlueprint, 99)
            action("housing-blueprint-export-failure", blueprint.ExportRoomBlueprint, "Base", "Missing")
            action("housing-blueprint-export", blueprint.ExportRoomBlueprint, "Base", "Base")
            action("housing-blueprint-import-failure", blueprint.StartImportRoomBlueprint, "missing")
            action("housing-blueprint-import-room", blueprint.StartImportRoomBlueprint, "room")
            action("housing-blueprint-import-interior", blueprint.ImportBlueprint, "home")
            action("housing-blueprint-delete", blueprint.DeleteBlueprint, 9)
        end
        action("incoming-housing-layout-fixture-end", ctx.state, { housing = false })
    end
    change("currency", { currencies = { list = { { id = 1, name = "Token", count = 5 } } } })
    if C_CurrencyInfo.RequestCurrencyDataForAccountCharacters then
        action("account-currency", C_CurrencyInfo.RequestCurrencyDataForAccountCharacters)
    elseif ctx.client == "era" then
        action("incoming-account-currency", ctx.state, { incomingAccountCurrency = true })
    end
    change("mail", { mail = { open = true, { sender = "Sender", subject = "Mail", money = 50 } } })
    action("take-money", TakeInboxMoney, 1)
    action("draft-money", SetSendMailMoney, 5)
    action("clear-draft", ClearSendMail)
    action("draft-cod", SetSendMailCOD, 5)
    action("clear-cod", ClearSendMail)
    action("invalid-mail", SendMail, "", "Subject", "Body")
    change("mail-parcel", { mail = { open = true, draft = { price = 30 } }, bags = { [0] = { size = 8, slots = {
        { id = 2589, purchase = { refundSeconds = 100, money = 45 } },
        { id = 991001, equipLoc = "INVTYPE_CHEST", bindType = Enum.ItemBind.OnEquip },
        { id = 991003, equipLoc = "INVTYPE_CHEST", purchase = { money = 5, refundSeconds = 60 } },
        { id = 991004, equipLoc = "INVTYPE_CHEST", bound = true, tradeable = true },
        { id = 991005, bindType = Enum.ItemBind.ToBnetAccountUntilEquipped },
    } } } })
    action("mail-compose", SetSendMailShowing, true)
    action("mail-pickup", C_Container.PickupContainerItem, 0, 1)
    action("mail-attach", ClickSendMailItemButton, 1)
    action("mail-confirm", RespondMailLockSendItem, 1, true)
    action("mail-send", SendMail, "Recipient", "Subject", "Body")
    if C_Mail and C_Mail.SetOpeningAll then action("mail-open-all", C_Mail.SetOpeningAll, true) end
    action("close-mail", CloseMail)
    if C_TooltipComparison and C_TooltipComparison.CompareItem then
        GameTooltip:SetBagItem(0, 2)
        action("compare-item", GameTooltip_ShowCompareItem, GameTooltip, UIParent)
        GameTooltip:Hide()
    end
    action("bind-equipment", C_Item.EquipItemByName, 991001, 5)
    action("decline-bind", CancelPendingEquip, 5)
    action("equip-refundable", C_Item.EquipItemByName, 991003, 5)
    action("decline-refund-loss", CancelPendingEquip, 5)
    action("equip-tradeable", C_Item.EquipItemByName, 991004, 5)
    action("decline-trade-loss", CancelPendingEquip, 5)
    if ClearPendingBindConversionItem then
        action("incoming-bind-conversion", ctx.state, { bindConversion = { bagID = 0, slotIndex = 5 } })
        action("decline-bind-conversion", ClearPendingBindConversionItem)
    end
    change("incoming-bag-overflow", { itemNotifications = { overflow = true } })
    local guild = { name = "Guild" }
    if C_GuildBank.IsGuildBankEnabled() then
        guild.bank = { money = 100, canWithdraw = true, withdrawLimit = 10, canEditTabInfo = true,
            tabs = { { name = "Supplies", canUpdateText = true } } }
    end
    change("guild", { guild = guild })
    action("click", ctx.click, CreateFrame("Button", nil, UIParent), "LeftButton")
    action("track", ctx.state, { tracking = { { name = "Herbs", active = true } } })
    action("stun", ctx.state, { lossOfControl = { { spellID = 853, locType = "STUN", duration = 4 } } })
    action("stun-end", ctx.state, { lossOfControl = false })
    action("proc", ctx.state, { overlays = { { spellID = 78, overlayFileDataID = 132345,
        locationType = 1, scale = 1, r = 1, g = 1, b = 1 } } })
    action("proc-end", ctx.state, { overlays = false })
    action("restrict", ctx.state, { restrictions = { [1] = true } })
    action("unrestrict", ctx.state, { restrictions = false })
    action("zoom", Minimap.SetZoom, Minimap, (Minimap:GetZoom() + 1) % Minimap:GetZoomLevels())
    local bank = { open = true, slotCosts = { 1 } }
    if C_Bank and C_Bank.PurchaseBankTab then
        bank[0] = { canPurchase = true, offers = { { tabCost = 1, tab = { ID = 6, name = "Supplies" }, size = 8 } } }
        bank[Enum.BankType.Account] = { money = 5 }
    end
    action("open-personal-bank", ctx.state, { bank = bank })
    if PurchaseSlot then action("bank-slot", PurchaseSlot) end
    change("bank-contents", { bags = { [0] = { size = 8 }, [-1] = { slots = { [2] = 2589 } } } })
    action("pickup-bank", C_Container.PickupContainerItem, -1, 2)
    action("withdraw-bank", C_Container.PickupContainerItem, 0, 1)
    if C_Bank and C_Bank.PurchaseBankTab then
        action("buy-tab", C_Bank.PurchaseBankTab, 0)
        action("rename-tab", C_Bank.UpdateBankTabSettings, 0, 6, "Food", "57", 3)
        action("account-withdrawal", C_Bank.WithdrawMoney, Enum.BankType.Account, 1)
    end
    action("close-personal-bank", ctx.state, { bank = { open = false } })
    change("bank", { interaction = { type = Enum.PlayerInteractionType.GuildBanker } })
    if C_GuildBank.IsGuildBankEnabled() then
        action("query-bank", QueryGuildBankTab, 1)
        action("guild-tab-name", SetGuildBankTabInfo, 1, "Food", 134400)
        action("guild-tab-note", SetGuildBankText, 1, "Supplies")
        action("guild-tab-read", QueryGuildBankText, 1)
        action("guild-tab-log", QueryGuildBankLog, 1)
        action("guild-withdraw", WithdrawGuildBankMoney, 5)
    end
    action("close-bank", CloseGuildBankFrame)
    action("save-set", C_EquipmentSet.CreateEquipmentSet, "Travel", 132345)
    action("equip-set", C_EquipmentSet.UseEquipmentSet, C_EquipmentSet.GetEquipmentSetID("Travel"))
    change("friends", { social = { friends = { { name = "Friend", connected = true } } } })
    local account = { quickJoinEnabled = true, quickJoinSupported = true, groups = {
        { groupGUID = "Party-1-1", canJoin = true, queues = { { clientID = 1 } } },
    }, connected = true, self = { bnetAccountID = 10 },
        bnet = { { bnetAccountID = 42, accountName = "Scout" } }, invites = {} }
    change("account-friends", { social = account })
    action("ignore", C_FriendList.AddIgnore, "Stranger")
    account.bnet[1].online = true
    change("account-online", { social = account })
    account.bnet[1].online = false
    change("account-offline", { social = account })
    account.self.customMessage = "Online"
    account.blockLimitReached = "RID"
    change("incoming-broadcast-loaded", { social = account })
    action("block-at-capacity", BNSetBlocked, 42, true)
    account.blockLimitReached = nil
    account.invites[1] = { inviteID = 7, bnetAccountID = 33 }
    change("account-request", { social = account })
    action("status-message", C_BattleNet.SetCustomMessage, "Ready")
    action("favorite-friend", BNSetFriendFavoriteFlag, 42, true)
    action("decline-friend", BNDeclineFriendInvite, 7)
    action("use-party-class-colors", SetChatColorNameByClass, "PARTY", true)
    change("channels", { channels = { { name = "General", memberList = "Scout" }, { name = "Club", clubId = 7, streamId = 9 } } })
    action("channel-list", ListChannelByName, "General")
    change("channel-roster", { channels = {
        { name = "General", memberList = "Scout", leavePrevented = interface == 16001 or nil, roster = { { name = "Scout" } }, count = 7, moderator = true },
        { name = "Club", clubId = 7, streamId = 9 }, passwordRequests = { "Private" } } })
    do
        local channel = { channelID = 71, channelType = 2, isActive = true, members = { { memberID = 7 } } }
        local state = { voice = { enabled = true, loggedIn = true, transcriptionAllowed = true, speakForMeAllowed = true, channels = { channel } } }
        action("voice", ctx.state, state)
        state.voice.speakForMeAllowed = false
        action("incoming-speech-disabled", ctx.state, state)
        local member = channel.members[1]
        channel.name, member.isActive = "Party", true
        state.voice.voices = { { voiceID = 5, name = "Local" } }
        state.voice.pttPressed, state.voice.silenced = true, true
        state.voice.speakForMeAllowed, state.voice.speakForMe = true, true
        channel.pushToTalkSetting = "A"
        action("incoming-voice-channel-refresh", ctx.state, state)
        channel.isMuted, channel.volume = true, 40
        member.guid, member.isMutedForAll, member.isMutedForMe = "Player-1-4", true, true
        member.isSilenced, member.volume = true, 50
        action("voice-controls", ctx.state, state)
        channel.isTransmitting = true
        channel.members[1].isSpeaking, channel.members[1].energy = true, .75
        action("voice-speak", ctx.state, state)
        channel.isTransmitting, channel.members = false, {}
        action("voice-stop", ctx.state, state)
        action("voice-mode", C_VoiceChat.SetCommunicationMode, 1)
        action("transcribe", C_VoiceChat.ActivateChannelTranscription, 71)
        action("request-speech-playback", C_VoiceChat.SpeakText, 5, "Ready", 0, 80)
        action("incoming-speech-start", ctx.state, { voicePlayback = { utteranceID = 1, playing = true } })
        action("incoming-speech-failure", ctx.state, { voicePlayback = { utteranceID = 1, failure = 13 } })
        action("leave-voice", C_VoiceChat.LeaveChannel, 71)
    end
    -- Explicit incoming messages exercise local routing and line lookup. No send loopback.
    local lineID = 0
    local function receive(distribution, sender, text)
        lineID = lineID + 1
        action("incoming-chat", ctx.state, { incomingChat = { distribution = distribution, text = text or "Ready",
            displayTime = sender.displayTime, playerName = sender.playerName, enableBossEmoteWarningSound = sender.sound,
            confirmNumber = distribution == "WHISPER_INFORM" and 3 or nil,
            lineID = lineID, name = sender.name, guid = sender.guid, bnSenderID = sender.bnSenderID,
            channel = distribution:match("^CHANNEL") and "General" or distribution == "COMMUNITIES_CHANNEL" and "Club" or nil } })
    end
    local member = { name = "Scout", guid = "Player-1-4" }
    action("incoming-chat", ctx.state, { incomingChat = { distribution = "QUEST_BOSS_EMOTE", text = "Look out, %s!",
        displayTime = 5, playerName = "Scout", enableBossEmoteWarningSound = false } })
    action("incoming-chat", ctx.state, { incomingChat = { distribution = "CLEAR_BOSS_EMOTES" } })
    receive("CHANNEL_JOIN", member, "")
    receive("CHANNEL_NOTICE", {}, "YOU_JOINED")
    receive("CHANNEL_NOTICE_USER", member, "MODERATOR")
    receive("CHANNEL_LEAVE", member, "")
    for _, kind in ipairs({ "SAY", "YELL", "EMOTE", "WHISPER", "CHANNEL", "COMMUNITIES_CHANNEL", "GUILD", "GUILD_ACHIEVEMENT", "OFFICER", "TEXT_EMOTE", "WHISPER_INFORM", "AFK", "DND" }) do
        receive(kind, member)
    end
    for kind in ("OPENING LOOT MONEY CURRENCY SKILL TRADESKILLS COMBAT_HONOR_GAIN COMBAT_FACTION_CHANGE COMBAT_XP_GAIN COMBAT_MISC_INFO BG_SYSTEM_ALLIANCE BG_SYSTEM_HORDE BG_SYSTEM_NEUTRAL"):gmatch("%S+") do
        receive(kind, {})
    end
    for kind in ("MONSTER_YELL MONSTER_SAY MONSTER_EMOTE MONSTER_PARTY MONSTER_WHISPER RAID_BOSS_EMOTE RAID_BOSS_WHISPER"):gmatch("%S+") do
        local boss = kind:match("^RAID_BOSS_")
        receive(kind, { name = "Keeper", guid = guard, displayTime = boss and 4, playerName = boss and "Scout", sound = boss and true })
    end
    for _, kind in ipairs({ "BN_WHISPER", "BN_WHISPER_INFORM", "BN", "BN_INLINE_TOAST_ALERT", "BN_INLINE_TOAST_BROADCAST" }) do
        receive(kind, { name = "Friend", bnSenderID = 81 })
    end
    for kind in ("FILTERED IGNORED PET_INFO RESTRICTED TARGETICONS"):gmatch("%S+") do receive(kind, {}) end
    receive("ACHIEVEMENT", member)
    receive("VOICE_TEXT", member)
    receive("BN_INLINE_TOAST_BROADCAST_INFORM", { name = "Friend", bnSenderID = 81 })
    receive("BN_WHISPER_PLAYER_OFFLINE", { name = "Friend", bnSenderID = 81 })
    if C_Ping.IsPingSystemEnabled() then receive("PING", member) end
    if interface == 16001 then
        receive("GUILD_ITEM_LOOTED", {})
        action("leave-required-channel", LeaveChannelByName, "General")
    end
    for _, group in ipairs({ { "party", 1 }, { "raid", 1 }, { "party", 2 } }) do
        change("chat-roster", { group = { type = group[1], category = group[2], members = { invitation, member } } })
        receive("GROUP", member)
        receive("GROUP", invitation)
        if group[1] == "raid" then receive("RAID_WARNING", invitation) end
    end
    action("incoming-addon", ctx.state, { incomingAddon = { prefix = "CTEventProbe", text = "Ready",
        distribution = "WHISPER", senderID = 81 } })
    action("incoming-addon", ctx.state, { incomingAddon = { prefix = "CTEventProbe", text = "Ready",
        distribution = "INSTANCE_CHAT", sender = member.name } })
    action("incoming-addon", ctx.state, { incomingAddon = { prefix = "CTEventProbe", text = "Ready",
        distribution = "INSTANCE_CHAT", sender = member.name, logged = true } })
    change("bindings", { bindings = { list = { { command = "ACTIONBUTTON1", key1 = "1" } } } })
    change("macros", { macros = { { name = "Greeting", body = "/wave" } } })
    local ready = interface == 16001 and { shown = true, info = {
        roles = { { role = "HEALER", totalRole = 1, totalAccepted = 0, totalDeclined = 0 } },
        numPlayersAccepted = 0, numPlayersDeclined = 0, totalNumPlayers = 1,
    } } or nil
    if AcceptArenaTeam then
        change("incoming-arena", { pvp = { arenaSeasonUsesTeams = true,
            arenaTeamInvite = { inviter = "Scout", teamName = "Pair" } } })
    end
    change("arena", { pvp = { timerMS = 5000, honor = { lifetime = { honorableKills = 5 } }, readyCheck = ready,
        arena = { { specID = 71, visible = true, crowdControl = { spellID = 42292, itemID = 18854, startTime = 1000, duration = 2000 } } } } })
    action("arena-cc", C_PvP.RequestCrowdControlSpell, "arena1")
    change("battleground", { pvp = { queues = { { status = "queued", mapName = "Warsong Gulch" } } } })
    action("spectate", ctx.state, { commentator = { spectating = true, teams = { { players = {
        { unitToken = "arena1", cooldowns = { [51] = { startTime = 2, duration = 7 } } },
    } } } } })
    change("bg-entry", { pvp = { queues = { { status = "active", mapName = "Warsong Gulch" } } }, instance = { type = "pvp", instanceID = 489, startTimer = { remaining = 20, total = 60 } } })
    change("bg-start", { instance = { type = "pvp", instanceID = 489 } })
    change("bg-exit", { pvp = { queues = {} }, instance = false })
    change("display", { screen = { width = 1280, height = 720, uiScale = 0.8 } })
    change("character", { player = { randomRoll = 42, vehicle = true, controllingVehicle = true,
        vehicleEntry = { showVehicleFrame = true, vehicleGUID = "Vehicle-0-0-0-0-1-0000000001",
            vehicleUIIndicatorID = 0, mayChooseExit = true, hasPitch = false }, forms = { { formID = 1, spellID = 768 } } } })
    action("random-roll", RandomRoll, 1, 100)
    action("system-message", SendSystemMessage, "Ready")
    action("vehicle-exit", VehicleExit)
    action("form", CastShapeshiftForm, 1)
    change("form-locked", { player = { forms = { { formID = 1, spellID = 768, castable = false } } } })
    change("form-cooldown", { cooldowns = { petactions = { { start = 1, duration = 2 } }, spells = { [768] = { start = 1, duration = 5 } } } })
    action("pvp", SetPVP or C_PvP.SetPVP, true)
    if C_PvP and C_PvP.SetWarModeDesired then
        action("zone-pvp", ctx.state, { warMode = false, zonePvP = { canEnable = true } })
        action("war-mode", C_PvP.SetWarModeDesired, true)
    end
    if C_ClassTalents and C_ClassTalents.SwitchToSpecializationByIndex then
        change("traits", { talents = { tabs = { { id = 71 }, { id = 72 } } }, traits = {
            activeConfigID = 1, trees = { [7] = { nodes = { 8 } } }, bySpec = { [72] = { 3 } }, configs = { { specID = 71 }, { specID = 72 }, { specID = 72, name = "Tank" } }, combatConfigs = { 1, 2 } } })
        action("specialization", C_ClassTalents.SwitchToSpecializationByIndex, 2)
        if C_ClassTalents.RenameConfig then action("rename-config", C_ClassTalents.RenameConfig, 3, "Travel") end
        if C_ClassTalents.RequestNewConfig then
            action("new-config", C_ClassTalents.RequestNewConfig, "Testing")
            action("delete-config", C_ClassTalents.DeleteConfig, 4)
        end
    else
        local tabs = { { id = 71 }, { id = 72 } }
        local traits = { configs = {}, trees = { [7] = { nodes = { 8 } } }, entries = { [11] = { definitionID = 10 } } }
        change("traits", { talents = { selectedSpec = 1, tabs = tabs }, traits = traits })
        traits.configs[5] = { ID = 5, type = Enum.TraitConfigType.Generic, name = "Example",
            treeIDs = { 7 }, usesSharedActionBars = false }
        change("new-config", { traits = traits })
        traits.configs[5] = nil
        change("delete-config", { traits = traits })
        traits.glyphSlots = {}
        change("glyph-slots", { traits = traits })
        traits.glyphUseSpellID = 101
        change("use-glyph", { traits = traits })
        traits.glyphUseSpellID, traits.glyphSlots[2] = nil, 101
        change("add-glyph", { traits = traits })
        traits.glyphSlots[2] = 102
        change("change-glyph", { traits = traits })
        traits.glyphSlots[2] = nil
        change("remove-glyph", { traits = traits })
        change("specialization", { talents = { selectedSpec = 2, tabs = tabs } })
    end
    if C_Traits.CommitConfig then
        local draft = { activeConfigID = 4, configs = {
            [4] = { specID = 71, commitFails = true, treeIDs = { 7 },
                nodes = { [9] = { entryIDs = { 11 }, maxRanks = 1, ranksPurchased = 0, costs = { { ID = 2, amount = 3 } } } },
                currencies = { [7] = { { traitCurrencyID = 2, quantity = 5 } } } } },
            trees = { [7] = { nodes = { 9 } } }, entries = { [11] = { definitionID = 12 } } }
        change("commit-failure-setup", { traits = draft })
        action("stage-failed-commit", C_Traits.PurchaseRank, 4, 9)
        if C_ClassTalents and C_ClassTalents.CommitConfig then
            action("commit-failure", C_ClassTalents.CommitConfig)
        else
            action("commit-failure", C_Traits.CommitConfig, 4)
            draft.configs[4].commitFails = false
            change("retry-setup", { traits = draft })
            action("stage-retry", C_Traits.PurchaseRank, 4, 9)
            action("commit-retry", C_Traits.CommitConfig, 4)
        end
    end
    if C_CombatLog.AddEventFilter then
        C_CombatLog.SetFilteredEventsEnabled(true)
        C_CombatLog.AddEventFilter("UNIT_DIED")
    end
    change("death", { player = { dead = true, resurrectOffer = { name = "Guide" } }, location = { corpse = { recoveryDelay = 0 } } })
    action("dead-error", NotWhileDeadError)
    action("release", RepopMe)
    change("corpse-near", { location = { corpse = { recoveryDelay = 0, inRange = true } } })
    change("corpse-far", { location = { corpse = { recoveryDelay = 0, inRange = false } } })
    change("confirm-xp-loss", { interaction = { type = Enum.PlayerInteractionType.SpiritHealer } })
    change("close-healer", { interaction = false })
    action("recover", RetrieveCorpse)
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID then
        action("supertrack-quest", C_SuperTrack.SetSuperTrackedQuestID, 3)
    elseif SetSuperTrackedQuestID then
        action("supertrack-quest", SetSuperTrackedQuestID, 3)
    end
    change("cinematic-setup", { cinematic = { scene = true, canBeCancelled = false, forcedAspectRatio = 2 } })
    if OpeningCinematic then action("cinematic-start", OpeningCinematic) end
    if StopCinematic then action("cinematic-stop", StopCinematic) end
    change("movie-start", { cinematic = { movieID = 1 } })
    change("movie-stop", { cinematic = false })
    local _, handle = PlaySound(SOUNDKIT.IG_MAINMENU_OPTION, nil, nil, true)
    if handle then change("sound-finish", { sounds = { finishHandle = handle } }) end
    local traveler = { pendingBindLocation = "Inn" }
    if ctx.client == "forever" then
        traveler.race = "Pandaren"
    else
        traveler.honor = 0
    end
    traveler.faction, traveler.canSelectFaction = "Neutral", true
    change("bind-setup", { player = traveler, interaction = false })
    if ctx.client == "forever" then
        action("choose-faction", NeutralPlayerSelectFaction, 2)
    else
        traveler.faction, traveler.canSelectFaction = "Alliance", false
        change("choose-faction", { player = traveler })
        traveler.honor = 15
        change("honor-change", { player = traveler })
    end
    if ConfirmBinder then
        action("bind", ConfirmBinder)
    else
        local binder = Enum.PlayerInteractionType.Binder
        change("innkeeper", { interaction = { type = binder } })
        action("bind", C_PlayerInteractionManager.ConfirmationInteraction, binder)
        action("close-innkeeper", C_PlayerInteractionManager.ClearInteraction, binder)
    end
    if C_Map.SetUserWaypoint then
        action("waypoint", C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(1411, 0.5, 0.5))
    end
    if C_QuestLog and C_QuestLog.RequestLoadQuestByID then
        action("quest-data", C_QuestLog.RequestLoadQuestByID, 1)
    end
    if RequestRaidInfo then action("raid-info", RequestRaidInfo) end
    if C_Calendar and C_Calendar.OpenCalendar then
        local cal = C_Calendar
        action("incoming-calendar-pending", ctx.state, { calendar = { actionPending = true } })
        action("incoming-calendar-error", ctx.state, { calendar = { updateError = { errorReason = "BUSY" } } })
        action("incoming-calendar-limit", ctx.state, { calendar = { updateError = { errorReason = "LIMIT", count = 2 } } })
        action("incoming-calendar-player-error", ctx.state, { calendar = { updateError = { errorReason = "UNKNOWN", playerName = "Scout" } } })
        action("incoming-calendar-alarm", ctx.state, { calendar = { alarm = { title = "Gather", hour = 18, minute = 30 } } })
        action("calendar", cal.OpenCalendar)
        if cal.CreatePlayerEvent then
            cal.CreatePlayerEvent()
            cal.EventSetTitle("Event probe")
            local now = cal.GetEventInfo().time
            action("calendar-add", cal.AddEvent)
            cal.SetAbsMonth(now.month, now.year)
            action("calendar-open", cal.OpenEvent, 0, now.monthDay, 1)
            action("calendar-invite", cal.EventInvite, "Friend")
            cal.EventSetTitle("Updated event probe")
            action("calendar-update", cal.UpdateEvent)
            action("calendar-reopen", cal.OpenEvent, 0, now.monthDay, 1)
            action("calendar-remove", cal.RemoveEvent)
            local date = ("%04d-%02d-%02d"):format(now.year, now.month, now.monthDay)
            action("calendar-invite-setup", ctx.state, { calendar = { days = { [date] = {
                { event = { title = "Invitation", calendarType = "PLAYER", inviteStatus = 0 } },
            } } } })
            cal.ContextMenuSelectEvent(0, now.monthDay, 1)
            action("calendar-response", cal.ContextMenuInviteAvailable)
            action("guild-news-calendar", ctx.state, { calendar = { days = { [date] = {
                { event = { title = "Gather", calendarType = "GUILD_EVENT" } },
            } } } })
        end
    end
    local profession = { open = true, name = "Tailoring", recipes = {
        { recipeID = 11, name = "Cloth", item = 2996, learned = false },
    } }
    change("profession", { tradeskill = profession })
    profession.name, profession.recipes[1].learned = "Tailoring II", true
    change("learn-recipe", { tradeskill = profession })
    if SetTradeSkillSubClassFilter then action("profession-filter", SetTradeSkillSubClassFilter, 0) end
    if C_TradeSkillUI and C_TradeSkillUI.OpenRecipe then
        action("open-recipe", C_TradeSkillUI.OpenRecipe, 11)
        if C_TradeSkillUI.SetRecipeTracked then action("track-recipe", C_TradeSkillUI.SetRecipeTracked, 11, true) end
        if C_TradeSkillUI.SetRecipeFavorite then
            action("favorite-recipe", C_TradeSkillUI.SetRecipeFavorite, 11, true)
        end
    end
    action("close-profession", CloseTradeSkill or C_TradeSkillUI.CloseTradeSkill)
    if DoCraft and CloseCraft then
        change("craft", { bags = { [0] = { size = 2, slots = { 2589 } } },
            craft = { open = true, name = "Crafting", recipes = {
                { name = "Cloth", item = 2996, reagents = { { id = 2589, count = 1 } } },
            } } })
        action("craft-item", DoCraft, 1)
        action("close-craft", CloseCraft)
    end
    change("trade-request", { trade = { request = "Visitor" } })
    action("cancel-trade-request", CancelTrade)
    change("another-trade-request", { trade = { request = "Visitor" } })
    action("open-trade", BeginTrade)
    change("change-trade-offer", { trade = { canBecomeBoundForTrade = true,
        playerCurrencyChanged = ctx.client == "forever", targetCurrencyChanged = ctx.client == "forever",
        playerItems = { { id = 2589, canLoseTransmog = true, link = "|Hitem:2589|h[Cloth]|h" } }, targetMoney = 3, targetItems = { { id = 2592, name = "Cloth" } }, offerChanged = true } })
    action("remove-trade-item", ClickTradeButton, 1)
    action("trade-money", C_TradeInfo.SetTradeMoney, 1)
    action("accept-trade", AcceptTrade)
    action("close-trade", CloseTrade)
    change("trainer", { trainer = { open = true, services = { { spellID = 17, category = "available" } } } })
    change("trainer-name", { trainer = { open = true, services = { { spellID = 17, name = "Skill", category = "available" } } } })
    action("trainer-select", SelectTrainerService, 1)
    change("trainer-description", { trainer = { open = true, services = {
        { spellID = 17, name = "Skill", category = "available", description = "Train skill" } } } })
    action("learn-skill", BuyTrainerService, 1)
    action("close-trainer", CloseTrainer)
    action("auction-open", ctx.state, { auctions = { open = true } })
    if QueryAuctionItems then
        action("incoming-auction-replication", ctx.state, { incomingAuctionReplication = true })
        -- The stock sell panel calculates its initial bid from the vendor price.
        change("auction-bag", { bags = { [0] = { size = 2, slots = {
            { id = 2589, name = "Cloth", count = 3, price = 39, pricePerUnit = 13 },
        } } } })
        action("auction-pickup", C_Container.PickupContainerItem, 0, 1)
        action("auction-sell", ClickAuctionSellItemButton, nil, "LeftButton")
        action("auction-search", QueryAuctionItems, "", 0, 0, 0)
        action("auction-owner-list", GetOwnerAuctionItems, 0)
        action("auction-bidder-list", GetBidderAuctionItems, 0)
        action("close-auction", CloseAuctionHouse)
    elseif C_AuctionHouse and C_AuctionHouse.SendBrowseQuery then
        local a = C_AuctionHouse
        change("auction-stock", { money = 100, bags = { [0] = { size = 8, slots = {
            { id = 2589, count = 3, isCommodity = true },
        } } } })
        action("auction-listings", ctx.state, { auctions = { open = true, pageSize = 1, rows = {
            { itemID = 2589, auctionID = 11, minBid = 5, buyoutAmount = 30 },
            { itemID = 2589, auctionID = 14, minBid = 6, buyoutAmount = 35 },
            { itemID = 2592, auctionID = 12, minBid = 10, buyoutAmount = 40 },
        }, owned = { { auctionID = 13, itemID = 2592, bidder = "Bidder" } },
            confirmPost = true, deposits = { [2589] = { [1] = 2 } } } })
        local itemKey = a.MakeItemKey(2589)
        action("auction-replicate", C_AuctionHouse.ReplicateItems)
        action("auction-browse", C_AuctionHouse.SendBrowseQuery, { searchString = "" })
        action("auction-more", a.RequestMoreBrowseResults)
        action("auction-search", C_AuctionHouse.SendSearchQuery, itemKey, {})
        action("auction-item-page", a.RequestMoreItemSearchResults, itemKey)
        action("auction-favorite", C_AuctionHouse.SetFavoriteItem, itemKey, true)
        action("auction-bidder", a.RequestOwnedAuctionBidderInfo, 13)
        action("auction-bid", a.PlaceBid, 11, 10)
        action("auction-buy", a.PlaceBid, 11, 30)
        action("auction-cancel", a.CancelAuction, 13)
        local parcel = ItemLocation:CreateFromBagAndSlot(0, 1)
        action("auction-overstock", a.PostCommodity, parcel, 1, 4, 10)
        action("auction-post", a.PostCommodity, parcel, 1, 2, 10)
        action("auction-confirm", a.ConfirmPostCommodity, parcel, 1, 2, 10)
        action("close-auction", C_AuctionHouse.CloseAuctionHouse)
    end
    change("guild-leader", { guild = { name = "Guild", rankIndex = 0,
        challenges = { { id = 2, current = 1, max = 3, description = "Runs" } }, tabard = { emblemFileID = 401 } } })
    if C_GuildInfo and C_GuildInfo.SetMOTD then
        action("guild-motd", C_GuildInfo.SetMOTD, "Welcome")
    end
    action("add-rank", GuildControlAddRank, "Recruit")
    action("guild-party", RequestGuildPartyState)
    if QueryGuildNews then
        action("guild-news", QueryGuildNews)
    end
    if QueryGuildEventLog then
        action("guild-event-log", QueryGuildEventLog)
    end
    if RequestGuildChallengeInfo then
        action("guild-challenges", RequestGuildChallengeInfo)
        action("guild-completion", ctx.state, { guildChallenge = { challengeType = 2, currentCount = 2, maxCount = 3, goldAwarded = 500 } })
    end
    if RequestGuildRewards then
        action("guild-rewards", RequestGuildRewards)
    end
    change("leave-guild", { guild = false })
    change("guild-invite", { guildInvitation = { inviter = "Inviter", guild = { name = "Guild" } } })
    change("cancel-guild-invite", { guildInvitation = false })
    if C_PvP and C_PvP.GetActiveMatchState then
        local states = Enum.PvPMatchState
        change("match-start", { pvp = { match = { state = states.Engaged, kind = "battleground" } } })
        change("match-end", { pvp = { match = { state = states.Complete, kind = "battleground", winner = 0, duration = 20 } } })
        change("match-leave", { pvp = false })
    end
    C_Spell.EnableSpellRangeCheck(100, true)
    if C_SwingTimer then C_SwingTimer.EnableRangeCheck(0, true) end
    change("attack-target", { actionbars = { [2] = { type = "spell", id = 6603, attack = true, current = false } },
        target = { name = "Enemy", hostile = true, inRange = true, swingRange = { [0] = true } } })
    action("pet-attack", PetAttack, "target")
    action("pet-stop", PetStopAttack)
    action("start-attack", AttackTarget)
    action("stop-attack", StopAttack)
    change("move", { player = { eclipseDirection = GetEclipseDirection and "sun" or nil, impulseID = 1, looking = true, turning = true, runes = { { type = 1, ready = false } }, portraitRevision = 0, guildInviteDeclineEnabled = false, moving = true, stealthed = true, afk = true, xpDisabled = true, weaponEnchants = { main = { id = 123 } }, powerBarID = 3, displayID = 22, phaseReason = 1,
        incomingRes = true, actionBar = { bonusOffset = 1, extra = true, override = true } } })
    change("halt", { player = { eclipseDirection = GetEclipseDirection and "moon" or nil, runes = { { type = 2, ready = true } }, portraitRevision = 1, guildInviteDeclineEnabled = true, companions = {} } })
    change("learn-companion", { player = { companions = { CRITTER = {
        { creatureID = 7, spellID = 8, name = "Companion", icon = "icon", active = false },
    } } } })
    change("forget-companion", { player = { companions = {} } })
    change("submerge", { mirror = { { timer = "BREATH", value = 50, maxvalue = 100 } } })
    change("pause-breath", { mirror = { { timer = "BREATH", value = 50, maxvalue = 100, paused = 1 } } })
    change("surface", { mirror = false })
    change("possess", { player = { actionBar = { possess = true, bottomLeftRequestAccepted = true } } })
    if RequestBottomLeftActionBar then action("request-bar", RequestBottomLeftActionBar) end
    action("cancel-possession", CancelPetPossess)
    if C_Spell.RequestLoadSpellData then
        C_Spell.RequestLoadSpellData(1459)
        ctx.advance(0)
        if interface == 11509 then ctx.advance(0) end -- M16: Era responds after one intervening OnUpdate.
        collect("spell-load", ctx.ns)
    end
    action("open-stable", ctx.state, { stable = { atMaster = true, [2] = { name = "Howl" } } })
    action("swap-stable-pet", C_StableInfo.SetPetSlot or SetPetSlot, 2, 1)
    action("close-stable", C_StableInfo.ClosePetStables or ClosePetStables)
    action("pet-catalog", ctx.state, { petJournal = { pets = { { speciesID = 7 } } } })
    action("pet-collection", ctx.state, { petJournal = { pets = { { petID = "Pet-A", speciesID = 7 } } } })
    action("summon-companion", C_PetJournal.SummonPetByGUID, "Pet-A")
    do
        local player = ctx.character().player
        if ctx.client == "forever" then
            player.npeRestricted = true
            change("tutorial-setup", { player = player })
            action("incoming-tutorial-combat", ctx.state, { tutorialCombat = { effect = "SPELL_AURA_APPLIED",
                destGUID = "Creature-0-1-2-3-504-ABC", spellID = 22 } })
        end
        player.spellConfirmations = {
            { spellID = 41, confirmType = Enum.ConfirmationPromptUIType.StaticText, text = "Enter?",
              duration = 1, live = true, currencyID = 0, currencyCost = 0, difficultyID = 0,
              displayItemID = 0, itemContext = 0, treasureContextLevel = 0 },
        }
        change("incoming-spell-confirmation", { player = player })
        action("spell-confirmation-timeout", ctx.advance, 1)
        player.spellConfirmations = nil
        player.selfResurrectOptions = { { id = 4, optionType = 0, canUse = true } }
        change("incoming-self-resurrection", { player = player })
        player.selfResurrectOptions = nil
        change("incoming-self-resurrection", { player = player })
    end
    do
        local player = ctx.character().player
        local gm = ctx.character().player
        gm.gmClient, gm.gmStatus = true, GMTICKET_QUEUE_STATUS_ENABLED
        gm.gmPlayerInfo = { ["Scout-Realm"] = "Details" }
        gm.gmQuickTicketEnabled, gm.gmQuickTicketThrottled, gm.gmItemRestorationEnabled = true, true, true
        gm.surveyDeliveryMoment = Enum.SurveyDeliveryMoment.ProfessionTable
        change("incoming-support-status", { player = gm })
        action("request-gm-player-info", GMRequestPlayerInfo, "Scout-Realm")
        action("request-gm-status", GetGMStatus)
        action("request-survey", C_WowSurvey.TriggerSurveyServe, gm.surveyDeliveryMoment)
        change("incoming-support-status-reset", { player = player })
    end
    do
        local beforeTravel = ctx.character().player
        local player = ctx.character().player
        player.seats = {
            { occupantName = player.name, controlType = "Root", canSwitchSeats = true },
            { occupantName = "Guest", controlType = "None", ejectable = true, canSwitchSeats = true },
        }
        player.vehicle = true
        player.vehiclePitch = { normalizedPitch = .25, radians = -.5 }
        player.vehicleIndicator = { id = 8, texture = 123, positions = { { seat = 2, x = .25, y = .5 } } }
        change("incoming-vehicle-indicator", { player = player })
        player.vehiclePitch = { normalizedPitch = .75, radians = .5 }
        change("incoming-vehicle-pitch-change", { player = player })
        action("eject-passenger", EjectPassengerFromSeat, 2)
        action("leave-indicated-vehicle", VehicleExit)

        player = ctx.character().player
        player.toys = {}
        player.languages = { { name = "Orcish", id = 1 } }
        change("incoming-native-language", { player = player })
        player.languages = { { name = "Orcish", id = 1 }, { name = "Taur-ahe", id = 3 } }
        player.defaultLanguageID, player.alternativeDefaultLanguageID = 1, 3
        change("incoming-alternative-language", { player = player })
        player.toys[123] = true
        change("incoming-toy-learned", { player = player })
        player.summon = { timeLeft = 5, reason = 1, areaName = "Hall", summoner = "Guide", skippingStartExperience = true }
        change("incoming-travel-summon", { player = player })
        action("cancel-travel-summon", C_SummonInfo.CancelSummon)

        player = ctx.character().player
        player.summon = nil
        player.ghost, player.health, player.areaSpiritHealTime = true, 0, 2
        change("enter-spirit-healer-range", { player = player })
        action("accept-spirit-heal", AcceptAreaSpiritHeal)
        action("spirit-heal-wave", ctx.advance, 2)
        change("incoming-travel-reset", { player = beforeTravel })
    end
    do
        local player = ctx.character().player
        local net = player.net
        player.net = { streaming = 2 }
        change("incoming-download", { player = player })
        player.net = net
        player.reportSubmittedGUID = "Player-1-901"
        change("incoming-player-report-submitted", { player = player })
    end
    do
        local beforePlayer, beforeLocation = ctx.character().player, ctx.character().location
        change("incoming-corpse-instance", { player = { ghost = true },
            location = { corpse = { inInstance = true, mapID = 12, x = 0.25, y = 0.5 } } })
        change("incoming-corpse-moved", { location = { corpse = { inInstance = true, mapID = 12, x = 0.75, y = 0.5 } } })
        change("incoming-corpse-skinned", { player = { ghost = true, skinnedHasFreeRepop = 0 }, location = {} })
        change("incoming-summon-offer", { player = { summon = { timeLeft = 5, summoner = "Guide" } } })
        change("incoming-summon-withdrawn", { player = {} })
        change("incoming-corpse-reset", { player = beforePlayer, location = beforeLocation })
    end
    do
        local state = ctx.character()
        local trial = { trial = true, trialXP = 0, restrictedAccount = { maxMoney = 100 } }
        local target = { name = "Guide", guid = "Creature-0-0-0-0-1-42", areaID = 10, interactions = 0 }
        change("incoming-trial-and-soft-target-setup", { player = trial, money = 90, softinteract = target })
        trial.trialXP = 25
        change("incoming-banked-trial-experience", { player = trial })
        change("incoming-trial-money-cap", { money = 100 })
        target.interactions = 1
        change("incoming-soft-target-interaction", { softinteract = target })
        if ctx.client == "forever" then
            target.areaID = 11
            change("incoming-soft-target-area", { softinteract = target })
        end
        change("incoming-player-transition-reset", { player = state.player, money = state.money, softinteract = state.softinteract or false })
    end
    change("place-totem", { player = { totems = { { name = "Ward" } }, multiCastTotemSpells = { { 40, 41 } } } })
    if C_LFGList.IsPremadeGroupFinderEnabled() then
        change("search-error", { lfg = { searchFailure = "timeout" } })
        action("search-failed", C_LFGList.Search, 2)
        change("search-catalog", { lfg = { activities = { [7] = { categoryID = 2 } },
            results = { { searchResultID = 4, activityIDs = { 7 } } } } })
        action("search-groups", C_LFGList.Search, 2)
        action("report-listing", C_LFGList.ReportGroupAsAdvertisement, 4)
        change("premade", { lfg = { activities = { [7] = { fullName = "Hall", categoryID = 2 } } } })
        action("list-group", C_LFGList.CreateListing, { activityIDs = { 7 } })
        change("applicant", { lfg = { activeEntry = C_LFGList.GetActiveEntryInfo(),
            applicants = { [4] = { members = { { name = "Healer" } } } } } })
        action("invite-applicant", C_LFGList.InviteApplicant, 4)
        action("unlist-group", C_LFGList.RemoveListing)
    end
    do
        local enabled = C_LFGInfo.IsLFDEnabled()
        local function finder(trigger, row)
            row.dungeons = { [11] = { name = "Cave", category = 1 } }
            row.random = { 11 }
            change(trigger, { lfg = row })
        end
        finder("finder", {})
        finder("role-check", { roleCheck = { slots = { 11 } } })
        finder("ready-check", { readyCheck = { isRequeue = true } })
        if enabled then
            action("queue-dungeon", JoinSingleLFG, 1, 11)
        else
            -- A server snapshot exercises QueueStatusFrame without enabling a finder.
            finder("queue-snapshot", { queue = { id = 11, category = 1 } })
            action("leave-queue", LeaveSingleLFG, 1, 11)
        end
        local proposal = { category = 1, id = 11, members = { { isPlayer = true } } }
        finder("offer", { proposal = proposal })
        action("accept-offer", AcceptProposal)
        finder("group-failed", { proposalResult = "failed" })
        finder("retry-offer", { proposal = proposal })
        action("accept-retry", AcceptProposal)
        finder("group-ready", { proposalResult = "succeeded" })
        finder("third-offer", { proposal = proposal })
        action("reject-offer", RejectProposal, 1)
        change("leave-finder", { lfg = false })
    end
    action("save-layout", C_EditMode.SaveLayouts, { activeLayout = 1, layouts = { { layoutName = "Local" } } })
    action("activate-layout", C_EditMode.SetActiveLayout, 3)
    change("gamepad", { input = { device = "gamepad", gamepad = { enabled = true, devices = { { name = "Pad" } } } } })
    action("apply-gamepad", C_GamePad.ApplyConfigs)
    change("keyboard", { input = { device = "keyboard", gamepad = { enabled = true } } })
    if QuestPOIUpdateIcons then action("refresh-poi", QuestPOIUpdateIcons) end
    local gear = { [1] = 92, [2] = 158075, [5] = { id = 80, socketTypes = { "Red" } } }
    if C_ArtifactUI and C_ArtifactUI.AddPower then
        gear[16] = { id = 70, quality = 6, artifact = { xp = 15, powerIDs = { 7 }, powers = { [7] = { cost = 10, maxRank = 1 } } } }
    end
    change("socket-items", { equipment = gear,
        bags = { [0] = { slots = { { id = 82, gemType = "Red" } } } } })
    action("open-socket", SocketInventoryItem, 5)
    action("pickup-gem", C_Container.PickupContainerItem, 0, 1)
    action("preview-gem", C_ItemSocketInfo.ClickSocketButton, 1)
    action("accept-gem", C_ItemSocketInfo.AcceptSockets)
    action("close-socket", C_ItemSocketInfo.CloseSocketInfo)
    if gear[16] then
        action("forge", ctx.state, { progression = { artifactUI = { location = { equipmentSlotIndex = 16 }, atForge = true } } })
        action("forge-power", C_ArtifactUI.AddPower, 7)
    end
    local heart = { itemID = 158075, location = { equipmentSlotIndex = 2 }, xp = 2, level = 2, atForge = true,
        empoweredItems = { [92] = { tiers = { { unlockLevel = 3, azeritePowerIDs = { 11, 12 } } } } },
        essences = { { ID = 7, unlocked = true, valid = true } },
        milestones = { { ID = 40, slot = 0, requiredLevel = 3, canUnlock = true } } }
    action("incoming-heart", ctx.state, { azerite = heart })
    heart.xp, heart.level = 3, 3
    action("heart-progress", ctx.state, { azerite = heart })
    action("select-power", C_AzeriteEmpoweredItem.SelectPower, { equipmentSlotIndex = 1 }, 11)
    action("unlock-essence", C_AzeriteEssence.UnlockMilestone, 40)
    action("activate-essence", C_AzeriteEssence.ActivateEssence, 7, 40)
    action("settings-loaded", C_SettingsUtil.NotifySettingsLoaded)
    action("loot-spec", SetLootSpecialization, 71)
    action("toy-filter", C_ToyBox.SetCollectedShown, false)
    change("lock-fixture", { group = { members = { { name = "Ally", lfgLocks = { { lfgID = 11, reason = 8 } } } } },
        lfg = { locks = { { lfgID = 11, reason = 7 } } } })
    action("player-locks", RequestLFDPlayerLockInfo)
    action("party-locks", RequestLFDPartyLockInfo)
    if C_MajorFactions then
        local faction = { id = 11, major = { isUnlocked = false, renownLevel = 0 } }
        change("renown-setup", { reputation = { factions = { faction } } })
        faction.major.isUnlocked, faction.major.renownLevel = true, 1
        change("renown-unlock", { reputation = { factions = { faction } } })
        faction.major.renownLevel = 2
        change("renown-level", { reputation = { factions = { faction } } })
    end
    action("appearance-catalog", ctx.state, { transmog = { sources = {} } })
    action("collect-appearance", ctx.state, { transmog = { sources = {
        [9] = { visualID = 3, isCollected = true, isCosmetic = interface == 16001 },
    } } })
    action("favorite-appearance", C_TransmogCollection.SetIsAppearanceFavorite, 3, true)
    action("refresh-appearances", C_TransmogCollection.UpdateUsableAppearances)
    action("remove-appearance", ctx.state, { transmog = { sources = {} } })
    if ctx.client == "forever" then
        change("bank-tabs", { bags = {
            [Enum.BagIndex.Characterbanktab] = { slots = { [3] = 2589 } },
            [Enum.BagIndex.Accountbanktab] = { slots = { [2] = 2592 } },
        } })
        change("incoming-eclipse", { eclipseDirectionNotice = "moon" })
        change("incoming-item", { itemNotifications = { changed = { previousHyperlink = "item:2589", newHyperlink = "item:2592" } } })
        change("incoming-loot", { lootNotifications = { cancelAll = true,
            questLoot = { questID = 34, itemLink = "item:2589", quantity = 2 },
            questCurrencyLoot = { questID = 57, currencyID = 18, quantity = 3 },
            encounterLoot = { encounterID = 112, itemID = 2589, itemLink = "item:2589", quantity = 2,
                itemName = "Linen Cloth", fileName = "cloth" },
            confirmDisenchant = { rollID = 3, rollType = 3 },
            mainSpecNeed = { rollID = 4, roll = 65, isWinning = false },
        } })
    end
    if C_WorldLootObject then
        local chest = { name = "Chest", guid = "GameObject-0-0-0-0-123-0000000001",
            worldLootObject = { inventoryType = Enum.InventoryType.IndexWeaponType } }
        change("world-loot", { mouseover = chest })
        chest.worldLootObject.atMaxQuality = true
        change("world-loot-update", { mouseover = chest })
    end
    change("channel-invite", { channels = { invites = { { channel = "Example", inviter = "Guide" } } } })
    if GetEvictionTimeRemaining then
        action("shard-warning", ctx.state, { shardTransfer = { deadline = GetTime() + 10 } })
        action("shard-cancel", ctx.state, { shardTransfer = false })
        action("shard-warning", ctx.state, { shardTransfer = { deadline = GetTime() + 5 } })
        action("shard-complete", ctx.state, { shardTransfer = { transferred = true } })
    end
    account.connected, account.invites = false, {}
    change("account-disconnect", { social = account })
    if C_PerksActivities then
        receive("COLLECTED_APPEARANCE", {})
        action("activities", ctx.state, { perksActivities = { activities = { { ID = 17, activityName = "Test" } } } })
        action("track-activity", C_PerksActivities.AddTrackedPerksActivity, 17)
        change("news", { splashScreen = { canView = true, info = { header = "News" } } })
        action("show-news", C_SplashScreen.RequestLatestSplashScreen, true)
        CreateFrame("Frame", "CTNavigationRegion")
        local nav = { frameName = "CTNavigationRegion" }
        change("navigation-start", { location = { navigation = nav } })
        nav.reachedWaypoint = true
        change("arrival", { location = { navigation = nav } })
        local vignette = { vignetteGUID = "A", vignetteID = 7, isUnique = true, onMinimap = false }
        change("vignette", { location = { vignettes = { vignette } } })
        vignette.onMinimap = true
        change("minimap", { location = { vignettes = { vignette } } })
    end
    if C_ScenarioInfo then
        local bonus = { criteriaID = 9, completed = false }
        local scenario = { scenarioID = 12, currentStage = 1, criteria = { { criteriaID = 8, quantity = 0 } },
            iconsByMap = { [2444] = { { x = .2, y = .4, atlas = "Scenario", description = "Objective" } } },
            steps = { [1] = { spells = {} }, [3] = { isBonusStep = true, criteria = { bonus } } } }
        action("scenario", ctx.state, { scenario = scenario })
        scenario.steps[1].spells = { { spellID = 101 } }
        scenario.criteria[1].quantity, bonus.completed = 1, true
        action("criterion", ctx.state, { scenario = scenario })
        scenario.currentStage = 2
        action("next-stage", ctx.state, { scenario = scenario })
        scenario.isComplete, scenario.rewardQuestID, scenario.xp, scenario.money = true, 120, 10, 20
        action("scenario-end", ctx.state, { scenario = scenario })
    end
    action("survey", ctx.state, { archaeologySurvey = { numFindsCompleted = 2, totalFinds = 6,
        researchBranchID = 12, successfulFind = 1 } })
    if GetNumArchaeologyRaces then
        local research = { historyAvailable = true, races = { { id = 12, current = { name = "Fossil", cost = 30 } } } }
        action("research", ctx.state, { archaeology = research })
        action("select-artifact", SetSelectedArtifact, 1)
        research.races[1].artifacts = { { name = "Fossil", completionCount = 1 } }
        action("complete-artifact", ctx.state, { archaeology = research })
        action("close-research", CloseResearch)
    else
        action("open-research", ctx.state, { archaeologyOpen = true })
        action("close-research", ctx.state, { archaeologyOpen = false })
    end
    if LearnPvpTalent then
        change("pvp-slot", { pvp = { canUseTalentUI = true }, traits = {
            pvpTalentSlots = { { enabled = true, availableTalentIDs = { 71 } } },
            pvpTalentInfo = { [71] = { spellID = 101 } } } })
        action("learn-pvp", LearnPvpTalent, 71, 1)
    end
    change("pet-dismissal", { pet = { name = "Pet", guid = "Pet-1", dismissDelay = .1 } })
    action("dismiss-pet", PetDismiss)
    action("dismiss-complete", ctx.advance, .1)
    do
        -- Use ordinary community operations. Club Finder is disabled on both builds.
        local previousSocial = ctx.character().social
        local friend = { bnetAccountID = 80, games = { { gameAccountID = 81, isOnline = true } } }
        local social = { connected = true, featuresEnabled = true, bnet = { friend }, clubsEnabled = true,
            joinConfirmations = { [81] = { questSessionActive = true, tank = false, healer = true, dps = false } },
            friendTagsEnabled = true, titleFriendCustomNamesEnabled = true }
        change("incoming-social-catalog", { social = social })
        action("request-bnet-invite", BNRequestInviteFriend, 81)
        action("block-bnet-friend", BNSetBlocked, 80, true)
        action("unblock-bnet-friend", BNSetBlocked, 80, false)
        action("set-bnet-afk", C_BattleNet.SetAFK, true)
        social.legacyFriends, social.friendsListEnabled = false, false
        social.friendTagsEnabled, social.titleFriendCustomNamesEnabled = false, false
        change("incoming-social-status", { social = social })

        local club = C_Club
        action("create-community", club.CreateClub, "Survey", "S", "Example", 1, 88, true)
        local id = club.GetSubscribedClubs()[1].clubId
        action("edit-community", club.EditClub, id, nil, nil, "Updated")
        action("focus-community-members", club.FocusMembers, id)
        action("edit-community-note", club.SetClubMemberNote, id, 1, "Ready")
        action("create-community-stream", club.CreateStream, id, "General", "", false)
        local stream = club.GetStreams(id)[1].streamId
        action("edit-community-stream", club.EditStream, id, stream, nil, "Topic", false)
        action("focus-community-stream", club.FocusStream, id, stream)
        action("send-community-message", club.SendMessage, id, stream, "Ready")
        local message = club.GetMessageRanges(id, stream)[1].newestMessageId
        action("edit-community-message", club.EditMessage, id, stream, message, "Meeting soon")
        action("unfocus-community-streams", club.UnfocusAllStreams, true)
        action("flush-community-cache", club.Flush)
        action("request-community-history", club.RequestMoreMessagesBefore, id, stream, message, 1)
        action("invite-community-member", club.SendCharacterInvitation, id, "Guest")
        action("create-community-ticket", club.CreateTicket, id, 2, 120, stream, false)
        local ticket = club.GetTickets(id)[1].ticketId
        action("request-community-ticket", club.RequestTicket, ticket)
        action("request-community-tickets", club.RequestTickets, id)
        action("destroy-community-stream", club.DestroyStream, id, stream)
        action("leave-community", club.LeaveClub, id)
        change("incoming-social-reset", { social = previousSocial or false })

        action("disable-chat", C_SocialRestrictions.SetChatDisabled, true)
        action("enable-chat", C_SocialRestrictions.SetChatDisabled, false)
        action("incoming-chat-restriction", ctx.state, { social = { changeFailed = true } })
        action("request-chat-disable", C_SocialRestrictions.SetChatDisabled, true)
        action("incoming-chat-reset", ctx.state, { social = false })

        local voice = C_VoiceChat
        local channel = { channelType = 2, channelID = 71, name = "Team" }
        action("incoming-voice-devices", ctx.state, { voice = { enabled = true, providerID = 0,
            availableChannels = { channel },
            inputDevices = { { deviceID = "mic" } }, outputDevices = { { deviceID = "speaker" } },
            remoteVoices = { { voiceID = 4, name = "Remote" } }, speakForMeAllowed = true } })
        action("voice-login", voice.Login)
        action("join-team-voice", voice.RequestJoinChannelByChannelType, 2, true)
        channel.members = { { memberID = 7 } }
        action("incoming-voice-member", ctx.state, { voice = { enabled = true, loggedIn = true,
            providerID = 0, channels = { channel }, inputDevices = { { deviceID = "mic" } },
            outputDevices = { { deviceID = "speaker" } },
            remoteVoices = { { voiceID = 4, name = "Remote" } }, speakForMeAllowed = true } })
        action("select-input-device", voice.SetInputDevice, "mic")
        action("select-output-device", voice.SetOutputDevice, "speaker")
        action("adjust-voice-sensitivity", voice.SetVADSensitivity, 53)
        action("mute-voice", voice.SetMuted, true)
        action("deafen-voice", voice.SetDeafened, true)
        action("test-microphone", voice.BeginLocalCapture, true)
        action("stop-microphone-test", voice.EndLocalCapture)
        action("preview-remote-voice", voice.SpeakRemoteTextSample, "Hello")
        action("stop-remote-voice", voice.StopSpeakingText)
        if voice.SetActiveVoiceProvider then
            action("switch-voice-provider", voice.SetActiveVoiceProvider, 1)
        end
        action("voice-logout", voice.Logout)

        change("registrar", { interaction = { type = Enum.PlayerInteractionType.Registrar, guildCharterCost = 1000 } })
        action("close-registrar", interface == 16001 and CloseGuildRegistrar or ClosePetitionRegistrar)
        if C_GuildInfo.QueryGuildMemberRecipes then
            local guid = "Player-1-4"
            change("incoming-guild-catalog", { guild = { name = "Guild", rankIndex = 0,
                preferred = { preferredLocaleID = 4, preferredDatacenterLocalityID = 9,
                    lastPreferredLocaleChangeDate = 100, lastPreferredDatacenterLocalityChangeDate = 100 },
                members = { { name = "Scout", guid = guid, recipes = { [164] = { [71] = true } } } } } })
            action("request-guild-member-recipes", C_GuildInfo.QueryGuildMemberRecipes, guid, 164)
            action("request-guild-recipe-members", C_GuildInfo.QueryGuildMembersForRecipe, 164, 71)
            if C_GuildInfo.RequestPreferredPlaySettings then
                action("request-guild-preferences", C_GuildInfo.RequestPreferredPlaySettings)
            end
            change("incoming-guild-reset", { guild = false })
        end
    end
    do
        -- Compare a player without enabling guild achievements.
        if SetAchievementComparisonUnit then
            local guid = "Player-1-123"
            change("comparison-target", { target = { name = "Friend", player = true, guid = guid },
                achievements = { [7] = { points = 5 }, comparisons = { target = { [7] = { completed = true } } } } })
            action("compare-achievements", SetAchievementComparisonUnit, "target")
            action("clear-comparison", ClearAchievementComparisonUnit)
        end

        local quests = { { id = 77, title = "Gather herbs", criteriaUpdate = {
            specificTreeID = 34, description = "Find herbs", numFulfilled = 3, numRequired = 5,
        } } }
        if C_QuestLine and C_QuestLine.RequestQuestLinesForMap then
            quests.questLines = { { mapID = 1411, info = { questID = 81, questLineID = 55, questName = "Trail" } } }
        end
        change("incoming-quest-criterion", { quests = quests })
        if quests.questLines then action("map-quest-lines", C_QuestLine.RequestQuestLinesForMap, 1411) end
        if C_QuestSession and C_QuestSession.RequestSessionStart then
            action("quest-session-eligible", ctx.state, { questSession = { canStart = true, maxLevel = 30 } })
            action("start-quest-session", C_QuestSession.RequestSessionStart)
            action("stop-quest-session", C_QuestSession.RequestSessionStop)
            action("incoming-quest-session", ctx.state, { questSession = { pending = Enum.QuestSessionCommand.Start,
                details = { guid = "Player-1-2", name = "Friend" },
            } })
            action("decline-quest-session", C_QuestSession.SendSessionBeginResponse, false)
        end
        if C_AdventureJournal and C_AdventureJournal.ActivateEntry then
            action("journal-options", ctx.state, { adventureJournal = { canBeShown = true, pages = {
                {
                    { action = "AJ_QUEST_LOG_OPEN", questID = 77, uiMapID = 1411 },
                    { action = "AJ_PVP_ACTION", battleMasterListID = 2 },
                    { action = "AJ_PVP_LFG_ACTION" },
                },
                {
                    { action = "AJ_PVP_RBG_ACTION" },
                    { action = "AJ_PVP_SKIRMISH_ACTION" },
                    { action = "AJ_PVP_SPECIAL_BG_ACTION" },
                },
                { { action = "AJ_PVP_TRAINING_GROUNDS_ACTION" } },
            } } })
            local journal = C_AdventureJournal
            action("journal-quest", journal.ActivateEntry, 1)
            action("journal-battlefield", journal.ActivateEntry, 2)
            action("journal-group-pvp", journal.ActivateEntry, 3)
            action("journal-page", journal.SetPrimaryOffset, 1)
            action("journal-rated-battleground", journal.ActivateEntry, 1)
            action("journal-skirmish", journal.ActivateEntry, 2)
            action("journal-special-battleground", journal.ActivateEntry, 3)
            action("journal-page", journal.SetPrimaryOffset, 2)
            action("journal-training-grounds", journal.ActivateEntry, 1)
        end
        if SetCemeteryPreference then
            change("cemetery-map", { location = { mapID = 1411, maps = { [1411] = { graveyards = {
                { graveyardID = 40, position = { x = .1, y = .2 }, name = "North", isGraveyardSelectable = true },
            } } } } })
            action("cemetery-choice", SetCemeteryPreference, 40)
        end
        if ctx.client == "forever" then
            change("incoming-quest-blob", { location = { minimap = { questBlobs = { [77] = true } } } })
        end

        local offers = {
            season = 12, warGameInviteSent = 2,
            warGameInvite = { challenger = "Rival", mapName = "Gulch", timeout = 20, tournamentRules = false },
            warGameReply = { guid = "Player-1-123", name = "Friend", accepted = true },
            rewardsAvailable = true,
            options = { wargameBattlegrounds = false, ratedBattlegrounds = true, ratedArenas = true,
                ratedSoloShuffle = false, ratedBGBlitz = true },
        }
        if ArenaTeamRoster then
            offers.arenaSeasonUsesTeams = true
            offers.arenaTeamRosterUpdate = { allowQuery = true }
        end
        if BattlefieldMgrQueueInviteResponse and ctx.client == "forever" then
            offers.worldQueues = { { status = "none", mapName = "Vale", queueID = 54, queueInvite = true } }
            offers.battlegrounds = { { id = 2, name = "Gulch" } }
            offers.brawl = { name = "Brawl", canQueue = true }
        end
        change("incoming-pvp-offers", { pvp = offers })
        if offers.worldQueues then action("accept-world-pvp-queue", BattlefieldMgrQueueInviteResponse, 54, 1) end
        if RequestPVPRewards then action("pvp-rewards", RequestPVPRewards) end
        if RequestPVPOptionsEnabled then action("pvp-options", RequestPVPOptionsEnabled) end
        if SetPVPRoles then action("pvp-roles", SetPVPRoles, false, true, true) end
        change("incoming-pvp-talent-failure", { talents = { failedLearn = "pvp" } })
        if C_Commentator and C_Commentator.EnterInstance and C_Commentator.UpdateMapInfo then
            action("commentator-maps", ctx.state, { commentator = { maps = { { instances = {
                { mapID = 559, mapName = "Arena" },
            } } } } })
            action("commentator-update-map", C_Commentator.UpdateMapInfo, "Arena")
            action("commentator-select-match", C_Commentator.SetMapAndInstanceIndex, 1, 1)
            action("commentator-enter-match", C_Commentator.EnterInstance)
            local commentator = C_Commentator
            action("commentator-update-players", commentator.UpdatePlayerInfo)
            action("commentator-team-name", commentator.AssignPlayerToTeam, "Scout", "Pair")
            action("commentator-player-name", commentator.AddPlayerOverrideName, "Scout", "Guide")
            action("commentator-swap-teams", commentator.SwapTeamSides)
            action("commentator-camera", commentator.SetCamera, 0, 0, 0, 0, 0, 0, 90)
            action("commentator-reset", commentator.ResetSettings)
            action("commentator-clear-history", commentator.FlushCommentatorHistory)
            action("commentator-leave-match", commentator.ExitInstance)
        end
    end
    do
        change("incoming-power-timer", { auras = { player = {
            { name = "Power", instanceID = 12, duration = 1, expires = GetTime() + 1, powerBarID = 82 },
        } } })
        action("block-aura", C_UnitAuras.AddBlockedAura, "player", 12)
        action("clear-aura-blocks", C_UnitAuras.ClearBlockedAuras, "player")
        action("power-timer-expiry", ctx.advance, 1)
        action("combat-log-limit", C_CombatLog.SetMessageLimit, 12)
        action("clear-combat-log", CombatLogClearEntries)
        if C_PetBattles and C_PetBattles.AcceptQueuedPVPMatch then
            action("incoming-pet-duel", ctx.state, { petBattleDuel = { fullName = "Opponent" } })
            action("incoming-pet-duel-cancel", ctx.state, { petBattleDuel = false })
            action("pet-opening", ctx.state, { petBattle = { skip = true } })
            action("skip-pet-turn", C_PetBattles.SkipTurn)
            action("pet-close", ctx.state, { petBattle = false })
            local proposal = { status = "proposal", estimatedTime = 25, queuedTime = 9 }
            action("incoming-pet-queue", ctx.state, { petBattleQueue = proposal })
            action("accept-pet-match", C_PetBattles.AcceptQueuedPVPMatch)
            action("leave-pet-queue", C_PetBattles.StopPVPMatchmaking)
            action("incoming-pet-queue", ctx.state, { petBattleQueue = proposal })
            action("decline-pet-match", C_PetBattles.DeclineQueuedPVPMatch)
        end
        action("pet-collection", ctx.state, { petJournal = { pets = {
            { petID = "BattlePet-0-000000000001", speciesID = 7, canRelease = true },
        } } })
        action("release-battle-pet", C_PetJournal.ReleasePetByID, "BattlePet-0-000000000001")
        if ctx.client == "forever" then
            change("pet-move-setup", { pet = { name = "Pet", guid = "Pet-1", order = "PET_ACTION_FOLLOW" } })
            action("move-pet", PetMoveTo)
            action("follow-with-pet", PetFollow)
            action("stable-favorite-setup", ctx.state, { stable = { [3] = { name = "Howl" } } })
            action("favorite-stable-pet", C_StableInfo.SetPetFavorite, 3, true)
        end
    end
    do
        action("console-font", ConsoleSetFontHeight, 16)
        action("console-message", ConsoleEcho, "Example")
        action("console-log", C_Log.LogMessage, "Example")
        action("preview-texture", ctx.state, { textures = { urls = { fixture = 345 } } })
        action("resolve-texture", C_Texture.SetURLTexture, CreateFrame("Frame"):CreateTexture(), "fixture")
        action("report-preview", ctx.state, { report = { texture = 234 } })
        action("report-screenshot", C_ReportSystem.TakeReportScreenshot)
        local outfit = C_TransmogOutfitInfo
        if outfit and outfit.GetMaxNumberOfUsableOutfits() > 0 then
            action("outfit-wardrobe", ctx.state, { transmog = {
                equippedOutfitID = 1, outfits = { [1] = { name = "Day" }, [2] = { name = "Night" } },
                sources = { [25] = { visualID = 3, isCollected = true, categoryID = 11 } },
                outfitSlots = { [12] = { options = { { type = 3, name = "Option" } } } },
            } })
            action("new-outfit", outfit.AddNewOutfit, "Travel", 134400)
            action("view-outfit", outfit.ChangeViewedOutfit, 2)
            action("display-outfit", outfit.ChangeDisplayedOutfit, 2)
            action("outfit-situation", outfit.UpdatePendingSituation, { situationID = 2, specID = 3 }, true)
            action("outfit-secondary", outfit.SetSecondarySlotState, 1, true)
            action("outfit-option", outfit.SetViewedOptionForSlot, 12, 3)
            action("outfit-preview", outfit.SetPendingTransmog, 1, 0, 0, 25, 1)
            action("outfit-apply", outfit.CommitAndApplyAllPending, false)
        end
    end
    do
        if C_AuctionHouse and C_AuctionHouse.StartCommoditiesPurchase then
            local a = C_AuctionHouse
            change("commodity-funds", { money = 50 })
            action("incoming-commodity-listings", ctx.state, { auctions = { open = true, pageSize = 1, rows = {
                { itemID = 71, unitPrice = 4, quantity = 2 }, { itemID = 71, unitPrice = 8, quantity = 3 },
            } } })
            action("commodity-search", a.SendSearchQuery, a.MakeItemKey(71), {}, true)
            action("commodity-more", a.RequestMoreCommoditySearchResults, 71)
            action("commodity-unavailable-quote", a.StartCommoditiesPurchase, 71, 6)
            action("commodity-quote", a.StartCommoditiesPurchase, 71, 3)
            action("commodity-buy", a.ConfirmCommoditiesPurchase, 71, 3)
            action("commodity-stale-confirmation", a.ConfirmCommoditiesPurchase, 71, 3)
            action("close-auction", a.CloseAuctionHouse)
        end

        if C_CraftingOrders and C_CraftingOrders.ParseCustomerOptions then
            local a = C_CraftingOrders
            change("order-recipe", { tradeskill = { name = "Tailoring", recipes = {
                { recipeID = 77, skillLineAbilityID = 7, learned = true, item = 88 },
            } } })
            action("incoming-crafting-orders", ctx.state, { orders = {
                options = { { skillLineAbilityID = 7, spellID = 77, canUse = true } },
                rows = { { orderID = 2, orderType = 2, profession = 3, spellID = 77 },
                    { orderID = 3, orderType = 2, profession = 3, spellID = 77 } },
            } })
            action("orders-open-customer", a.OpenCustomerCraftingOrders)
            action("orders-customer-options", a.ParseCustomerOptions)
            action("orders-customer-favorite", a.SetCustomerOptionFavorited, 77, true)
            action("orders-place", a.PlaceNewOrder, { skillLineAbilityID = 7, orderType = 0, orderDuration = 1 })
            action("orders-cancel", a.CancelOrder, 1)
            action("orders-close-customer", a.CloseCustomerCraftingOrders)
            action("orders-open-crafter", a.OpenCrafterCraftingOrders)
            action("orders-claim", a.ClaimOrder, 2, 3)
            action("orders-release", a.ReleaseOrder, 2, 3)
            action("orders-claim", a.ClaimOrder, 2, 3)
            action("orders-craft", C_TradeSkillUI.CraftRecipe, 77, 1, nil, nil, 2)
            action("orders-fulfill", a.FulfillOrder, 2, "Ready", 3)
            action("orders-reject", a.RejectOrder, 3, "", 3)
            action("orders-close-crafter", a.CloseCrafterCraftingOrders)
        end

        local s = C_ItemSocketInfo
        if s and s.CompleteSocketing then
            local state = ctx.character()
            state.equipment[5] = { id = 80, socketTypes = { "Red" }, refundable = true }
            state.equipment[6] = { id = 81, socketTypes = { "Red" } }
            state.bags[0] = { slots = { { id = 82, gemType = "Red", bound = true } } }
            change("socket-confirmation-items", { equipment = state.equipment, bags = state.bags })
            action("socket-refund-open", SocketInventoryItem, 5)
            action("socket-refund-gem", C_Container.PickupContainerItem, 0, 1)
            action("socket-refund-preview", s.ClickSocketButton, 1)
            action("socket-refund-confirmation", s.AcceptSockets)
            action("socket-close-refund", s.CloseSocketInfo)
            action("socket-bind-open", SocketInventoryItem, 6)
            action("socket-bind-gem", C_Container.PickupContainerItem, 0, 1)
            action("socket-bind-preview", s.ClickSocketButton, 1)
            action("socket-bind-confirmation", s.AcceptSockets)
            action("socket-lock-source", C_Item.LockItem, ItemLocation:CreateFromBagAndSlot(0, 1))
            action("socket-locked-confirmation", s.CompleteSocketing)
            action("socket-close-bind", s.CloseSocketInfo)
            action("socket-unlock-source", C_Item.UnlockItem, ItemLocation:CreateFromBagAndSlot(0, 1))
        end

        local c = C_CurrencyInfo
        if c and c.RequestCurrencyFromAccountCharacter then
            change("incoming-currency-balances", { currencies = {
                list = { { id = 7, name = "Coins", count = 5, max = 10,
                    isAccountTransferable = true, transferPercentage = 80 } },
                account = { { currencyID = 7, characterGUID = "Alt", characterName = "Other", quantity = 7 } },
            } })
            action("currency-transfer-balances", c.RequestCurrencyDataForAccountCharacters)
            action("currency-transfer-rejected", c.RequestCurrencyFromAccountCharacter, "Alt", 7, 6)
            action("currency-transfer-complete", c.RequestCurrencyFromAccountCharacter, "Alt", 7, 5)
        end

        local u = C_ItemUpgrade
        if u and u.SetItemUpgradeFromLocation then
            local bags = ctx.character().bags
            bags[0].slots = {
                { id = 97, name = "Ring", itemLevel = 10, upgrade = { upgradeLevelInfos = {
                    { upgradeLevel = 1 }, { upgradeLevel = 2, moneyCost = 3, itemLevelIncrement = 2 },
                    { upgradeLevel = 3, moneyCost = 6, itemLevelIncrement = 5 },
                } } },
            }
            change("upgrade-item", { money = 8, bags = bags })
            action("upgrade-select", u.SetItemUpgradeFromLocation, ItemLocation:CreateFromBagAndSlot(0, 1))
            action("upgrade-too-expensive", u.UpgradeItem, 2)
            action("upgrade-affordable", u.UpgradeItem, 1)
            action("upgrade-clear", u.ClearItemUpgrade)
        end

        local b = C_BlackMarket
        if b and b.RequestItems then
            change("black-market-funds", { money = 100 })
            action("incoming-black-market-listings", ctx.state, { blackMarket = { open = true, items = {
                { marketID = 7, minBid = 20, bidResult = 0 },
            } } })
            action("black-market-request", b.RequestItems)
            action("black-market-bid", b.ItemPlaceBid, 7, 20)
            action("black-market-close", b.Close)
        end
    end
    do
        local first = { name = "Guide", guid = "Player-1-901", player = true, distance = 5 }
        local second = { name = "Scout", guid = "Player-1-902", player = true, distance = 7 }
        change("follow-target", { target = first })
        action("follow-guide", FollowUnit, "target")
        change("next-follow-target", { target = second })
        action("follow-scout", FollowUnit, "target")

        if TriggerTutorial then
            local enabled = GetCVar("showTutorials")
            action("enable-tutorials", SetCVar, "showTutorials", "1")
            action("trigger-tutorial", TriggerTutorial, 1)
            action("restore-tutorial-setting", SetCVar, "showTutorials", enabled)
        end

        change("incoming-battleground-ready", { lfg = { readyCheck = { battlegroundName = "Basin" } } })
        change("incoming-battleground-ready-update", { lfg = { readyCheck = { battlegroundName = "Gulch" } } })
        action("decline-battleground-ready", CompleteLFGReadyCheck, false)
        change("incoming-battleground-ready-again", { lfg = { readyCheck = { battlegroundName = "Basin" } } })
        action("accept-battleground-ready", CompleteLFGReadyCheck, true)

        if AttachGlyphToSpell then
            local traits = ctx.character().traits
            traits.glyphs = { pending = { name = "New glyph", spellIDs = { [10] = true } } }
            change("pending-glyph", { traits = traits })
            action("attach-glyph", AttachGlyphToSpell, 10)
        end
        if C_UnitAuras.SetHiddenGroupBuffs then
            action("hide-group-buff", C_UnitAuras.SetHiddenGroupBuffs, { 78 })
            action("set-group-buff-alert", C_UnitAuras.SetGroupBuffVisualAlerts, { { spellID = 78, visualValue = 2 } })
        end
        if ctx.client == "forever" then
            local location = ctx.character().location
            location.archaeologyFind = { numFindsCompleted = 2, totalFinds = 6, researchBranchID = 3 }
            change("incoming-archaeology-find", { location = location })
            local quests = ctx.character().quests
            quests.treasurePickerCacheFlush = true
            change("incoming-treasure-picker-flush", { quests = quests })
        end
    end
    do
        local previous = ctx.character()
        local scout = "Player-1-81"
        local social = { connected = true, clubsEnabled = true,
            friendsOfFriends = { [80] = { { friendID = 81, accountName = "Scout", isMutual = true } } },
            clubInvites = { { invitationId = 71, club = { clubId = 7, clubType = 1, name = "Visitors" } } },
            clubs = { { clubId = 8, clubType = 1, name = "Survey", memberCount = 2, streamsPending = true,
                privileges = { kickableRoleIds = { 4 } },
                members = { { memberId = 1, isSelf = true, role = 1, assignableRoles = { 2 } },
                    { memberId = 2, role = 4 } } } } }
        if interface == 16001 then
            social.friendInviteNames = { [scout] = "Scout#1234" }
            social.socialUIEnabled = true
        end
        change("incoming-service-catalog", { social = social })

        social.clubs[1].streamsPending = nil
        social.clubs[1].streams = { { streamId = 1, name = "General" } }
        change("incoming-club-stream-list", { social = social })
        action("request-friends-of-friends", BNRequestFOFInfo, 80)
        action("decline-community-invitation", C_Club.DeclineInvitation, 7)
        action("assign-community-role", C_Club.AssignMemberRole, 8, 1, 2)
        action("remove-community-member", C_Club.KickMember, 8, 2)
        if social.friendInviteNames and C_BattleNet.BNCheckBattleTagInviteToRecentAlly then
            action("verify-recent-ally-invite", C_BattleNet.BNCheckBattleTagInviteToRecentAlly, scout)
        end
        change("incoming-service-catalog-reset", { social = previous.social or false })

        local guild = { name = "Survey", rankIndex = 0, isOfficer = true, ranks = { "Leader", "Member" },
            members = { { name = "Scout", guid = scout, rankIndex = 1 } } }
        if C_Discord and C_Discord.SetGuildSetting then
            change("incoming-discord-status", { guild = guild, discord = { enabled = true, authorized = true,
                refreshedServers = { { name = "Survey", linkableChannels = { "Raids" } } } } })
            action("refresh-discord-servers", C_Discord.UpdateDiscordServers)
            action("request-discord-channels", C_Discord.GetServerLinkableChannels, 1)
            action("link-guild-discord", C_Discord.GuildLink, 1, 1)
            action("separate-guild-discord-stream", C_Discord.SetGuildSetting, Enum.DiscordGuildSettings.SeparateStream, true)
            action("incoming-guild-discord-chat", ctx.state, { incomingChat = { distribution = "GUILD_DISCORD", text = "Ready",
                name = "Scout", guid = "Player-1-4", lineID = 7903,
                discordInfo = { userID = "999", globalName = "Scout", fromDiscord = true } } })
            action("unlink-guild-discord", C_Discord.GuildUnlink)
            change("incoming-discord-status-reset", { discord = previous.discord or false })
        end
        if interface == 16001 then
            change("incoming-guild-leadership", { guild = guild })
            action("transfer-guild-leadership", GuildSetLeader, "Scout")
        end
        guild.rewards = { { achievementID = 7, itemID = 42, itemName = "Cape" } }
        change("incoming-guild-rewards", { guild = guild })
        if C_GuildInfo.RequestRenameStatus then
            guild.rename = { isNameChangeEnabled = true, refundEligibleEndTime = GetTime() + 30 }
            change("incoming-guild-rename-status", { guild = guild })
            action("request-guild-rename-status", C_GuildInfo.RequestRenameStatus)
            action("check-guild-rename", C_GuildInfo.RequestRenameNameCheck, "Field Notes")
            action("request-guild-rename", C_GuildInfo.RequestGuildRename, "Field Notes")
            action("request-guild-rename-refund", C_GuildInfo.RequestGuildRenameRefund)
        end
        if SubmitRequiredGuildRename then
            guild.renameRequired = true
            change("incoming-required-guild-rename", { guild = guild })
            action("submit-required-guild-rename", SubmitRequiredGuildRename, "Field Log")
        end
        change("incoming-service-guild-reset", { guild = previous.guild or false })
    end
    action("incoming-model-scene-data", ctx.state, { modelInfo = {
        scenes = { [4] = { modelSceneType = 1, modelActorsIDs = { 7 } } }, actors = { [7] = { name = "Preview" } },
    } })
    do
        change("incoming-who-directory", { social = { whoDirectory = { { fullName = "Scout", level = 42 } } } })
        C_FriendList.SetWhoToUi(true)
        action("who-search", C_FriendList.SendWho, "Scout")
        C_FriendList.SetWhoToUi(false)
        change("incoming-who-reset", { social = false })
        if C_LFGList.IsPremadeGroupFinderEnabled() then
            local activities = { [7] = { fullName = "Hall", categoryID = 2 } }
            change("incoming-premade-catalog", { lfg = { pendingActivities = activities,
                results = { { searchResultID = 4, name = "Scout's group", activityIDs = { 7 } } } } })
            action("request-premade-activities", C_LFGList.RequestAvailableActivities)
            action("select-premade-roles", C_LFGListRoles.SetRoles, { tank = false, healer = false, dps = true })
            action("apply-to-premade", C_LFGList.ApplyToGroup, 4, false, false, true)
            for _, reason in ipairs({ "timeout", "tooManyPlayers" }) do
                change("incoming-premade-listing", { lfg = { activities = activities } })
                action("list-premade", C_LFGList.CreateListing, { activityIDs = { 7 } })
                if reason == "timeout" then action("refresh-premade-applicants", C_LFGList.RefreshApplicants) end
                change("incoming-premade-expiry", { lfg = { entryExpiration = reason } })
            end
        end
        if C_LFGInfo.IsLFDEnabled() then
            local dungeons = { [11] = { name = "Cave", category = 1 } }
            change("incoming-dungeon-party", { group = { lfg = true, members = { invitation } },
                lfg = { dungeons = dungeons, partyID = 11, backfill = { name = "Cave", id = 11, typeID = 1 },
                    deserterExpiration = GetTime() + 30, bootProposal = { targetName = invitation.name } } })
            change("incoming-dungeon-reward", { lfg = { dungeons = dungeons,
                completion = { id = 11 }, roleCheck = { slots = { 11 } } } })
            change("incoming-dungeon-role-check", { lfg = { dungeons = dungeons,
                roleCheck = { slots = { 11 } } } })
            action("select-dungeon-roles", SetLFGRoles, false, false, false, true)
            action("confirm-dungeon-roles", CompleteLFGRoleCheck, true)
            change("incoming-dungeon-role-check", { lfg = { dungeons = dungeons, roleCheck = { slots = { 11 } } } })
            action("decline-dungeon-roles", CompleteLFGRoleCheck, false)
            change("incoming-dungeon-reset", { group = false })
        end
        change("incoming-finder-reset", { lfg = false })
    end
    do
        action("restart-graphics", RestartGx)
        local notch = GetCVar("NotchedDisplayMode")
        action("notched-display-mode", SetCVar, "NotchedDisplayMode", notch == "0" and "1" or "0")
        if notch then action("restore-notched-display-mode", SetCVar, "NotchedDisplayMode", notch) end
        action("open-settings-panel", C_SettingsUtil.OpenSettingsPanel, 12, "Example")

        if GetSturdiness then
            local stats = ctx.character().stats
            local previous = stats.sturdiness
            stats.sturdiness = 3
            change("incoming-sturdiness", { stats = stats })
            stats.sturdiness = previous
            change("incoming-sturdiness-reset", { stats = stats })
        end

        local interaction = ctx.character().interaction
        local tabard = Enum.PlayerInteractionType.GuildTabardVendor
        change("open-tabard-vendor", { interaction = { type = tabard, tabardCanSave = false, tabardCost = 100000 } })
        change("incoming-tabard-can-save", { interaction = { type = tabard, tabardCanSave = true, tabardCost = 100000 } })
        local model = CreateFrame("TabardModel")
        action("save-tabard", model.Save, model)
        action("close-tabard-vendor", CloseTabardCreation)
        change("restore-tabard-interaction", { interaction = interaction or false })

        if C_GamePad and C_GamePad.SetAllowHoverEventsWithFreeLook then
            local hover = C_GamePad.GetAllowHoverEventsWithFreeLook()
            action("gamepad-free-look-hover", C_GamePad.SetAllowHoverEventsWithFreeLook, not hover)
            action("restore-gamepad-free-look-hover", C_GamePad.SetAllowHoverEventsWithFreeLook, hover)
        end
        if C_GossipInfo.RefreshOptions then
            local gossip = ctx.character().gossip
            change("open-gossip-for-refresh", { gossip = { options = { { name = "Train" } } } })
            action("refresh-gossip-options", C_GossipInfo.RefreshOptions)
            change("restore-gossip-after-refresh", { gossip = gossip or false })
        end
        if C_ExternalEventURL and C_ExternalEventURL.CanShow then
            local location = ctx.character().location
            local minimap = location.minimap or {}
            local previous = minimap.externalEvent
            minimap.externalEvent = { canShow = true, hasURL = true, isNew = true, launchResult = false }
            location.minimap = minimap
            change("incoming-external-event-url", { location = location })
            action("launch-fixture-external-event-url", C_ExternalEventURL.LaunchURL)
            minimap.externalEvent = previous
            change("incoming-external-event-url-reset", { location = location })
        end
        if interface == 16001 then
            local previous = ctx.state().account
            local account = {}
            for key, value in pairs(previous) do account[key] = value end
            account.preferredPlay = { loaded = true, preferredLocaleID = 2 }
            action("incoming-preferred-play-settings", ctx.state, { account = account })
            action("restore-preferred-play-settings", ctx.state, { account = previous })
        end
        if C_ClientScene and C_ClientScene.IsSceneTypeActive then
            action("incoming-client-scene", ctx.state, { clientScene = Enum.ClientSceneType.DefaultSceneType })
            action("incoming-client-scene-end", ctx.state, { clientScene = false })
        end
    end
    do
        local mounts = C_MountJournal
        if mounts and mounts.SetSearch then
            action("filter-mount-collection", mounts.SetSearch, "Horse")
        end
        local heirlooms = C_Heirloom
        if heirlooms and heirlooms.UpgradeHeirloom
            and (not C_HeirloomInfo or not C_HeirloomInfo.HeirloomsAvailable or C_HeirloomInfo.HeirloomsAvailable()) then
            action("incoming-heirloom-upgrade-target", ctx.state, { account = {
                heirlooms = { [11] = true }, pendingHeirloomUpgrade = { [11] = true },
                heirloomCatalog = { [11] = { name = "Helm", maxUpgradeLevel = 1 } },
            } })
            action("upgrade-heirloom", heirlooms.UpgradeHeirloom, 11)
        end
        local function stock(label, item)
            local bags = ctx.character().bags
            bags[0].slots = { item }
            change(label, { bags = bags })
        end
        if mounts and mounts.ApplyMountEquipment then
            action("incoming-mount-equipment", ctx.state, { mounts = { equipmentUnlockLevel = UnitLevel("player") } })
            stock("mount-equipment-in-bag", { id = 501, mountEquipment = true })
            if mounts.MountEquipmentAvailable() then
                action("apply-mount-equipment", mounts.ApplyMountEquipment, ItemLocation:CreateFromBagAndSlot(0, 1))
            end
        end
        if C_Container and C_Container.UseContainerItem and C_Item.ActionBindsItem then
            stock("bind-on-action-item-in-bag", { id = 2589, confirmEvent = "ACTION_WILL_BIND_ITEM" })
            action("use-bind-on-action-item", C_Container.UseContainerItem, 0, 1)
            action("confirm-bind-on-action-item", C_Item.ActionBindsItem)
        end
        local scrap = C_ScrappingMachineUI
        if scrap and scrap.DropPendingScrapItemFromCursor then
            stock("scrappable-item-in-bag", { id = 2589, scrappable = true })
            action("incoming-scrapping-machine", ctx.state, { scrappingMachine = { name = "Recycler", spellID = 42 } })
            change("incoming-scrapping-interaction", { interaction = { type = Enum.PlayerInteractionType.ScrappingMachine } })
            action("pick-up-scrappable-item", C_Container.PickupContainerItem, 0, 1)
            action("add-item-to-scrapping-machine", scrap.DropPendingScrapItemFromCursor, 0)
            action("remove-item-from-scrapping-machine", scrap.RemoveItemToScrap, 0)
            action("close-scrapping-machine", scrap.CloseScrappingMachine)
        end
        local interaction = C_ItemInteraction
        if interaction and interaction.SetPendingItem then
            stock("conversion-item-in-bag", 2589)
            action("incoming-item-interaction-charge", ctx.state, { itemInteraction = {
                info = { titleText = "Convert" }, charge = { newChargeAmount = 2, rechargeRate = 86400, timeToNextCharge = 20 },
            } })
            action("select-item-for-conversion", interaction.SetPendingItem, ItemLocation:CreateFromBagAndSlot(0, 1))
            action("clear-item-for-conversion", interaction.ClearPendingItem)
        end
    end
    if interface == 11509 and RequestInspectHonorData then
        change("incoming-inspect-honor", { target = { name = "Scout", player = true, guid = "Player-1-4" },
            pvp = { inspect = { session = { honorableKills = 7 } } } })
        action("inspect-honor-target", NotifyInspect, "target")
        action("request-inspect-honor", RequestInspectHonorData)
        action("clear-inspect-honor-target", ClearInspectPlayer)
    end
    if interface == 16001 then
        local party = C_PartyInfo
        if party and party.StartInstanceAbandonVote then
            change("incoming-instance-abandon-vote-rules", { group = { members = { { name = "Scout" }, { name = "Guide" } },
                abandonVote = { duration = 4, cooldown = 10, votesRequired = 2 } } })
            action("start-instance-abandon-vote", party.StartInstanceAbandonVote)
            action("respond-instance-abandon-vote", party.SetInstanceAbandonVoteResponse, false)
            action("expire-instance-abandon-vote", ctx.advance, 4)
        end
        local stats = ctx.character().stats
        stats.speed, stats.combatText = 22, nil
        change("incoming-speed-stat-update", { stats = stats })
        local contribution = C_ContributionCollector
        if contribution and contribution.Contribute then
            local quests = ctx.character().quests
            quests.activeContributions = { 7 }
            quests.contributions = { [7] = { result = Enum.ContributionResult.Success, hasPending = false } }
            change("incoming-contribution-collector", { quests = quests,
                interaction = { type = Enum.PlayerInteractionType.ContributionCollector } })
            action("submit-contribution", contribution.Contribute, 7)
            change("incoming-contribution-result", { quests = quests })
            action("close-contribution-collector", contribution.Close)
        end
    end
    do
        local club, finder, chat = C_Club, C_LFGList, C_ChatInfo
        local guildType = Enum.ClubType.Guild
        local previousSocial = ctx.character().social
        change("incoming-guild-stream-marker", { social = { clubsEnabled = true, clubs = {
            { clubId = 15, clubType = guildType, name = "Survey", streams = {
                { streamId = 2, name = "General", viewMarker = 0 },
            } },
        } } })
        if club.ShouldAllowClubType(guildType) then
            action("advance-guild-stream-marker", club.AdvanceStreamViewMarker, 15, 2)
        end
        change("incoming-guild-stream-marker-reset", { social = previousSocial or false })

        if chat.RequestCanLocalWhisperTarget then
            local guid = "Player-44"
            action("incoming-whisper-eligibility", ctx.state, { chat = {
                whisperStatus = { [guid] = Enum.ChatWhisperTargetStatus.CanWhisper },
            } })
            action("request-whisper-eligibility", chat.RequestCanLocalWhisperTarget, guid)
        end
        if finder.ConfirmCensoredActiveEntry and finder.RevealCensoredActiveEntry
            and finder.IsPremadeGroupFinderEnabled() then
            change("incoming-censored-premade-listing", { lfg = { activeEntry = {
                name = "Title", comment = "Text", censored = true,
            } } })
            action("confirm-censored-premade-listing", finder.ConfirmCensoredActiveEntry)
            action("reveal-censored-premade-listing", finder.RevealCensoredActiveEntry)
        end
        if C_LFGInfo.IsLFREnabled() then
            change("incoming-legacy-raid-search", { lfg = { legacySearch = {
                browse = { typeID = 2, dungeonID = 64 },
            } } })
            action("join-legacy-raid-search", SearchLFGJoin, 2, 64)
            action("leave-legacy-raid-search", SearchLFGLeave)
        end
    end
    if C_ProductChoice and C_ProductChoice.MakeSelection then
        local previous = ctx.state().account
        local account = {}
        for key, value in pairs(previous) do account[key] = value end
        account.productChoices = { { id = 7, products = { { id = 9, name = "Reward" } } } }
        action("incoming-product-choice", ctx.state, { account = account })
        action("select-product-choice", C_ProductChoice.MakeSelection, 7, 9)
        action("restore-account-after-product-choice", ctx.state, { account = previous })
    end
    if C_TransmogSets and C_TransmogSets.SetIsFavorite then
        action("incoming-transmog-set", ctx.state, { transmog = { sets = { [2] = { name = "Trail Set" } } } })
        action("favorite-transmog-set", C_TransmogSets.SetIsFavorite, 2, true)
    end
    if C_EventScheduler and C_EventScheduler.RequestEvents then
        action("incoming-scheduled-event-response", ctx.state, { eventScheduler = { response = { scheduled = {} } } })
        action("request-scheduled-events", C_EventScheduler.RequestEvents)
    end
    if interface == 16001 and C_RecentAllies and C_RecentAllies.TryRequestRecentAlliesData then
        local previous = ctx.state().account
        local account = {}
        for key, value in pairs(previous) do account[key] = value end
        account.allies = { enabled = true, ready = false, rows = {
            { characterData = { guid = "Player-1-000001AA", fullName = "Ally-East" }, stateData = {}, interactionData = {} },
        } }
        action("incoming-recent-allies", ctx.state, { account = account })
        action("request-recent-allies", C_RecentAllies.TryRequestRecentAlliesData)
        action("set-recent-ally-note", C_RecentAllies.SetRecentAllyNote, "Player-1-000001AA", "Dungeon ally")
        action("restore-account-after-recent-allies", ctx.state, { account = previous })
    end
    if C_QuestChoice and C_QuestChoice.CloseQuestChoice then
        action("incoming-quest-choice", ctx.state, { questChoice = { question = "Choose your route", options = {
            { id = 5, text = "Take the road" },
        } } })
        action("close-quest-choice", C_QuestChoice.CloseQuestChoice)
    end
    if PostAuction and ClickAuctionSellItemButton and CancelSell then
        change("incoming-multisell-stock", { money = 100, bags = { [0] = { slots = {
            [1] = { id = 81, name = "Cloth", count = 6, price = 12, pricePerUnit = 2 },
        } } } })
        action("incoming-multisell-deposit", ctx.state, { auctions = { open = true, deposits = { [81] = { 2 } } } })
        action("pick-up-auction-stack", C_Container.PickupContainerItem, 0, 1)
        action("select-auction-stack", ClickAuctionSellItemButton, nil, "LeftButton")
        action("post-auction-stacks", PostAuction, 10, 30, 1, 2, 3)
        action("cancel-auction-stacks", CancelSell)
    end
    action("request-quit", Quit)
    action("cancel-quit", CancelLogout)
    do
        local previous = ctx.character().social or {}
        local club = { clubId = 8, clubType = 1, name = "Survey",
            members = { { memberId = 3, name = "Scout", presence = 3 } } }
        local social = { clubsEnabled = true, clubs = { club }, finder = { enabled = true } }
        change("incoming-club-list-pending", { social = { clubsEnabled = true, clubsPending = true } })
        social.clubAvatars = {}
        change("incoming-initial-club-list", { social = social })
        social.clubAvatars[Enum.ClubType.Character] = { 7 }
        club.members[1].presence = 1
        club.members[2] = { memberId = 4, name = "Guide", presence = 1 }
        change("incoming-community-roster-change", { social = social })
        social.clubInvites = { { invitationId = 71, club = { clubId = 9, name = "Visitors", clubType = 1 },
            inviter = { memberId = 5, name = "Guide" }, leaders = {} } }
        change("incoming-community-invitation", { social = social })
        social.clubs = {}
        social.clubRemovalReasons = { [8] = 1 }
        social.finder.enabled = false
        change("incoming-community-removal-and-finder-status", { social = social })
        change("restore-social-after-community-refreshes", { social = previous })
    end
    do
        local previous = ctx.state()
        action("incoming-chat-online", ctx.state, { chat = { connected = true } })
        action("incoming-chat-disconnect", ctx.state, { chat = { connected = false, isInitialMessage = true } })
        action("incoming-chat-reconnect", ctx.state, { chat = { connected = true } })
        action("restore-chat", ctx.state, { chat = previous.chat })
        if interface == 16001 then
            action("incoming-regional-online", ctx.state, { social = { regionalDisabled = false } })
            action("incoming-regional-offline", ctx.state, { social = { regionalDisabled = true } })
            action("restore-regional-chat", ctx.state, { social = previous.social })
        end
    end
    do
        local t = C_TransmogCollection
        action("create-custom-set", t.NewCustomSet, "Travel", 1, {})
        local id = t.GetCustomSets()[1]
        action("rename-custom-set", t.RenameCustomSet, id, "Trail")
        action("modify-custom-set", t.ModifyCustomSet, id, { [1] = { appearanceID = 3 } })
        action("delete-custom-set", t.DeleteCustomSet, id)
        local maps = { [1411] = { digSites = {} } }
        change("incoming-collection-baseline", { location = { maps = maps } })
        maps[1411].digSites[1] = { researchSiteID = 7 }
        change("incoming-dig-sites", { location = { maps = maps } })
    end
    change("incoming-target-live", { target = { name = "Scout", guid = "Creature-0-0-0-0-1-0000000001" } })
    change("incoming-target-died", { target = { name = "Scout", guid = "Creature-0-0-0-0-1-0000000001", dead = true, health = 0 } })
    change("incoming-target-clear", { target = false })
    change("incoming-loot-toasts", { lootNotifications = {
        toast = { typeIdentifier = "item", itemLink = "item:2589", quantity = 2, specID = 71,
            sex = 3, personalLootToast = false, toastMethod = 4, lessAwesome = true, upgraded = false, corrupted = true },
        upgradeToast = { itemLink = "item:2592", quantity = 3, specID = 72,
            sex = 2, baseQuality = 4, personalLootToast = true, lessAwesome = false },
        pvpFactionToast = { typeIdentifier = "currency", itemLink = "currency:1", quantity = 5,
            specID = 73, sex = 2, personalLootToast = true, lessAwesome = false },
        ratedPvpRewardToast = { typeIdentifier = "item", itemLink = "item:4306", quantity = 6,
            specID = 74, sex = 3, personalLootToast = false, lessAwesome = true },
        legendaryToast = { itemLink = "item:19019" },
    } })
    do
        local state = ctx.character()
        state.equipment[5] = { id = 920, bound = false, tradeable = true }
        state.bags[0] = { slots = {
            { id = 921, confirmEvent = "USE_NO_REFUND_CONFIRM", purchase = { refundSeconds = 30, money = 4 } },
            { id = 922, confirmEvent = "USE_BIND_CONFIRM" },
            { id = 923, confirmEvent = "CONFIRM_BEFORE_USE" },
            { id = 924, bound = true, tradeable = true, sellPrice = 6 },
        } }
        change("incoming-item-prompt-setup", { merchant = false, equipment = state.equipment, bags = state.bags })
        local location = ItemLocation:CreateFromEquipmentSlot(5)
        action("incoming-item-bind-enchant", ctx.state, { itemPrompt = { location = location, event = "BIND_ENCHANT", enchantID = 82 } })
        action("item-bind-enchant-confirm", C_Item.BindEnchant)
        action("incoming-item-replace-enchant", ctx.state, { itemPrompt = { location = location, event = "REPLACE_ENCHANT",
            existing = "Old", replacement = "New", enchantID = 83 } })
        action("item-replace-enchant-confirm", C_Item.ReplaceEnchant)
        if C_Item.ReplaceTradeskillEnchant then
            action("incoming-item-replace-tradeskill-enchant", ctx.state, { itemPrompt = { location = location, event = "REPLACE_TRADESKILL_ENCHANT",
                existing = "Old", replacement = "New", enchantID = 84 } })
            action("item-replace-tradeskill-enchant-confirm", C_Item.ReplaceTradeskillEnchant)
        end
        action("incoming-item-end-bound-tradeable", ctx.state, { itemPrompt = { location = location, event = "END_BOUND_TRADEABLE", reason = "gem" } })
        action("item-end-bound-tradeable-confirm", C_Item.EndBoundTradeable, "gem")
        action("item-use-no-refund", C_Container.UseContainerItem, 0, 1)
        action("item-use-no-refund-confirm", C_Item.ConfirmNoRefundOnUse)
        action("item-use-bind", C_Container.UseContainerItem, 0, 2)
        action("item-use-bind-confirm", C_Item.ConfirmBindOnUse)
        action("item-confirm-before-use", C_Container.UseContainerItem, 0, 3)
        action("item-confirm-before-use-confirm", C_Item.ConfirmOnUse)
        change("incoming-item-merchant-open", { merchant = {} })
        action("item-merchant-remove-trade-timer", C_Container.UseContainerItem, 0, 4)
        action("item-merchant-remove-trade-timer-confirm", SellCursorItem)
        change("incoming-item-merchant-close", { merchant = false })
    end
    change("incoming-gossip-code-prompt", { gossip = {
        options = { { name = "Unlock", gossipOptionID = 42 } }, codePromptID = 42,
    } })
    change("incoming-gossip-code-withdrawn", { gossip = {} })
    do
        local location = ctx.character().location
        local map = { gossipPoi = { id = 8, name = "Post", position = { x = 0.25, y = 0.5 } } }
        change("incoming-gossip-map-pin", { location = { maps = { [17] = map } } })
        change("incoming-gossip-map-pin-removed", { location = location or false })
    end
    do
        local giver = ctx.character().questgiver
        local quest = { id = 77, title = "Supplies", rewards = { { id = 312, name = "Old reward" } } }
        change("incoming-quest-offer-for-item-refresh", { questgiver = { available = { quest } } })
        action("select-quest-for-item-refresh", SelectAvailableQuest, 1)
        quest.rewards[1].name = "New reward"
        change("incoming-quest-offer-item-change", { questgiver = { available = { quest }, current = quest } })
        change("incoming-restore-quest-offer-after-item-refresh", { questgiver = giver or false })
    end
    do
        change("incoming-inbox-removal-setup", { mail = { { subject = "Return" }, { subject = "Delete", canDelete = true } } })
        action("inbox-delete", DeleteInboxItem, 2)
        action("inbox-return", ReturnInboxItem, 1)
        change("incoming-inbox-removal-close", { mail = false })
        local bags = ctx.character().bags
        bags[1] = { slots = { 2589 }, openRequested = true }
        change("incoming-held-bag-open-request", { bags = bags })
        action("held-bag-close", CloseBag, 1)
        action("incoming-auction-disabled", ctx.state, { auctions = { open = true, disabled = true } })
        action("incoming-auction-delivery-delay", ctx.state, { auctions = { open = true, purchasedItemDeliveryDelay = 0, cancelledItemDeliveryDelay = 60 } })
        action("incoming-auction-delivery-close", ctx.state, { auctions = false })
    end
    change("incoming-battlemaster-show-with-vehicles", { pvp = {
        battlemasterIndex = 1, battlegrounds = { { id = 12, name = "Gulch", instances = { 21 } } },
        vehicles = { [1411] = { { x = .3, y = .4, isAlive = true, name = "Cart" } } },
    } })
    change("incoming-battlemaster-closed", { pvp = {
        warGameInvite = { challenger = "Rival", mapName = "Gulch", timeout = 2, tournamentRules = false },
    } })
    action("incoming-war-game-invite-expired", ctx.advance, 2)
    change("incoming-cemetery-list-from-gossip", { location = { mapID = 1411, cemeteryListFromGossip = true,
        maps = { [1411] = { graveyards = {
            { graveyardID = 40, position = { x = .1, y = .2 }, name = "North", isGraveyardSelectable = true },
        } } },
    } })
    do
        local function traitSnapshot(enabled)
            return { traits = { configs = { [12] = {
                nodes = { [44] = { ID = 44, isAvailable = enabled } },
                subTrees = { [45] = { isActive = enabled } },
                conditions = { [46] = { isMet = enabled } },
            } }, entries = { [47] = { definitionID = enabled and 50 or 51 } } } }
        end
        change("incoming-seed-trait-config", traitSnapshot(true))
        change("incoming-update-trait-config", traitSnapshot(false))
        change("incoming-pending-talent-wipe", { talents = {
            wipePending = true, wipeCost = 100, wipeRespecType = 0, masterInRange = true,
        } })
    end
    action("incoming-token-market-setup", ctx.state, { tokenMarket = {
        enabled = true, displayInAH = true, pollTimeSeconds = 45, price = 100,
        result = LE_TOKEN_RESULT_SUCCESS, distributionResult = LE_TOKEN_RESULT_SUCCESS,
    } })
    action("token-market-price", C_WowTokenPublic.UpdateMarketPrice)
    action("token-listed-distributions", C_WowTokenPublic.UpdateListedAuctionableTokens)
    action("request-token-confirmation", C_WowTokenPublic.BuyToken)
    action("incoming-token-market-status", ctx.state, { tokenMarket = {
        enabled = true, displayInAH = true, pollTimeSeconds = 60, statusChanged = true,
    } })
    action("incoming-token-market-reset", ctx.state, { tokenMarket = false })
    change("incoming-pending-group-invite", {group = {members = {{name = "Scout"}}, player = {leader = true}, confirmations = {
        {id = 17, name = "Guest", guid = "Player-1-17", confirmationType = LE_INVITE_CONFIRMATION_REQUEST},
    }}})
    change("incoming-instance-boot-lock", {lockouts = {boot = 61, pending = {duration = 20}}})
    change("incoming-instance-lock-warning", {lockouts = {pending = {duration = 20, enforceTime = false}}})
    change("incoming-instance-lock-cleared", {lockouts = false})
    if interface == 16001 then
        action("incoming-quest-sync-joined", ctx.state, {questSession = {exists = true, joined = true}})
        action("quest-sync-convert-raid", C_PartyInfo.ConvertToRaid)
        action("incoming-quest-sync-clear", ctx.state, {questSession = {}})
    end
    change("incoming-group-cleared", {group = false})
    do
        action("incoming-regional-chat-disabled-alert", ctx.state, { incomingChat = { distribution = "ALERT_REGIONAL_CHAT_DISABLED" } })
        action("incoming-chat-suppressed", ctx.state, { incomingChat = { distribution = "NOTIFY_CHAT_SUPPRESSED" } })
        if interface == 16001 then
            action("incoming-regional-chat-send-failed", ctx.state, { incomingChat = { distribution = "CHAT_REGIONAL_SEND_FAILED" } })
            action("incoming-age-restriction-alert", ctx.state, { incomingChat = { distribution = "ALERT_AGE_VERIFICATION_RESTRICTED" } })
        end
    end
    do
        local notices = Enum.AuctionHouseNotification
        action("incoming-auction-notification", ctx.state, { auctions = { notices = {
            notification = notices.BidPlaced,
            formatted = { notification = notices.AuctionSold, text = "Linen Cloth", auctionID = 42 },
        } } })
        action("incoming-auction-notification-without-id", ctx.state, { auctions = { notices = {
            formatted = { notification = notices.AuctionOutbid, text = "Linen Cloth" },
        } } })
        action("incoming-auction-commodity-won", ctx.state, { auctions = { notices = {
            commodityWon = { commodityName = "Copper Ore", commodityQuantity = 3 },
        } } })
        action("incoming-auction-error", ctx.state, { auctions = { notices = { error = Enum.AuctionHouseError.NotEnoughMoney } } })
        action("incoming-auction-status", ctx.state, { auctions = { notices = {
            newBidID = 91, expiredID = 92, scriptDeprecated = true,
        } } })
        if C_AuctionHouse and C_AuctionHouse.SendBrowseQuery then
            action("incoming-auction-query-errors", ctx.state, { auctions = { dropNextQuery = true, failNextBrowse = true } })
            action("auction-dropped-query", C_AuctionHouse.SendBrowseQuery, {})
            action("auction-failed-browse", C_AuctionHouse.SendBrowseQuery, {})
        end
        action("incoming-auction-notices-clear", ctx.state, { auctions = false })
    end
    do
        local previous, account = ctx.state().account, {}
        for key, value in pairs(previous) do account[key] = value end
        account.save = { enabled = true }
        action("incoming-account-save-enabled", ctx.state, { account = account })
        action("start-account-save", C_AccountServices.SaveAccountData)
        account.save = { enabled = true, locked = true, result = Enum.AccountExportResult.Success,
            outputFolderPath = "out", outputFilePath = "out/result" }
        action("incoming-account-save-complete", ctx.state, { account = account })
        action("incoming-account-save-reset", ctx.state, { account = previous })
    end
    do
        local store = C_AccountStore
        action("incoming-account-store", ctx.state, { accountStore = {
            stores = { [3] = { state = Enum.AccountStoreState.Available, currencyID = 1, categoryIDs = { 4 } } },
            categories = { [4] = { itemIDs = { 8 } } }, items = { [8] = { price = 5, currencyID = 1 } },
            currencies = { [1] = { amount = 12 } }, refundSeconds = 60,
        } })
        action("refresh-account-store", store.RequestStoreFrontInfoUpdate, 3)
        action("purchase-store-item", store.BeginPurchase, 8)
        action("repeat-store-purchase", store.BeginPurchase, 8)
        action("refund-store-item", store.RefundItem, 8)
        action("clear-account-store", ctx.state, { accountStore = false })
    end
    if C_Garrison and C_Garrison.IsAtGarrisonMissionNPC then
        local g = C_Garrison
        action("garrison-result-fixtures", ctx.state, { garrison = {
            architectOpen = true, tradeskillOpen = true, currentTreeID = 40, recruiter = { open = true },
            sites = { [2] = {
                canUpgrade = true,
                plots = { { id = 1, size = 2 }, { id = 2, size = 2 } },
                blueprints = { { buildingID = 11, size = 2, name = "Mill", rank = 1, buildTime = 1 } },
                specs = { [3] = { name = "Milling" } },
            } },
            followers = { { followerID = "a", followerTypeID = 1, health = 2, maxHealth = 10, iLevel = 600 } },
            followerSpell = { itemLevelUpgrade = 5 },
            missions = { { missionID = 7, followerTypeID = 1, canBeCompleted = true, success = true,
                bonusRollSuccess = true } },
        } })
        action("garrison-upgrade-eligibility", g.RequestGarrisonUpgradeable, 1)
        action("garrison-start-building", g.PlaceBuilding, 1, 11)
        action("garrison-construction-finished", ctx.advance, 1)
        action("garrison-activate-building", g.SetBuildingActive, 1)
        action("garrison-building-specialization", g.SetBuildingSpecialization, 1, 3)
        action("garrison-start-second-building", g.PlaceBuilding, 2, 11)
        action("garrison-cancel-construction", g.CancelConstruction, 2)
        action("garrison-heal-follower", g.RushHealFollower, "a")
        action("garrison-upgrade-follower", g.CastSpellOnFollower, "a")
        action("garrison-complete-mission", g.MarkMissionComplete, 7)
        action("garrison-open-mission-chest", g.MissionBonusRoll, 7)
        action("garrison-close-architect", g.CloseArchitect)
        action("garrison-close-recruiter", g.CloseRecruitmentNPC)
        action("garrison-close-tradeskill", g.CloseGarrisonTradeskillNPC)
        action("garrison-close-talent", g.CloseTalentNPC)
        action("garrison-result-fixtures-clear", ctx.state, { garrison = false })
    end
    if interface == 16001 then
        local kinds = Enum.PlayerInteractionType
        action("incoming-power-list", ctx.state, { runeforge = { powers = {} } })
        action("incoming-power-learned", ctx.state, { runeforge = {
            powers = { [7] = { name = "Example", state = Enum.RuneforgePowerState.Available } }, newPowerID = 7,
        } })
        change("incoming-open-runeforge", { interaction = { type = kinds.LegendaryCrafting, runeforgeIsUpgrade = false } })
        action("close-runeforge", C_LegendaryCrafting.CloseRuneforgeInteraction)
        change("incoming-open-runeforge-upgrade", { interaction = { type = kinds.LegendaryCrafting, runeforgeIsUpgrade = true } })
        change("incoming-leave-runeforge", { interaction = false })
        local traits = ctx.character().traits
        traits.covenantPreviews = { [7] = { covenantName = "Example", fromPlayerChoice = true } }
        change("incoming-open-covenant-preview", { traits = traits,
            interaction = { type = kinds.CovenantPreview, playerChoiceResponseID = 7 } })
        action("close-covenant-preview", C_CovenantPreview.CloseFromUI)
        change("incoming-open-island-queue", { interaction = { type = kinds.IslandQueue } })
        action("close-island-queue", C_IslandsQueue.CloseIslandsQueueScreen)
    end
    action("incoming-widget-display", ctx.state, { genericWidgetDisplay = {
        frameWidth = 500, frameHeight = 200, uiWidgetSetID = 22, title = "Completed",
        extraButtonText = "Details", closeButtonText = "Done",
    } })
    action("acknowledge-widget", C_GenericWidgetDisplay.Acknowledge)
    if C_WeeklyRewards and C_WeeklyRewards.OnUIInteract then
        action("incoming-weekly-chest", ctx.state, { challenge = { maps = { [375] = { mapID = 2290 } },
            weekly = { interaction = true, available = true, activities = {
                { id = 7, claimID = 80, rewards = { { id = 12 } } },
            } },
        } })
        action("request-map-list", C_MythicPlus.RequestMapInfo)
        action("request-map-leaders", C_ChallengeMode.RequestLeaders, 375)
        action("generate-weekly-rewards", C_WeeklyRewards.OnUIInteract)
        action("claim-weekly-reward", C_WeeklyRewards.ClaimReward, 80)
        action("leave-weekly-chest", C_WeeklyRewards.CloseInteraction)
    end
    if C_MythicPlus and C_MythicPlus.RequestCurrentAffixes then
        action("request-current-affixes", C_MythicPlus.RequestCurrentAffixes)
    end
    if C_WarbandScene and C_WarbandScene.SetFavorite then
        local previous, account = ctx.state().account, {}
        for key, value in pairs(previous) do account[key] = value end
        account.warbandScenes = { entries = { [4] = { name = "Camp", quality = 2, owned = true } } }
        action("incoming-owned-scene", ctx.state, { account = account })
        account.warbandScenes.entries[6] = { name = "Grove", quality = 2, owned = true }
        action("incoming-scene-unlock", ctx.state, { account = account })
        action("favorite-owned-scene", C_WarbandScene.SetFavorite, 4, true)
        action("restore-account-after-scene", ctx.state, { account = previous })
    end
    if C_PerksProgram and C_PerksProgram.RequestPendingChestRewards then
        action("incoming-chest-rewards", ctx.state, { perks = { pendingRewards = { { rewardAmount = 10 } } } })
        action("request-chest-rewards", C_PerksProgram.RequestPendingChestRewards)
    end
    if interface == 16001 then
        action("incoming-mentor", ctx.state, { mentorship = { status = Enum.PlayerMentorshipStatus.Mentor } })
        action("incoming-instance-leaver", ctx.state, { instanceLeaver = true })
        action("incoming-instance-leaver-cleared", ctx.state, { instanceLeaver = false })
        action("incoming-tutorial-departure", ctx.state, { tutorialArea = "leaving" })
        action("return-to-tutorial", C_Tutorial.ReturnToTutorialArea)
        local tracking = {}
        for key, value in pairs(ctx.state().contentTracking) do tracking[key] = value end
        tracking.entries, tracking.targets = {}, {}
        action("incoming-tracking-catalogs", ctx.state, { contentTracking = tracking })
        tracking.entries = { [Enum.ContentTrackingType.Appearance] = { [7] = { title = "Cloak" } } }
        tracking.targets = { [Enum.ContentTrackingTargetType.Achievement] = { [9] = { text = "Explore" } } }
        action("incoming-tracking-metadata", ctx.state, { contentTracking = tracking })
        tracking.enabled = false
        action("incoming-tracking-disabled", ctx.state, { contentTracking = tracking })
    end
    do
        local shop = C_CatalogShop
        action("catalog-shop-reset", ctx.state, { catalogShop = false })
        action("catalog-shop-open-disabled", shop.OpenCatalogShopInteractionFromShop)
        action("catalog-shop-refresh-unknown-balance", shop.RefreshVirtualCurrencyBalance, "TEST")
        action("catalog-shop-refund-disabled", shop.BulkRefundDecors, { "Decor-1" })
    end
    if C_PerksProgram and C_PerksProgram.RequestRefund then
        action("perks-refund-closed-vendor", C_PerksProgram.RequestRefund, 1)
    end
    do
        local token = C_WowTokenPublic
        action("token-buy-disabled", token.BuyToken)
    end
    do
        local services = C_CharacterServices
        action("incoming-character-service-distribution", ctx.state, { characterServices = {
            distributions = { { serviceType = 7, amount = 1, storeError = 4 } },
        } })
        action("validate-character-service-assignment", services.AssignNameChangeDistribution,
            "Player-1", "Scout", "", true, 7)
        action("character-service-distribution-reset", ctx.state, { characterServices = false })
    end
    if C_PhotoSharing and C_PhotoSharing.UploadPhotoToService and not C_PhotoSharing.IsEnabled() then
        action("photo-sharing-disabled-upload", C_PhotoSharing.UploadPhotoToService, "", "")
    end
    if C_Soulbinds and C_Soulbinds.SelectNode then
        local s = C_Soulbinds
        local nodes, tx = Enum.SoulbindNodeState, Enum.SoulbindConduitTransactionType
        action("soulbind-forge-fixture", ctx.state, { progression = { soulbindForge = true,
            conduits = { [2] = { conduitType = 0, conduitRank = 4 } },
            soulbinds = { [7] = { tree = { editable = true, nodes = {
                { ID = 11, row = 2, state = nodes.Selected, conduitType = 0, conduitID = 2, conduitRank = 4 },
                { ID = 12, row = 2, state = nodes.Selectable, conduitType = 0 },
            } } } },
        } })
        action("soulbind-select-branch", s.SelectNode, 12)
        action("soulbind-queue-removal", s.ModifyNode, 11, 2, tx.Uninstall)
        action("soulbind-queue-install", s.ModifyNode, 12, 2, tx.Install)
        action("soulbind-commit", s.CommitPendingConduitsInSoulbind, 7)
        action("soulbind-close-forge", s.CloseUI)
    end
    if C_AzeriteEssence and C_AzeriteEssence.SetPendingActivationEssence then
        local e = C_AzeriteEssence
        action("incoming-essence-forge-fixture", ctx.state, { azerite = { atForge = true,
            essences = { { ID = 7, unlocked = true, valid = true }, { ID = 8, unlocked = true, valid = false } },
            milestones = { { ID = 40, slot = 0, unlocked = true } },
        } })
        action("essence-pending", e.SetPendingActivationEssence, 7)
        action("essence-clear-pending", e.ClearPendingActivationEssence)
        action("essence-activation-rejected", e.ActivateEssence, 8, 40)
        action("essence-close-forge", e.CloseForge)
    end
    do
        local social, voice = ctx.character().social, ctx.state().voice
        change("incoming-club-error", { social = { clubsEnabled = true, clubError = {
            action = Enum.ClubActionType.ErrorClubActionRedeemTicket,
            error = Enum.ClubErrorType.ErrorCommunitiesUnknownTicket, clubType = Enum.ClubType.BattleNet,
        } } })
        change("incoming-mute-list", { social = { muteList = { Scout = true } } })
        change("incoming-social-reset", { social = social or {} })
        local state = {}
        for key, value in pairs(voice) do state[key] = value end
        state.error = { platformCode = -24, statusCode = Enum.VoiceChatStatusCode.ProxyConnectionTimeOut }
        action("incoming-voice-error", ctx.state, { voice = state })
        action("incoming-voice-reset", ctx.state, { voice = voice })
    end
    action("incoming-token-redeem-frame", ctx.state, { tokenMarket = { redeemFrameShow = true } })
    action("incoming-token-redeem-game-time", ctx.state, { tokenMarket = { redeemGameTimeUpdated = true, minutesRemaining = 30 } })
    action("incoming-token-redeem-balance", ctx.state, { tokenMarket = { redeemBalanceUpdated = true, balanceAmount = 15 } })
    action("incoming-token-redeem-confirmation", ctx.state, { tokenMarket = { redeemConfirmChoice = 1 } })
    action("incoming-token-redeem-result", ctx.state, { tokenMarket = { redeemResult = { result = LE_TOKEN_RESULT_SUCCESS, choiceType = 1 } } })
    action("incoming-token-sell-setup", ctx.state, { tokenMarket = { enabled = true, guaranteedPrice = 75 } })
    action("token-sell-confirmation", C_WowTokenUI.StartTokenSell, "Item-1")
    action("incoming-token-auction-sold", ctx.state, { tokenMarket = { auctionSold = true } })
    action("incoming-token-notices-reset", ctx.state, { tokenMarket = false })
    if C_Garrison and C_Garrison.IsAtGarrisonMissionNPC then
        local follower = { followerID = "A", followerTypeID = 1, durability = 3,
            xp = 90, level = 99, quality = 2, xpEarned = 100 }
        local mission = { missionID = 7, rewardsByID = {} }
        local garrison = {
            architectOpen = true, architectFollowerTypeID = 1, shipyardNPCFollowerTypeID = 2,
            recruiter = { open = true, followerTypeID = 1 }, currentTreeID = 40, talentGarrisonTypeID = 3,
            sites = { [2] = { invasionAvailable = true } }, followers = { follower }, missions = { mission },
        }
        action("incoming-garrison-interactions", ctx.state, { garrison = garrison })
        follower.durability, follower.xp, follower.level, follower.xpEarned = 2, 10, 100, 120
        mission.rewardsByID["M-1"] = { { itemID = 42, quantity = 3 } }
        action("incoming-garrison-progression-and-rewards", ctx.state, { garrison = garrison })
        action("incoming-garrison-interactions-closed", ctx.state, { garrison = false })
    end
    action("enable-taxi-benchmark", SetTaxiBenchmarkMode, true)
    action("disable-taxi-benchmark", SetTaxiBenchmarkMode, false)
    action("enable-low-level-raid", SetAllowLowLevelRaid, true)
    action("disable-low-level-raid", SetAllowLowLevelRaid, false)
    change("incoming-daily-instance", { instance = { name = "Keep", type = "party", instanceID = 123,
        dailyResetSeconds = 60, differentFromParty = true }, group = { members = { { name = "Scout" } } } })
    change("incoming-raid-instance", { instance = { name = "Hall", type = "raid", instanceID = 124,
        raidReset = { seconds = 93799, locked = true, extended = true } }, group = false })
    action("incoming-adventure-map-open", ctx.state, { adventureMap = { followerTypeID = 3, mapID = 91 } })
    if C_AdventureMap then
        action("incoming-adventure-insets", ctx.state, { adventureMap = { mapID = 91,
            insets = { { mapID = 17, title = "Fort" } } } })
        local offer = { id = 7, title = "Scout", adventure = true }
        change("incoming-adventure-offers", { questgiver = { available = { offer } } })
        offer.description = "Scout the fort."
        change("incoming-adventure-quest-details", { questgiver = { available = { offer } } })
    end
    action("incoming-adventure-map-close", ctx.state, { adventureMap = false })
    local journalLoot = { itemID = 29 }
    local journal = { instanceID = 5, difficulty = 2,
        tiers = { { instances = { { id = 5, loot = { journalLoot } } } } } }
    change("incoming-journal-catalog", { journal = journal })
    action("journal-difficulty", EJ_SetDifficulty, 3)
    journal.difficulty = 3
    journalLoot.name, journalLoot.link = "Ring", "item:29"
    change("incoming-journal-loot-data", { journal = journal })
    if C_AdventureMap then
        change("incoming-archaeology-final-find", { location = { archaeologyFind = {
            numFindsCompleted = 3, totalFinds = 3, researchBranchID = 12,
        } } })
    end
    do
        local azerite = { location = { equipmentSlotIndex = 2 }, itemID = 158075, enabled = false,
            essences = { { ID = 7, rank = 1 } } }
        action("incoming-azerite-before", ctx.state, { azerite = azerite })
        azerite.enabled, azerite.atForge = true, true
        azerite.essences[1].rank = 2
        azerite.lootedEmpoweredItemLink = "item:92"
        action("incoming-azerite-changes", ctx.state, { azerite = azerite })
        action("incoming-azerite-reset", ctx.state, { azerite = false })
        local dyes = { categories = { { ID = 1, name = "Cool" } },
            colors = { { ID = 2, dyeColorCategoryID = 1, numOwned = 0 } } }
        action("incoming-dye-catalog", ctx.state, { dyes = dyes })
        dyes.categories[1].name, dyes.colors[1].numOwned = "Warm", 2
        action("incoming-dye-changes", ctx.state, { dyes = dyes })
        action("incoming-dye-reset", ctx.state, { dyes = false })
    end
    do
        local blackMarket = ctx.state().blackMarket
        action("incoming-black-market-open", ctx.state, { blackMarket = { open = true,
            items = { { marketID = 7, itemID = 2589 } } } })
        action("incoming-black-market-bid-notices", ctx.state, { blackMarket = { open = true,
            items = { { marketID = 7, itemID = 2589 } }, notices = {
                outbid = { marketID = 7, itemID = 2589 }, won = { marketID = 8, itemID = 6948 },
            } } })
        action("incoming-black-market-unavailable", ctx.state, { blackMarket = { notices = { unavailable = true } } })
        action("incoming-black-market-reset", ctx.state, { blackMarket = blackMarket })
    end
    if C_AuctionHouse and C_AuctionHouse.GetItemKeyInfo then
        local auctions = ctx.state().auctions
        action("incoming-auction-item-key-info", ctx.state, { auctions = {
            rows = { { itemID = 2589, auctionID = 1, itemKeyInfo = { itemName = "Linen Cloth" } } },
            notices = { itemKeyInfoReceivedID = 2589 },
        } })
        action("incoming-auction-item-key-info-reset", ctx.state, { auctions = auctions })
    end
    action("camp", Logout)
    action("cancel-camp", CancelLogout)
    local old = ctx.ns
    ctx.reload()
    collect("logout", old)
    collect("reload", ctx.ns)
end
local result = Runner.run({ toc = "tests/fixtures/EventProbe/EventProbe.toc", level = 9, uncachedItems = { 6948 },
    steps = { { hook = "exercise" } } }, { interface = interface, hooks = { exercise = exercise } })
for _, step in ipairs(result.steps) do assert(step.ok, step.detail) end
assert(result.ok and #result.handledErrors == 0 and result.interface == interface and #rows > 0, "event probe failed")
for _, row in ipairs(rows) do write(row) end
