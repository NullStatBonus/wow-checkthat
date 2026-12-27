# CheckThat — Level 9 fixture notes

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](images/banner.png)

**[Overview](../README.md)** · **[Quick Start](getting-started.md)** · **[Settings & Setup](settings.md)** · **[Commands](commands.md)** · **[FAQ & Troubleshooting](faq.md)** · **[Changelog](../CHANGELOG.md)**

---

Use these optional fixtures when an addon test needs specific client state or callbacks. See [Test your addon’s Lua](addon-tests.md) for the `ctx` API and [Verify an addon](verification.md) for the evidence gates.

[UI layout, widgets and input](#ui-layout-widgets-and-input) · [Player, combat, spells and companions](#player-combat-spells-and-companions) · [Map, quests and progression](#map-quests-and-progression) · [Groups, instances and PvP](#groups-instances-and-pvp) · [Inventory, trade and services](#inventory-trade-and-services) · [Chat, social and account](#chat-social-and-account) · [UI source, security and reload](#ui-source-security-and-reload)

## UI layout, widgets and input

At level 9, register a panel with `RegisterUIPanel` and show it before testing `UpdateUIPanelPositions`. Set the screen size in the character fixture when a test depends on available space. Check both the frame anchor and the slot from `GetUIPanel`. A panel can lose its slot when another panel needs the space.

At level 9, advance the fixture clock before inspecting fades or synchronized flashes. For chat completion, send Escape with suggestions open and check that the draft survives. Supply focus and typing events explicitly. For nameplates, reuse the frame with a second unit and check that its display flags change.

At level 9, inspect anchors after a layout change and advance time before checking a smoothed bar. Test flyout closure by hiding the popup. For a cancellable scene, set both `cinematic.scene` and `cinematic.canBeCancelled` to true in the character fixture. Check the resulting state separately from native playback.

At level 9, use `UnitPopupManager:GetMenu("SELF")` and `AssembleMenuEntries` to check menu order. A menu entry can exist even when the client hides it. Verify visibility and protected actions in game.

At level 9, test a map provider by adding it to a map and asserting the state your callbacks change. Empty client extension points only supply a place to attach code. Check pin ownership and frame levels separately from visual overlap. For spell alerts, change the action slot and check both the active alert type and the old overlay. For help tips, check acknowledgements before and after hiding the target. Confirm actual placement and animation in game.

At level 9, test settings and menus through their callbacks. Check the selected value and menu owner after a response. For sliders, check formatted labels and the first and last interaction events. For scroll lists, register the table builder before setting the provider. Flush the provider and insert a new row to check that released rows stay out of the list. Use a tree provider for `ScrollUtil.AlternateDataValue`. On Forever, fire `GAME_PAD_CONNECTED` without arguments and `INPUT_DEVICE_INTERFACE_TRANSITION` with the new and previous interface types. Use in-game evidence for actual device switching, native layout and persistent bindings.

On Forever, create an `AuraContainer` with `CustomAuraContainerTemplate`. Set its unit, add groups or slots, enable it and advance the clock. Seed `ctx.character` with auras and fire `UNIT_AURA` with the unit and an update table when simulating an update. Count shown buttons separately from allocated frames. A group starts with ten allocated buttons even if it displays one. Verify visual layout and private aura behavior in game.

At level 9, check panel state after `ToggleCharacter`, `ToggleFriendsFrame`, `ToggleQuestLog` and bag actions. Seed equipped bags and quests with `ctx.character`. Check `IsBagOpen(id)` by truthiness because Era returns a frame index or nil and Forever returns a boolean. For gossip selection, set `GossipFrame.gossipOptions = C_GossipInfo.GetOptions()`, show the frame and call `SelectGossipOption(row)` with a one-based display row. Inspect the selected option ID in character state. These checks do not verify native layout or item-button clicks.

On Forever at level 9, `ctx.fire("FRAME_MANAGER_UPDATE_FRAME", Enum.UIFrameType.InterruptTutorial, true)` sets the simulated visibility before listeners run. Use `false` to hide the frame. Visibility starts false for each type. With Blizzard UI source loaded, `ctx.fire("FRAME_MANAGER_UPDATE_ALL")` refreshes registered frames from that state.

At level 9, use `AlertFrame` and its alert systems to test queue limits, priority and frame reuse. Deliver `VARIABLES_LOADED` and `PLAYER_ENTERING_WORLD` if your fixture has not done so. On Forever, call `ctx.advance(0.1)` to render and run the next frame’s callback. An earlier explicit `ctx.fire("FIRST_FRAME_RENDERED")` consumes the automatic notification. Supply the records the alert reads, then inspect the frame from `alertFramePool:EnumerateActive()`. A missing achievement record or setup callback lowers confidence at display time. A queued alert alone does not prove display.

For popup tests, register an addon dialog with `StaticPopup_AddDefinition`. Use `StaticPopup_CheckQueuedDialogs()` to advance the queue after the previous dialog closes. Advance the fake clock to test timeouts and delayed buttons. Assert the callback result as well as visibility.

At level 9, `ctx.state({colorOverrides={[Enum.ColorOverride.ItemQualityPoor]={0,1,0}}})` replaces the RGB map and reports changed keys on both clients. Pass `colorOverrides=false` for a single reset of a nonempty map. Only Forever exposes `C_ColorOverrides`.

At level 9, inspect the second return from `Settings.RegisterVerticalLayoutCategory` with `layout:GetInitializers()`. Register the category before opening it. Check `ctx.state().settingsPanel.category` and `.element` after `Settings.OpenToCategory(id, element)`. The request is observable even if the category is unknown. A request alone does not prove the page appeared. Check `SettingsPanel:IsVisible()` and `SettingsPanel:GetCurrentCategory()` for that. Incomplete slider and dropdown fixtures can still return initializers with lower confidence.

A hook can fire on an empty target. Direct calls to that target lower confidence until an implementation supplies behavior. For dressing room tests, set the item's `transmog.base.appearanceID` and link it to a source such as `ctx.state({transmog={sources={[87]={itemID=817711, visualID=17, slotID=1}}}})`. Supply compact frame regions and callbacks to check layout. For managed bars on Era, supply `systemInfo={isInDefaultPosition=true}` on bars that use the default placement. These checks do not establish native rendering.

At level 9, `ContinuableContainer` can invoke the completion callback before `ContinueOnLoad` returns. Test both cached and queued items. Cancellation suppresses the callback on both clients. Era can retain its outstanding count after cancellation. The captured Era surface lacks `NUM_TOTAL_BAG_FRAMES`, `Item.CreateFromItemGUID` and `C_CurrencyInfo.GetCurrencyIDFromLink`. Shared UI helpers that require them can fail. A test supplying one of these dependencies only verifies the code that runs after that dependency is available.

For movie status, use `ctx.character({cinematic={movies={[1]={total=100,downloaded=25,summary="Intro",playable=true}}}})`. Optional flags include `isLocal`, `readable` and `inProgress`. Preloading and cancellation change the progress flag. Supply byte counts explicitly. Starting and finishing a movie changes the current summary independently of opening cinematics and scenes.

Use `ctx.state({ping={available=true, cooldownMs=500}})` for a ping cooldown on Forever. Override `options` and `kits` when testing wheel visuals. On Forever, `ctx.state({mentorship={status=Enum.PlayerMentorshipStatus.Mentor, restricted=false}, instanceLeaver=false})` controls local status. Use `consideredNewcomer` for visibility and `byGUID` for other players.

To test edit history, set `historyLines` in addon XML or call `SetHistoryLines`. Add entries with `AddHistoryLine`, enable keyboard input and focus the edit box. Use `ctx.key(box, "UP")` and `ctx.key(box, "DOWN")` to inspect recalled text. When Alt mode is on, use `ctx.modifier("alt", true)` and release it after the test. `ClearHistory` keeps the capacity.

Use `ctx.state({uiWidgets={setIDs={TopCenter=44}}})` to override a widget set. Unspecified anchors keep the measured IDs. `EventUtil.ContinueOnVariablesLoaded` runs queued callbacks at `VARIABLES_LOADED` before login. Tests that construct an already logged-in client can expect immediate callbacks.

Level 9 supports virtual index ranges and tree providers without a local UI checkout. Pass an explicit boolean to tree size and lookup methods. Use `true` to skip descendants of collapsed nodes. Item buttons, edit boxes and region helpers expose simulated widget state. To model the Forever General channel, supply `ctx.character({channels={{name="General", zoneChannelID=1}}})`. An empty channel list has no local General index.

At level 9, `C_SettingsUtil.NotifySettingsLoaded()` sends `SETTINGS_LOADED` before returning. `OpenSettingsPanel` sends `SETTINGS_PANEL_OPEN` with the category and element, including nil positions.

Use `ctx.state({scriptedAnimations={{id=9201,visual=100,trajectory=Enum.ScriptedAnimationTrajectory.Straight}}})` to test effect lookup. Each row needs a distinct positive integer ID and a trajectory. Optional `startBehavior` and `finishBehavior` use `Enum.ScriptedAnimationBehavior`. Supply the fields the consumer reads. Clear with `ctx.state({scriptedAnimations=false})`. Only Forever sends `SCRIPTED_ANIMATIONS_UPDATE`. When using Blizzard UI source, call `ScriptedAnimationEffectsUtil.ReloadDB()` to refresh the UI cache if its event handler is inactive. The harness does not render effects.

At level 9, `C_XMLUtil.GetTemplates()` returns fresh name and type rows from the selected client census and current addon templates. The runner sorts them by name for repeatable checks. A template name alone does not establish that the runner can render its contents.

Use `ctx.state({video={...}})` for a simulated hardware profile. Set `graphicsAPIs`, `currentGraphicsAPI`, `renderScaleMin`, `renderScaleMax`, `fxaa`, `cmaa`, `cmaa2`, `msaa` and `capabilities` for backend and quality checks. Use `recommendedGraphicsQuality` for automatic selection. Supply `graphicsPresets[cvar][quality]`, `graphicsErrors[cvar][value]` and `graphicsSettingErrors[cvar][value]` for specific presets or unsupported values. The simulated window mode follows `gxMaximize`.

Use `video.dpiScale` for the display density multiplier. It defaults to 1. Set `name` and `primary` on numbered `video.monitors` rows. The graphics menu reserves the first entry for automatic selection. Pass monitor ID plus one to `GetMonitorName` and the monitor ID to window mode queries. An explicit row at ID 0 still takes precedence for automatic selection.

Set `video.monitors`, `textures.atlases`, `textures.files` and `photoSharing` through `ctx.state`. Use synthetic asset names and authorization responses. Recorded atlas rows take precedence over fixtures. Set an unrecorded name to `false` in `textures.atlases` to simulate a missing atlas.

Set `input.device` in `ctx.character` to `"mouse"`, `"gamepad"` or `"keyboard"` for the current device. An enabled gamepad alone does not select it. For offline movement, call paired functions such as `MoveForwardStart()` and `MoveForwardStop()`. Movement, strafing, move-and-steer and autorun share the moving flag. Left and right turns have separate events. An updated player snapshot replaces held directions. These calls simulate transitions only. They never drive hardware or advance coordinates.

Forever supports `ctx.state({tutorialCombat=...})` for an explicitly restricted tutorial player. Treat slots 2, 8 and 12 of `C_Tutorial.GetCombatEventInfo()` as chosen during `TUTORIAL_COMBAT_EVENT`. Other fields and native timing need live evidence.

For arrow callouts on either client, supply `ctx.state({arrowCallouts={[42]=true}})`. Assert only the acknowledgement request IDs in `ctx.state().arrowCallouts.requests`. Check display and dismissal separately.

Forever accepts `ctx.state({prototypeDialog={options={[31]={[2]=true}}}})` to trace dialog requests by instance and option in `ctx.state().prototypeDialog.requests`. An enabled, authorized `ctx.character` Discord fixture records refresh attempts in `discord.authRefreshRequested`. Neither trace establishes a service response.

With pinned UI source on either client, inspect `ctx.character().scriptRequest` and `ctx.character().tableInspectRequest` after the stock debug command guards pass. Script text stays inert. Table inspection accepts plain data paths only. Plans retain their existing command allow list.

For Forever action edits, set `input.gamepad={firstStorageSlot=200,firstPetStorageSlot=300,firstActiveStanceSlot=400}` in `ctx.character`. These example starting indices are fixture values. Each configured range starts at a positive integer. Standard pages hold 84 actions in total. Pet and active stance ranges each hold eight. Omit the stance offset when no stance is active. Unconfigured ranges accept no slots.

Level 9 accepts an optional `player.profiler.message` in `ctx.character`. Supply `type` from `Enum.AddOnPerformanceMessageType`, `metric` from `Enum.AddOnProfilerMetric`, nonnegative `metricValue` and `thresholdValue`, and `addOnName` for a specific addon. With matching Blizzard UI source, advance ten virtual seconds to poll the warning. This fixture simulates an engine decision. It cannot establish live performance thresholds.

On both clients, changes to `ctx.state` modelInfo scenes, actors, displays or cameras emit one `UI_MODEL_SCENE_INFO_UPDATED` after installation. With clubs enabled in both `ctx.character` social snapshots, replace `streamsPending = true` on a club with an explicit streams list for the same clubId to emit `CLUB_STREAMS_LOADED(clubId)`.

At level 9, give a Lua-created font string a font template or call `SetFont` or `SetFontObject` before writing nonempty text. A bare font string raises `Font not set` on both clients.

Level 9 widget fixtures can set `ctx.character({ input = { fieldSizes = { Title = 64 } } })` for a named font string's byte limit. Model fixtures under `screen.models.displays[displayID]` can supply `animations`, `geoReady` and `worldScale`. See [contracts](contracts.md) for simulator limits.

## Player, combat, spells and companions

At level 9, advance the virtual clock for animation callbacks and spell loads. Allow one OnUpdate before the Era spell result. Check exact popup layout and animation timing in game. For an item load failure use unrecorded ID `999999999`. Request both info and load to check the two failure events.

For level 9 buff checks, supply `ctx.character({stats={attributes={{25,30,6,-1}}}})` to set the first stat, effective value, bonus and penalty. A single number still sets an unmodified stat.

Level 9 directional targeting requires `ctx.character` input with `targetConeAngle` and candidate `targetBearing` values in radians. Selection on finish and nearest-unit ranking are simulator assumptions. Native priority and timing are unverified.

Forever level 9 accepts independent optional booleans `isFastLogin`, `isFindingMatch` and `isInPrematch` in `ctx.state` under `wowLabsParty`. They do not enable a mode or imply queue membership.

Forever level 9 accepts `ctx.state` with `progression.remixArtifact`. Supply `slots`, `appearances` and an optional `current` selection. Clearing the selection preserves the two catalogs. The fixture does not enable a game mode.

Both clients expose the trial boost query flag in `ctx.state().characterServices.trialBoostResultRequested` and read `GetFlexRaidDungeonInfo(index)` from `lfg.flexRaids`. Forever accepts `characterServices.upgradeTiers`. Era accepts `account.suppressedProducts` and quest `rewardArenaPoints`. Era countdown queries record `worldCountdownRequest` only.

An Era fixture with `player.faction="Neutral"` and `player.canSelectFaction=true` records the requested faction ID in `player.factionRequest`. Test the response separately. Forever applies the chosen result immediately for an eligible neutral Pandaren.

On Era, use consecutive `ctx.character` snapshots for changes in `player.honor`, an eligible neutral player's faction, or complete `location.canGlide` and `location.gliding` pairs. These listener fixtures add no access to the underlying features.

For level 9 event tests, supply consecutive `ctx.character` snapshots. Era compares `traits.glyphSlots` maps of slot to spell ID and accepts a separate `traits.glyphUseSpellID`. Both clients compare `player.runes[i].type` and `.ready`. Only Era exposes `GetRuneType`.

For flyout enumeration, use `ctx.character({flyouts={[20]={name="Travel", textureID=123, slots={42}}}})`. Link a spellbook entry with `flyoutID=20`. An empty table means zero flyouts. Reset with `flyouts=false` to restore the idle count. Forever's measured count of 19 does not provide individual IDs.

Pet orders use `ctx.character({pet={name="Cat", petNumber=10, canRename=true, canAbandon=true}})`. Use `ctx.state({stable={atMaster=true, slots=1, costs={15,10}, [2]={name="Wolf", petNumber=20}}})` for stable actions. The active slot is 1. Prices are in copper. Give mirrored records the same pet number.

Use `pet.actions={{name="PET_ACTION_ATTACK"},{name="Bite",spellID=777001,castTime=1500,harmful=true}}` with a hostile target. Pet spell cast times use milliseconds. Supply `cooldowns.petactions[slot]` in seconds. A timed cast accepts `castResult` with `unit="pet"`. For autocast, set `autoCastAllowed=true` and map an action bar slot with `petSlot`. The simulator tracks slot state and events. Confirm protected input and timing in game.

At level 9 on Forever, use `player.spellConfirmations={{spellID=41,confirmType=0,text="Enter?",duration=12}}` for pending prompts. Supply a dense list with distinct positive integer spell IDs, nonnegative integer confirmation types and string text. Optional duration is in seconds. Replies and expiry remove prompts from subsequent snapshots. Set `player.summon.canTeleport=false` to block acceptance during an offer. It defaults to true during the offer.

For spell tooltips, put `tooltip` lines on the spell row in `ctx.character` under `spellbook.tabs[i].spells[j]`. Check title and detail lines separately.

For a second resource, set `powerByType={[10]={power=2,maxPower=8}}` on the player or another unit in the character fixture. Type 10 is alternate power. The primary type still reads `power` and `maxPower` directly on the unit. Each secondary entry needs a nonnegative integer key and finite values with `power <= maxPower` and `maxPower >= 0`.

Use `player.summon={timeLeft=5, reason=1, areaName="Hall", summoner="Friend"}` in a character fixture for a pending summon. To offer a resurrection to a dead player or ghost, use `player.resurrectOffer={name="Guide",timer=true,sickness=false}`. The name must contain a non-space character. Both flags are optional booleans. For a dead player, set `player.selfResurrectOptions` to a list of records with `optionType`, `id`, `canUse` and optional `health`. Put graveyard records in `location.maps[mapID].graveyards` and the release point in `location.deathRelease`.

For an area healer, set `player={ghost=true,areaSpiritHealTime=8}` in `ctx.character`. Call `AcceptAreaSpiritHeal()` before the deadline, then advance the clock to the wave. At zero seconds the simulated wave no longer accepts new requests. Cancellation or replacement of the player fixture invalidates pending healing. Set `player.resSicknessDuration` to display text such as `"5 minutes"`. To enable leaving the zone, supply `location.hearthDestination={zone="Inn"}` or a destination location with a map ID. The simulation blocks this action if resurrection is forbidden.

Use `ctx.state({duel={name="Scout"}})` for an incoming invitation and `ctx.state({duel=false})` to end it. An outgoing request waits for explicit scenario input. Logout and quit requests exercise the dialogs without ending the offline session.

For a dead player, set `player.releaseTime` in seconds to count down the release timer. Omit it for an untimed release. Set `player.noReleaseDuration` in seconds or `player.noReleaseUntilCancelled=true` to block release. Both timers use `ctx.advance`. Set `player.cannotBeResurrected=true` to block revival. A seeded `location.corpse` counts as reachable after its recovery delay.

For a level 9 vehicle entry callback, set `player.vehicle=true` and `player.controllingVehicle` or supply seats. Add `player.vehicleEntry={showVehicleFrame=true,vehicleGUID="Vehicle-1",mayChooseExit=true,hasPitch=false,vehicleUIIndicatorID=0}`. Omit the indicator ID when `player.vehicleIndicator` supplies it. The boolean alone still sets vehicle state without an entry callback.

For virtual seat changes, set `player.vehicle=true` and give `player.seats` an ordered list. Set the current seat’s `occupantName` to the player name. Set `canSwitchSeats=true` on the current and empty destination seats. Use `controlType="Root"` for the driver and `"None"` for a passenger. Only other occupants with `ejectable=true` can be removed. For the optional indicator, use `player.vehicleIndicator={id=8,texture=123,positions={{seat=2,x=.25,y=.5}}}`. Positions use seat indices starting at 1 and coordinates from zero to one. Era exposes the simulated calls without the Forever indicator frame.

For buff cancellation, the index refers to the filtered player aura list. A harmful aura or one with `cancelable=false` stays in place. For stances, `player.form` takes precedence over `active` on a `player.forms` row. Casting respects `castable=false` and spell cooldowns.

For a level 9 power bar timer, use `ctx.character({auras={player={{name="Heat",instanceID=7,powerBarID=82,duration=5,expires=GetTime()+5}}}})`. Supply positive integer IDs and positive seconds. The aura instance ID defaults to the generated ID and must be unique among the unit’s timers. Active timers follow aura order from index 1. Use `ctx.advance(5)` to expire the timer and its aura. An aura without `powerBarID` keeps its existing behavior.

On both clients, seed a timed totem with `start=GetTime()` and a positive `duration` in seconds. Set `cannotDismiss=true` to prevent early dismissal. Advancing the virtual clock to expiration removes the totem even when dismissal is disabled. Replacing the player publishes `PLAYER_TOTEM_UPDATE` for each old or new slot in slot order.

For a Forever cooldown viewer test, supply a totem with `ctx.character({player={totemSlots=1,totems={{name="Ward",start=GetTime(),duration=10,modRate=1,spellID=51}}}})`. The last two fields populate the sixth and seventh results of `GetTotemInfo`. Omit both for the original five results. Advance the frame or invalidate the viewer cache before checking a same-frame change.

For level 9 spell diminishing returns, supply `ctx.state({spellDiminish={supported=true,categories={{category=0,name="Root",icon=123,rulesets={[2]=true}}}}})`. Category order follows the list. Ruleset 1 is PvE and 2 is PvP. Use `{supported=false}` for a known unsupported system. Use `ctx.state({spellDiminish=false})` to clear the fixture. Reads without a fixture lower confidence. Only Forever has the status tray.

Use `ctx.character` with `talents.initialized`, `talents.canUseSpecUI`, `traits.pvpTalentSlots`, `target.pvpTalents` and `pet.specializations` to distinguish availability, selection and inspection. A faction can supply `accountWide`, `active`, `legacy`, `paragon.rewardQuestID` and a `major` record with `levels`, `rewards` and `totalReputation` by level.

Level 9 `ctx.character` fixtures support these interactions on Era and Forever.

- Give an unbound bag item `bindType=Enum.ItemBind.OnEquip` to test named equipment confirmation. Accept or cancel by destination slot. Replacing the source item invalidates acceptance.
- Use [encounter fixtures](addon-tests.md) for start and end callbacks and `encounters.bosses` for slot changes. Supply stable GUIDs for target, focus, mouseover, pet or target-of-target updates to exercise connection, PvP, faction and classification changes.
- Set `threatByMob[guid]` on a unit with `status`, `tanking`, `scaledPct`, `rawPct`, `value`, `leadStatus`, `leading` and `percentageOfLead` as needed. Supply the lead values directly. A nonleader reports lead status 3. Changed rows notify visible mobs. Status transitions notify the actor.
- Set `social.friendsOfFriends[accountID]={{friendID=31,accountName="Ada",isMutual=true}}`. After requesting, call `ctx.advance(0)` to deliver the response. An empty list succeeds. An absent account gives no response.
- Set `location.maps[id].taxiTexture` to a file ID for the active `location.taxiMapID`. Benchmark mode persists when the map closes.
- Supply `player.race`, `player.raceID` and `player.faction` together for faction queries. Other races return nil.

On Forever, set `lootInteraction=true` on a unit to offer a loot interaction. This flag is independent of loot ownership. `C_LootFrame.TryAutoLoot()` processes the current loot window. Use `relic` and `decor` on bag items for overlays and `matchesSpellItemCondition` for a live item location.

At level 9, use `ctx.character` to set `hasLoot` and `canLoot` on a unit, `player.allowLowLevelRaid` for the raid preference and `resettable=true` on individual `lockouts.instances` rows. Reset preserves raids, locked saves and extended saves.

Both clients accept `talents.legacyActions={learnResult=true}` in `ctx.character` for ordered pickup, removal and batch learning requests. Inspect `legacyActions.requests` on the resulting talent state. Supply any changed ranks and cursor state separately. Forever also traces `RemovePvpTalent(id)` and records eligible `JoinArena()` calls in `pvp.ratedQueueRequest`. Both clients record atlas debug requests in `ctx.character().atlasMemberRequest`. Reload clears these traces.

For level checks, set `player.minimumExpansion`, `player.maximumExpansion`, `player.expansionLevelCaps[expansionID]` and `player.levelFeatures[level]` (a list of spell IDs). The first matching expansion cap determines the simulated expansion for a level. Forever also reads `player.seasonDisplayExpansion`.

Set `pet.expiresAt` in `ctx.character` to a deadline in `GetTime()` seconds. The simulated `GetPetTimeRemaining()` reports milliseconds, floors the remaining duration at zero and returns nil for pets without timers. Unit fixtures accept `battlePetSpeciesID`, `otherPlayersBattlePet` and `canPetBattle`. The eligibility query requires two distinct units with `canPetBattle=true`. It does not start a battle.

Use `ctx.character` with `actionbars[slot]`, `pet.actions[slot].actionID`, `bindings.list[].context` and `bindings.activeContexts` for contextual action queries. Set `location.maps[id]` and `location.minimap` for map queries and `ctx.state` with `tracking` for minimap filters.

Level 9 `ctx.state` accepts `combatLog.entries` as chronological event tuples. Supply `n` for trailing nil positions and `age` in seconds. Use `retention` for expiry and `limit` for display. Each injected unfiltered combat event adds a history entry.

In level 9 `ctx.character`, set `stats.effectiveAttackPower` to five values (main hand, off hand, ranged, base melee, base ranged). Set `stats.weaponAttackPower` on the player or a unit to the first three types. Use `stats.critByStat[index][value]` for exact samples. Set `stats.healthRegen` to normal and combat rates. Use `pet.stats` for `crit`, `spellCrit`, `hit`, `spellHit`, `dodge`, `meleeHaste` and `spellDamage`. These values are fixtures. The runner does not calculate gear bonuses.

At level 9, player movement uses `walkSpeed`, `runSpeed`, `swimSpeed` or `flightSpeed` unless you set `currentSpeed`. Use `player.sheathState` 1 for sheathed, 2 for melee or 3 for ranged. Ground jump checks can inspect `player.jumping` while the key is held. The runner does not simulate gravity or dispatch world clicks.

For pending spells, set `targetItemID` or, on Forever, `targetQuestIDs = { [17] = true }`. Set `criteriaSpell` on the current quest offer to test criteria independently of the selected log entry. Forever offer reads also use `hideRequiredItems`, `suggestedGroup`, `rewardSkill`, `rewardCurrencies`, `choiceCurrencies` and `requiredCurrencies`. Use structured rows for currency detail checks.

Vehicle next and previous seat calls cycle through empty eligible seats when the current seat permits switching. Root seats supply vehicle controls. `SaveRaidProfileCopy(name)` remembers one profile's options and position for dirty checks and restoration. Deleting that profile clears the copy.

In `ctx.character`, set `player.fullControl=false` to disable trade in the unit menu. The flags `player.outOfBounds`, `player.newlyBoosted` and `player.threatWarnings` default to false. Use `player.playTime="partial"` or `"none"` with `player.billingRestMinutes` for the playtime warning. Omit the restriction for normal play. These values are snapshots. Attack start and stop update slots marked `attack=true`. Supply a live attackable target or another unit token. Name matching checks only the selected target.

With `ctx.character({macros=...})`, check `EditMacro` by reading the same slot after `UPDATE_MACROS`. The harness keeps fixture indices stable across renames. The Era stock editor probe checks readback by name and slot. It cannot verify native reordering or saving to disk.

To assert outbound calls only, set `pet.traceSpellbookActions=true` on either client or `trade.traceCurrency=true` in an open Forever trade. Read `ctx.character().petSpellbookRequests` for slot and target or `ctx.character().tradeCurrencyRequests` for type and amount. Both traces mark calls as chosen. Check actual action placement and trade results separately.

In `ctx.character().unlearnSpecializationRequest`, expect an index on Era and a record with `specIndex` and `isPet` on Forever for an explicit player or pet specialization. Character reset and reload clear transient specialization, silence, atlas and table inspection requests.

Use `azerite.empoweredItems[itemID].tiers`, `powers`, `essences`, `milestones` and `slotted` with character item `selectedPowers`. On Forever, `progression.artifactUI.location` selects a character item with `artifact.powers`, `appearanceSets` and `relicSlots`. Supply rank costs in `progression.artifactCosts[tier]`.

Use `ctx.character` with `traits.configs[id].nodes`, `currencies` and `stagedNodes` for talent edits. Use `social.bnet` and `channels` for accounts and rosters. Use `ctx.state` with `chat.lines` for messages and `uiWidgets` for widget sets, layouts and per-row `unitVisualizations`.

Set `ctx.character` ownership in `player.toys[itemID]` and toy metadata in `ctx.state` under `toyBox[itemID]`. Keep `account.heirlooms[itemID]` boolean. Put optional metadata in `account.heirloomCatalog[itemID]` and eligible upgrade targets in `account.pendingHeirloomUpgrade`.

Level 9 player and group fixtures use `ctx.character`. Set `player` appearance and unlock fields, `social.friends`, `social.ignores` and `social.whoDirectory` for repeatable searches. Set `group.lootMethod`, `group.confirmations`, `group.abandonVote` and member `abandonResponse` for party changes. Use `guild.members`, `guild.rankFlags`, `guild.news` and `guild.rewards` for roster and permission checks. Set `pvp.battlegrounds`, `pvp.arena` and `pvp.rewards` for battlefield queries. Use `ctx.state` for `zonePvP`, `mounts` and `stable`. Server outcomes and timing require separate evidence.

For Forever, `ctx.character({ eclipseDirectionNotice = "moon" })` supplies one inbound event. Keep automatic Eclipse state changes and `GetEclipseDirection` checks on Era.

Level 9 `ctx.state` accepts `barber` for character customization and `transmog` for the wardrobe. Use inventory slot numbers for `sets[id].slots` and custom sets. Use `Enum.TransmogOutfitSlot` for outfit edits. See [fixture contracts](contracts.md#character-and-c_-state-models).

Level 9 `ctx.state` accepts `calendar`, `mounts`, `petJournal`, `petBattle`, `petBattleData`, `petBattleQueue` and `petBattleDuel`. On Forever, supply `petJournal.legacySummonError={errorType=17, message="Unavailable"}` to simulate a legacy critter summon error. A battle action selects a move. Supply the next round with a new `petBattle` snapshot. See [fixture contracts](contracts.md#character-and-c_-state-models).

## Map, quests and progression

On both clients, quest log and questgiver rows can include `rewardSpells={133}` and `rewardSpellInfo={[133]={name="Spark",texture=45,type=Enum.QuestCompleteSpellType.Spell}}`. Use `rewardCurrencies` for currency rows. Set `hasShortExpirationWarning` and `shouldToastCompletion` explicitly to test the corresponding UI. Forever also reads `rewardFavor` and optional `rewardFavorRemaining` for capped reward previews.

Both builds accept `ctx.state` with `adventureMap.followerTypeID` or an `archaeologySurvey` outcome. On Era, switching `archaeologyOpen` from true to false notifies listeners. Era supplies no map or research functions.

On Forever, seed offers with `ctx.character({questgiver={available={{id=7, title="Scout", adventure=true, normalizedX=.2, normalizedY=.5}}}})`. Add `zoneChoice=true` for a zone choice. Use `ctx.state({adventureMap={mapID=91, insets={{mapID=17, detailTiles={71,84}}}}, adventureJournal={canBeShown=true, pages={{{title="Scout", action="AJ_QUEST_LOG_OPEN", questID=7, uiMapID=9}}}}})`. Map inset and tile indices start at one. The journal page offset starts at zero. Supply up to three suggestions per page in the desired order.

For Forever map pins use `ctx.state({invasions={[44]={uiMapID=9, name="Siege", atlasName="pin", x=.25, y=.75, expires=GetTime()+61}}})`. Advancing the clock past expiry removes the pin from queries.

On Forever, pass `fogOfWar={fogOfWarID=7,backgroundAtlas="Base",maskAtlas="Mask",maskScalar=2}` on `ctx.character` location maps such as `location.maps[21]`. A fog ID must have the same values on each map. Mark a point in `pois` with `isEvent=true` or `isDragonridingRace=true` and its numeric `areaPoiID` to include it in the corresponding map list.

For timed map points, pass `location.maps[mapID].pois={{areaPoiID=8,timerSeconds=120}}` in `ctx.character`. Supply `isTimed=true` without a countdown to simulate a missing server reading. Forever also accepts `hideTimerInTooltip=true`. Replacing the location or quest fixture clears the matching Forever map cache.

For Forever quest maps, supply optional records in the `quests` table of `ctx.character`. For example, `availableCampaigns={77}, campaigns={[77]={chapterIDs={81},currentChapterID=81,info={name="Trail"}}}, chapters={[81]={questIDs={501},complete=false}}, questLines={{mapID=1411,info={questID=501,questLineID=81,questName="Trail"}}}`. A quest row can refer to `campaignID=77`. A quest line accepts `classification` from `Enum.QuestClassification` and the flags `available`, `forceVisible` and `ignoreAccountCompleted`. To link a quest to a hub, put `hub={quests={501},pois={7}}` on a POI in `location.maps[1411].pois`. Allow a timer turn for a requested quest line update.

For achievement comparisons, supply `target.guid` and `achievements.comparisons.target[id]` with `completed`, `month`, `day` and `year`. Set points on `achievements[id]`. Advance one frame after selecting the unit to observe the inspection event.

Achievement records in `ctx.character({achievements={...}})` accept `eligible`, `nextAchievementID`, `previousAchievementID`, `statistic`, `skip`, `guildRepLevel` and `guildMembers`. Category rows use `isStatistic` and `isGuild`. Use `comparisons[unit][id].statistic` for a comparison. Forever contributor lists load on the next tick unless `guildMembersLoaded` is true.

Use `ctx.state({eventScheduler={response={scheduled={}}, throttle=5}})` on Forever and advance one frame after a request. An empty list means data arrived. Omit the response to simulate unavailable data. For warning previews set `encounterWarnings.available` and supply `severities` by ID with `color`, `soundKitID` and `preview`. For display tests set `video.notchPresent` and supply `notchLeft` and `notchRight` safe regions. The `NotchedDisplayMode` setting controls avoidance independently.

On Forever, supply `ctx.state` with `contentTracking.entries[kind][id]` for named destinations and optional waypoints. The per-type `limit` controls tracked membership. Test the selected navigation target separately. Explicit routes cover one step.

At level 9, use `ctx.state({scenario={displayInfo={themeColor={r=0.2,g=0.5,b=1},startSoundKitID=42}}})` on either client. Forever also accepts `scenario.iconsByMap[mapID]` lists with `x`, `y`, `atlas` and `description`. An empty list differs from a missing map.

Forever `ctx.character` fixtures support these tracker and conversation fields.

- Set `isTask` or `isWorldQuest` on quest rows. Use `inArea` independently of `mapID` and `timeLeft`. Supply `widgetSets` keyed by `Enum.MapIconUIWidgetSetType` with positive set IDs on logged quests or available adventures. Set `questgiver.available` row flags `adventure` or `fromAreaTrigger` to identify the dialog source.
- Set `interaction.waitingForResponse=true` or `interaction.expiresAt=GetTime()+6` with a player choice to retain it when hidden. The latter supplies a six-second countdown.
- Set `talkingHead.animKit`, `animIntro`, `animLoop` and `duration` for the animation tuple. Ignoring the current line suppresses it until a replacement arrives.

Use `ctx.character({location={minimap={externalEvent={hasURL=true,isNew=true,canShow=true,launchResult=false}}}})` to test the event button. A launch records `launchRequested=true` on the event without opening a browser. Forever supports `canShow` and sends a result only when `launchResult` is present. No URL is needed.

On both clients, set a quest's `specialItem={id=9,cooldown=30}` to start a 30-second item cooldown on use. Set `inRange=false` on the item to block use. On Forever, supply `ctx.state({lootHistory={encounterInfos={{encounterID=99,encounterName="Hall",startTime=0,duration=30}},encounters={[99]={{lootListKey=1}}}}})` for encounter queries. The fixture controls encounter order and the fake clock supplies loot history time.

Era raw quest pin indices follow the selected map’s `GetQuestPOIs` list before visibility filtering. Forever quest sound clearing affects future plays only. Treat both conventions as chosen evidence.

For either client, `quests.tracePOIOverlap=true` records single nonnegative integer requests to both quest pin overlap setters in `ctx.character().poiOverlapRequests` as ordered `{api,index}` records. Use this to assert setup calls only. Client acceptance and pin geometry remain unverified.

On Forever, supply `delves.entrance.tiers`, `companions[id]`, `previews[item][context]` and `eligible[unit]` for delve queries. Set `progression.soulbindForge` and `soulbinds[id].tree.nodes` within progression for conduit editing. Supply `challenge.weekly` with `interaction`, `available`, `generated`, `activities[].claimID`, `progress` and `combined` for the chest. Progress arrays follow display order. Mythic+ upgrades use `challenge.rewards[level].weekly`.

Level 9 `ctx.state` accepts `housing` with `enabled`, `inside`, `onPlot`, `owned`, `neighborhoods` and `initiative`. Set `inside` for a house or plot and `onPlot` for the exterior. Supply `layout.rooms[guid]`, `exterior`, `blueprints`, `catalog.entries` and `decor[guid]` for editor checks. Catalog searches complete synchronously. Fixture results cannot establish live permissions or placement validity. Compare consecutive enabled snapshots to test market, editor and catalog refreshes. Storage changes identify the affected record, entry type and variant. Only Forever exposes blueprint requests.

Use `challenge.season`, `displaySeason`, `rewardSeason`, `seasonScores`, `history` and `maps` for challenge queries. Mark completed history rows with their season and `thisWeek` or `lastWeek`.

Forever level 9 accepts `garrison.monument` in `ctx.state` for trophy catalog, preview and selection checks. Supply explicit `listResult`, `selectionResult` and `saveResult` booleans for callbacks. This does not load the excluded garrison panel.

Forever `ctx.state` accepts `garrison` with `sites`, `followers`, `followerTypes`, `abilities`, `recruiter`, `missions`, `shipments` and `trees`. Use recruited `followerID` values in a mission's `followers` array. Supply `durationSeconds`, `success`, `bonusRollSuccess` or `autoCombatResult` for deterministic outcomes.

Level 9 `ctx.state` accepts numeric or named `gameRules` keys. Use `currentRecordID` and `modes` rows with `recordID`, `mode`, `classes` and `display`. Set `ctx.character` input under `input.gamepad`. Supply `devices[id].raw`, zero-based `buttonNames` and `axisNames`, and `configs` keyed by vendor and product in each row's `configID`. Call `ApplyConfigs` to apply raw mappings.

For [gameplay callbacks](addon-tests.md#gameplay-callbacks), compare explicit toy ownership and dig-site snapshots. Use `lootNotifications` for incoming loot displays. An item with both `bound` and `tradeable` set needs a matching `SellCursorItem()` confirmation at the merchant. Supply vehicle pitch only while in a vehicle. Update duel range only after acceptance.

Use `ctx.character` quest rows with `timeLeft`, `totalTime` and `worldWatchType`. Set `quests.maxNumQuests`, `quests.bountySets[mapID]` and `quests.zoneStories[mapID]` as needed. Use `spellbook.tabs` with `skillLineID`, `isClass` and `offSpecID`. Spell records accept `levelLearned`, `flyout`, `autoCastAllowed`, `autoCastEnabled` and `visibility`. Spell cooldowns remain in `cooldowns.spells[spellID]`.

## Groups, instances and PvP

For legacy catalog reads on either client, supply `lfg.scenarioChoiceOrder`, `lfg.randomScenarios` or `lfg.flexRaids` as lists of IDs in `lfg.dungeons`. Optional `bestScenarioChoice` and `bestFlexRaidChoice` must belong to their respective random and flex lists. Missing lists keep the calls unresolved. No queue or panel activation follows.

On Era, supply `lfg.selected` as a map of category IDs to ordered lists of distinct known dungeon IDs for pending selections. An empty map opts in. The disabled finder queues stay disabled.

For Era dungeon catalog tests, opt in with `lfg.catalogDetails=true` in `ctx.character`. Supply dungeon IDs in `lfg.dungeons`, ordered pools, encounters, reward items and optional reward caps as needed. Absent opt-in keeps these reads unresolved. The fixture leaves queue access disabled.

Use `ctx.character({lfg={dungeons={[11]={groupID=-7}}, choices={}, collapsed={}}})` for local finder preference tests. Era requires the explicit choice or collapse map for its matching calls. Queue access stays disabled.

At level 9, set `pvpInactive`, `unconscious`, `controlling` or `worldLootObject` on a unit record to exercise its UI state. Each flag defaults to false. Set `vehicle=true` with `vehicleHidesPet` or `targetsVehicleInRaidUI` to exercise vehicle display choices. At level 10 a pet shows the game's pet frame, unless you set `usesPetFrame=false`. At level 9 set `usesPetFrame=true` to show it. Use `ctx.character({pet={name="Cat",usesPetFrame=true},nameplates={{name="Guard",behindCamera=true}}})` for a pet frame and a plate behind the camera. Camera queries use the plate token, such as `nameplate1`.

For dynamic difficulty tests, set `instance.isDynamic=true` and supply the current `instance.instanceID`, `type`, `difficultyID` and allowed `difficulties` through `ctx.character`. Set `difficultyCooldownUntil` to a future `GetTime()` value to test a pending cooldown. The model checks the active map and group leadership.

At level 9, use `ctx.character({lockouts={boot=60, pending={duration=30, extending=true, encounters={{name="Guard", killed=true}, {name="Chief"}}}}})` for instance prompts. Both timers count down in seconds from the fixture change. The pending lock is separate from saved instances. Optional encounter fields are `texture` (string), `killed` and `ineligible` (booleans). Use `StaticPopup_Show("INSTANCE_BOOT")` or `StaticPopup_Show("INSTANCE_LOCK", nil, nil, {enforceTime=true})` to test the dialog directly. A reply ends the pending lock. Expiry sends no reply. These tests cannot establish that the server saved a lockout.

Both clients accept `pvp.options` and `pvp.rewardsAvailable` for deferred PvP responses. On Era, inspect `pvp.arenaJoinRequest.teamIndex` after a configured team request and `pvp.skirmishRequest.asGroup` for skirmishes. Rated battleground requests use `pvp.ratedQueueRequest` on either client. Treat requests and response timing as chosen behavior. Supply queues separately.

On either client, use `ctx.character({lfg={classRoles={PRIEST={healer=true,damage=true}},showSetRole=true,softRoles=false}})` to test role menus. Set `tank`, `healer` and `damage` per class token. Omitted flags are false. Missing units and unspecified classes return no roles. Set `softRoles=true` to allow choices outside the suggestions. Both menu flags default to false. Group permissions still apply. Listing roles and queue choices stay separate.

For an Era team season fixture, check `ctx.character().arenaCharterRequests` only for outbound purchase and submission arguments at an open registrar. No payment or team creation follows.

Era accepts explicit `pvp.previousArenaSeasonUsesTeams` and `pvp.arenaTeamRosterShowOffline` booleans as chosen behavior. The roster preference requires `arenaSeasonUsesTeams=true` and an `arenaTeams` catalog. Pass the preference explicitly to the member count query.

Set `lfg.traceJoinRequests=true` on Era to check `ctx.character().lfgJoinRequests` against the pending selection or an explicit single dungeon. The trace records chosen request intent. Finder availability and queue membership stay unchanged.

Era supports `lfg.legacySearch.browse.traceRequests=true` with an explicit `typeID` and `dungeonID`. Read `ctx.character().legacySearchRequests` to check arguments and order. Treat this as chosen intent only. The fixture cannot verify server acceptance or enable a finder.

On both clients, use `lfg.queue={id=11,category=1,mode="suspended",suspendedPlayers={"One"}}` for a paused queue. Optional fields include `comment`, `achievements` and `noPartialClear`. Mark the local proposal member with `isPlayer=true`. Use `lfg.readyCheck={isRequeue=true,battlegroundName="Basin"}` for a battlefield ready check. Omit the name for a dungeon. For an LFG group, `lfg.partyID` identifies its dungeon outside the instance. Set the dungeon's `category`, `lfg.canTeleport` and `lfg.serverControlledBackfill` as needed. A teleport request leaves arrival to the next `ctx.character` snapshot.

On Forever, `SortBGList()` uses optional `pvp.battlegrounds` row fields named `sortRank` in ascending order and preserves the selected battlemaster. Without ranks the order is unverified.

Set `pvp.battlemasterIndex` to a one-based `pvp.battlegrounds` row with `groupsAllowed=true` and, on Era, `instances={21,32}`. Accepting a confirmed battlefield slot before its `portSeconds` countdown ends changes its status to active. Declining removes the slot. Set `canBeRaidTarget=false` on a unit to exclude it from raid targets. A pending trade enchant permits item targeting.

On both clients, set `lfg.locks={{lfgID=11,reason=7}}` for the player or put the same list in `lfgLocks` on a `group.members` row. Optional fields are `subReason1`, `subReason2`, `secondReasonID` and `secondReasonString`. The player is first in lock queries. A blocked party member can prevent the group from joining while the player remains eligible.

To block a tank in one of two slots, use `ctx.character({lfg={dungeons={[11]={roleLocks={[1]={{reason_id=7,reason_string="Level"}}}},[12]={}},roleCheck={slots={11,12}}}})`. Roles 1, 2 and 3 mean tank, healer and damage. Each reason needs a numeric `reason_id` and can include `sub_reason` and `reason_string`. The simulation warns when some slots block a role and disables it when all selected slots block it. An empty selection leaves roles available. Omit `roleCheck` from the next LFG snapshot to end the check.

On Forever, use `ctx.character({lfg={dungeons={[11]={name="Cave",category=1}},choiceOrder={-7,11}}})` for a dungeon choice under header -7. Set `groupID=-7` on its dungeon record to test collapsing that header. Set `playerEligible=false` or `groupEligible=false` to exercise a blocked queue. The existing `queue={category=1,id=11}` fixture still works. Use `SetLFGDungeon` then `JoinLFG` to queue selected entries. Clearing choices leaves active queues intact.

For a random slot, supply `pool={11,22}` on the dungeon row and include both IDs in `dungeons`. Set `randomCategory` on that row and `bestChoice` on `lfg`. Use `encounters={{name="Boss",killed=true}}` for progress and `link` on reward and shortage items. Use `queueRoles={leader=true,tank=true}` for selected roles. Set `roleCheck={category=1,id=11,slots={11},members={{}},isRequeue=false}` on `lfg` to start a role check and omit it from the next snapshot to end the check.

Level 9 `ctx.state` accepts a `commentator` snapshot with `maps[].instances[].teams[].players`, `camera`, `history` and `settings`. Supply `unitToken` and player or pet data for slot lookups. Use `ctx.character` with `pvp.match` for dampening.

Level 9 on both clients uses the explicit `pvp.spectator` flag for spectator requests. Supply `pvp.spectateTarget` for name and slot quality reads. Inspect `pvp.spectateRequest` for intent and supply server outcomes separately. Requests and target reads limit confidence to PARTIAL. On Era, the legacy `WantsAlteredForm()` query uses an explicit `player.wantsAlteredForm` boolean as chosen evidence.

## Inventory, trade and services

For item tests at level 9, use `Item:CreateFromItemLocation` to follow a slot. On Forever, use `Item:CreateFromItemGUID` to follow an item through a move. Read the GUID from `C_Item.GetItemGUID` and treat it as opaque. Test links with `SetItemRef` and compare equipped items with `GameTooltip_ShowCompareItem`. Inspect tooltip text and visibility separately from link dispatch.

Replacing `bags` or `equipment` with `ctx.character` creates new item instances. This clears a pickup from the replaced storage unless the same update supplies a cursor. Use `C_Container.PickupContainerItem` or `PickupInventoryItem` to give the cursor an exact source for `C_Cursor.GetCursorItem()`.

For mail attachments, open the send tab, pick up an unbound bag item and call `ClickSendMailItemButton(slot)`. Omit the slot to use the first free one. A second argument of `true` returns an attachment to a general bag. Clearing a draft keeps all staged items in place if there is insufficient room to return them together.

Use `ctx.character({trade={request="Visitor"}})` for an incoming trade. Use `trade={}` for an open window. Supply `playerItems`, `targetItems`, `playerMoney`, `targetMoney`, `offerChanged` and `targetAccepted` as needed. Bag offers retain the original item. Acceptance checks the current slot and does not simulate server settlement.

For guild bank tests, set `guild.bank.money` and `withdrawLimit` in copper. A negative limit is unlimited. Set `canRepair`, `canWithdraw` and `canEditTabInfo` independently. Tab rows accept `text`, `canUpdateText`, `filtered`, `remainingWithdrawals` and `transactions`. A transaction includes `type`, `name`, `itemLink`, `count`, `tab1`, `tab2` and optional `year`, `month`, `day`, `hour`. Bank `moneyTransactions` use `amount` in place of item and tab fields. Forever `guild.rename` deadlines use `GetTime()`. Advance the clock after a rename request.

A nearby eligible target accepts `InitiateTrade("target")` immediately offline. For a pending incoming offer, use a trade fixture with `request="Visitor"`. Level 9 finder checks use `lfg.roleCheck`, `lfg.readyCheck`, `lfg.pvpRoles` (tank, healer, damage) and `lfg.bootProposal` (targetName, totalVotes, bootVotes, reason, expiration). Set `expiration`, `lfg.deserterExpiration` and `lfg.randomCooldownExpiration` in seconds on the `GetTime()` clock. A local vote does not decide the group's result.

Level 9 availability fixtures use `ctx.state({flags={canUseEquipmentSets=true, guildBankEnabled=true}})`. Set `ctx.character({lockouts={extendSupported=true, extendEnabled=true, redirects={[50]={[3]=4}}}})` to redirect difficulty 3 to 4 on map 50. For aura tests supply `casterGUID`, `cancelable` and `expires` on aura rows and `linkedSpellIDs` or `bigDefensive` on spellbook entries.

Level 9 mailbox fixtures use `ctx.character({mail={checkInterval=5, {money=100, items={[2]=2589}}}})`. A supplied mailbox opens unless `open=false`. The refresh interval is in seconds and defaults to zero. Set `codEnabled` on the mailbox and `canDelete`, `canComplain`, `isGM` or `craftingOrder` on a row. With delayed server responses, check `C_Mail.IsCommandPending()` before and after `ctx.settle()`. A replacement inbox invalidates old claims. Bulk retrieval skips COD and GM mail and preserves all attachments if the batch cannot fit.

Level 9 `ctx.state` accepts `tokenMarket.listings`, `blackMarket.items`, `questChoice.options` and `scenario.steps[stepID]`. Use `ctx.character` with `gossip.options`, `widgets[optionID]` inside gossip and `location.maps[mapID].gossipPoi` for dialogue and map queries.

Level 9 records Era bid intent in `ctx.state().auctions.bidRequest` while the auction house is open. Assert the visible row and copper amount. A recorded attempt proves neither hardware authorization nor purchase.

Era auction browse sorting precedes page selection. After requesting owner or bidder rows, use `ctx.advance(0)` to publish that page. Native tie ordering is unverified.

Level 9 `ctx.state` accepts `accountStore` and `perks` for local checkout and refund tests. Supply `dyes.colors` for swatches and `modelInfo.scenes`, `actors`, `cameras` and `displays` for scene queries. For `GetUICameraInfo`, set `modelInfo.uiCameras[id]` to a record with `posX`, `posY`, `posZ`, `lookAtX`, `lookAtY`, `lookAtZ`, `animID`, `animVariation`, `animFrame` and `useModelCenter`. An unknown ID uses a reported default. Native camera transforms and rendered views still need client evidence. Use `ctx.character` with `journal.tiers[].instances`, `journal.sections`, `journal.entrances` and `stats.armorConstants` for journal and armor data.

Level 9 `ctx.state` accepts `bank` with `open` and per-bank offers, tabs and limits. On Forever, supply `bags[Enum.BagIndex.CharacterBankTab_1].bankFlagSlot` in `ctx.character` to select the callback slot for a bank flag change. Character bag items accept `purchase` with `money`, `refundSeconds`, `items` and `currencies`. Supply `engravings.runes` for rune filters and `ctx.character` with `traits.profSpecs` for profession lines, tabs, paths and perks.

Level 9 character items accept `socketTypes`, `gems` and `upgrade.upgradeLevelInfos`. The first upgrade row describes the current item. Later rows supply increments and costs. Set `ctx.state` with `itemUpgrade.watermarks[slot]` for character and account limits.

On Era, use `itemLevel`, `available` and `canSkillUp` in `tradeskill.recipes` to test filters. For a registrar interaction set `interaction.guildCharterCost` in copper and provide a free bag slot. Close the registrar explicitly when testing interaction state.

For a known repair price, supply `merchant = { canRepair = true, repairAllCost = 33 }` in copper. A successful repair or replacement equipment clears the quote. An estimated price lowers confidence.

For Forever merchants, set `merchant.currencies` to a list of currency IDs. An item with `filters = { [LE_LOOT_FILTER_BOE] = true }` appears under that filter and All. Omit `filters` for a row visible under all filters. Set `refundable = false` for a nonrefundable item.

Level 9 `ctx.state` accepts `catalogShop` with `enabled`, `categories[].sections[].productIDs`, `products[id]`, `balances` and `refunds`. Purchases stay local and pending.

Level 9 currency fixtures use `ctx.character` with `currencies.list` rows keyed by `id`. Supply `count`, `max`, `maxWeeklyQuantity`, `quantityEarnedThisWeek` and `containers[minimumQuantity]`. For Forever transfers, set `isAccountTransferable` and `transferPercentage` on the row. Add `currencies.account` rows with `characterGUID`, `currencyID` and `quantity`. Set `currencies.pending` to keep the account data request pending.

Era accepts `incomingAccountCurrency = true` and `incomingAuctionReplication = true` through `ctx.state` for listener tests only. Use the currency and auction requests on Forever. Keep supplied notifications separate from evidence of service behavior.

Use `trainer.services[].requiredLevel` and `skillRequirement = { name, rank, met }` for visible trainer rows. On Forever, supply `auctions.rows[].itemKeyInfo` and optional `filteredItemKeyInfo` for the exact item key. Bundled mock labels alone give no coverage credit.

Level 9 commerce fixtures use `ctx.character({ tradeskill = { recipes = ... } })` and `ctx.state` areas `auctions`, `orders` and `tooltipData`. In Forever, pass a `C_FunctionContainers.CreateCallback` handle to order queries. Advance the simulation to receive a page. See [fixture contracts](contracts.md#character-and-c_-state-models).

## Chat, social and account

At level 9, send a chat line through the registered filters and check what reaches the frame. Advance one update before checking an opened chat draft. For edit mode and bag settings, assert the saved values and callbacks. Use in-game evidence for final placement, resource animations and live spell recommendations.

With matching local UI source, test static chat configuration callbacks and combat audio preview timing directly. Forever also supports direct calls to loaded objective tracker modules and game event handlers. Supply required state and dialog definitions. These tests do not establish automatic registration, native rendering, sound or protected behavior.

For channel membership tests, use `ctx.character({channels={}})` to specify an empty list. Without a fixture, `C_ChatInfo.GetNumActiveChannels` and `C_ChatInfo.GetGeneralChannelLocalID` use chosen defaults. The display list may contain headers and inactive rows. For example, `ctx.character({channels={{name="General", zoneChannelID=1}, display={{name="World", header=true}, "General"}}})` puts local channel 1 at display index 2. Read the fourth result of `GetChannelDisplayInfo` for the local ID. Supply the display index to `C_ChatInfo.GetChannelRosterInfo`. Unlisted joined channels follow the specified rows.

Use `ctx.state({voice={enabled=false, connected=false}})` to exercise unavailable voice service. Login and connection are separate. With pinned Era UI source, provide `voice.commandStrings={leave="depart",syntax="Voice usage"}` to exercise `SlashCmdList.VOICECHAT` directly without adding a chat alias. To test a specific group finder configuration, supply the complete `lfg.enabled` table through `ctx.character`. A visible raid list does not imply raid membership. Specify `gameRules.modes` through `ctx.state` for indexed game mode queries.

For account identity, pair `guid` with `bnetAccountID` in `social.self` or a `social.bnet` entry. Put character GUIDs in `social.self.games[].playerGuid` to identify other characters on the same account. The simulation uses explicit links and the current player GUID.

Use `ctx.character({guildInvitation={inviter="Officer",guild={name="Guild"}}})` for a pending guild invitation. Accepting it installs the nested guild fixture. Set `guildInvitation=false` to cancel it. Use `guild.tradeSkills` with `tradeskill.guildEnabled=true` for guild recipe rows. On Forever, the guild leader buys the next tab from guild funds at `guild.bank.tabCost`. Set `guild.bank.tabCosts[index]` to supply later prices by tab number.

Level 9 guild fixtures use `ctx.character({guild={rankIndex=0, ranks={"Leader","Member"}, bank={tabCost=5000, tabs={{name="Trade"}}, rankPermissions={[2]={goldLimit=7, tabs={{canView=true, canDeposit=true, canUpdateText=false, numWithdrawals=3}}}}}}})`. Member rank indices start at zero. Control and tab indices start at one. Supply the next tab price in copper when testing purchases. For Forever play settings, `guild.preferred` supplies `loaded`, `canChangeLocale`, `canChangeDatacenterLocality`, `preferredLocaleID`, `preferredDatacenterLocalityID`, `lastPreferredLocaleChangeDate`, `lastPreferredDatacenterLocalityChangeDate` and `changeCooldownDays`. Use `ctx.state({account={preferredPlay={localeIDs={1},localeNames={"English"},datacenterLocalityIDs={2},datacenterLocalityNames={"West"}}}})` for synthetic menu choices.

Level 9 starts with outgoing addon messages restricted, as on the two sampled realms. To test a successful send, set `ctx.state({chat={addonRestricted=false}})` before the call. Set `ctx.state({flags={chatLockdown=true}})` to model a temporary lockdown independently. Blocked sends leave `ctx.addonSent()` unchanged. No message leaves the simulator. The failure code is inferred. Check the real client before depending on that code.

Level 9 uses the existing chat windows and channels for dock and subscription changes. Use `ctx.character({quests=...})` for Era watch lines and Forever quest details. Set button attributes and modifiers to test unit resolution. Slot and spell fixtures drive cooldown displays. These checks cover state changes. Screen layout and protected actions still require the client.

On Forever, set `social.displayRaidRoles` and `social.displayStoryModeTooltip` in `ctx.character`. Set `requestSuccessful=true` on a social group for a successful Quick Join request. Inspect `lastJoinRequest` and `lastToastPriority` on that group. No membership change follows.

Forever's level 9 `C_Intl` model supports common decimal, integer, percent and plural cases in `en_US`, `en_GB`, `de_DE` and `fr_FR`. Currency formatting and parsing cover USD, EUR, GBP and JPY. Use `C_Intl.CreateLocaleContext("de_DE")` to select independent rules. Context methods cover the modeled number and text operations. String comparison requires the active locale. Test dates, other currencies, complex graphemes and exact native rounding in game when they matter. English case conversion and character counts cover a Latin subset. Title casing and search use ASCII letters. Unsupported requests can record a fallback.

Set `ctx.state({locale={active="deDE", os="enUS", europeanNumbers=true}})` to check locale-dependent behavior. `locale.available` lists rows with `localeId`, `localeName` and optional `restricted`. On Forever, `locale.intl` overrides the derived ICU locale name. The active locale stays independent of a pending text locale change. Set `nativeRealmID`, `selectedRealmName` and `alternativeDefaultLanguageID` on `ctx.character`'s player. Supply a matching entry in `player.languages` for the alternate language.

Use `ctx.state` with `report.categories`, `chat.reportable`, `social` and `flags.scriptsDisallowedForBeta` for restrictions. Addon table tests use the target TOC's `AllowAddOnTableAccess` value. A value of 1 exposes that addon's current namespace after its load starts, except for Blizzard addons.

Use `account.allies.rows`, `account.raf` and `questSession` for social and party sync fixtures. Supply `ctx.character` with `lfg.dungeons[id]`, `eligibility` and `locks` for group finder queries.

For a shared scale on both clients, give `player.gmSurveyQuestions` one or more questions without individual answers and set `player.gmSurveyAnswers` to a dense list of nonempty labels. `GMSurveyNumAnswers()` reports its length as a chosen value. Answer indices start at one and submitted ranks start at zero.

On both clients, use `ctx.character().silenceRequests` to inspect requests for a configured channel roster member or party member. These traces establish call order and arguments only.

Use `channels.invites={{channel="Workshop",inviter="One"}}` for pending invitations. Joining or declining removes that channel's invite. On `pvp.scores` rows set `faction=0` for Horde or `1` for Alliance. The faction tab filters indexed score and stat queries until the next PvP snapshot. Select all with `nil` on Era or `-1` on Forever.

Use only the boolean `account.kioskSession.loginAvailable` for synthetic kiosk login branches. The returned fields are chosen placeholders. Treat configured kiosk start requests on either client and Forever housing reset and god mode requests as chosen. Verify request intent only. On Forever, read `account.kioskSession.godModeRequested` before replacing the account fixture.

Level 9 `ctx.state` accepts `voice` with `voices`, `voiceOptions`, `channelKeys`, `overrides[language]` and `combat.enabled`. Use `characterServices.distributions`, `boosts` and `transfers` for local service checks.

For Forever social panel tests, set `social.socialUIEnabled` in `ctx.character`. Set `social.quickJoinSupported` and `social.quickJoinEnabled` before first opening the panel to include Quick Join. These three optional flags default to false.

For community settings tests, use `ctx.state({locale={available={{localeId=11,localeName="enUS"}}}})` with your fixture IDs. The example ID is synthetic. Advance the clock after a successful club posting request to deliver its notification. Use microseconds for club ticket timestamps and seconds for creation durations.

Level 9 social fixtures use `ctx.character` for `social.clubs`, `social.finder`, `social.applications` and `lfg`. Use `ctx.state` for `voice`. Supply new application statuses in the next social snapshot to simulate server invitations. See [fixture contracts](contracts.md#character-and-c_-state-models).

## UI source, security and reload

See the [integration contract](agent-integration.md#optional-level-9-fixtures) for event initialization, protected input and table checks.

From the addon folder, use `python3 <tools-root>/tools/ui_source.py --prepare era` or `--prepare forever` to verify an existing configured checkout or download it (`ct setup --ui-source` does both clients). For a pinned level 9 comparison, run `ct test --ui-source --client era` or select Forever with `--client forever`. For level 9 plan blocks, add `--ui-source` to `ct offline`. Check `uiSourcePin` for the commit. For all runs with local UI source, check `uiSourceProviders` and `uiSourceErrors` in the confidence report. Zero providers on any configured load limits confidence to PARTIAL. An absent count gives no source coverage evidence. A panel function that throws can leave a scenario passing with PARTIAL confidence. Correct the fixture or the local source dependency before relying on that result.

Use repeatable `--ui-helper NAME` on `ct test` or `ct offline` to require specific Blizzard providers on every load. This implies `--ui-source`. Assert the addon effect separately.

For level 9 date boundaries, set `player.realmOffsetMinutes` in `ctx.character`. Use `player.serverLocalOffsetSeconds` separately for server-local timestamps. For mirror timers, `startValue` and `startScale` override only the start event payload.

At level 9, check dependency and load-on-demand saved variables at each owner’s `ADDON_LOADED`. Test a reload with the optional addon closed before opening it again. Check the load result even when an addon exists. A stock addon can return `WRONG_GAME_TYPE`.

At level 9, `ctx.reload()` preserves saved sets, edit mode layouts and running map timers. A character switch shares account settings and layouts marked `Enum.EditModeLayoutType.Account`. Layouts marked `Enum.EditModeLayoutType.Character` stay with their owner. A new test group starts with fresh stores.
