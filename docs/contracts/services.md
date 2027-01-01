# CheckThat — Services and event delivery

![CheckThat — WoW Classic Era & Forever Addon Testing Toolkit](../images/banner.png)

**[Overview](../../README.md)** · **[Quick Start](../getting-started.md)** · **[Settings & Setup](../settings.md)** · **[Commands](../commands.md)** · **[FAQ & Troubleshooting](../faq.md)** · **[Changelog](../../CHANGELOG.md)**

---

[Contract index](../contracts.md) · [Coverage](../coverage.md) · [Evidence grades](../support-rubric.md#grade-the-evidence)

Use these level 9 records to check how a request reaches a handler. A local state change, an incoming fixture and a server response establish different facts.

[Request boundaries and stock dispatch](#request-boundaries-and-stock-dispatch) · [Client services and empty overrides](#client-services-and-empty-overrides) · [Panel loading, windows and request delivery](#panel-loading-windows-and-request-delivery) · [Stock panel and service coverage](#stock-panel-and-service-coverage) · [Callback metadata and progress events](#callback-metadata-and-progress-events) · [Roster queries and session notifications](#roster-queries-and-session-notifications) · [Spell and profession queries](#spell-and-profession-queries) · [Calendar and service notifications](#calendar-and-service-notifications) · [Gameplay and merchant events](#gameplay-and-merchant-events)

## Request boundaries and stock dispatch

### Listings, bindings and command dispatch

Both Vanilla-style listing XML files call `StoreSecureReference` with
`LFGListingComment` and the comment edit box. The listing mixin clears
and copies creation fields and passes activity IDs when posting. The
harness connects only that stock field to creation state. Other reference
tags remain unresolved. Native edit restrictions still need verification
(#865).

The [binding signature](https://warcraft.wiki.gg/wiki/Patch_2.0.1/API_changes)
lists a key and an optional command for `SetMouselookOverrideBinding`.
Both censuses include the function. The harness uses the existing key
normalizer and records requests only. No observation establishes binding
precedence or whether omitting a command removes an override.

Era 1.15.9.71313 lists `SlashCmdList.TRANSMOG_OUTFIT` without a `SLASH_TRANSMOG_OUTFIT1` string. Shared/SlashCommands.lua:1660 registers the callback. ChatFrameUtil.lua:717–735 keeps callbacks even when the alias loop has no entries. The loader exposes the existing callback without adding chat commands. Era also lists the voice callback without an alias. CTProbe reports voice enabled and permitted on 71313. Shared/SlashCommands.lua:1501–1516 uses `VOICE_COMMAND_SYNTAX` and `VOICE_LEAVE_COMMAND`, both missing from the Era census. Only the pinned callback sees the supplied fixture strings. The offline check covers syntax display and leaving the active channel. Neither string nor command availability was observed in game. Forever lists both aliases. No live outfit change was measured.

Both censuses list `ChannelSetAllSilent` and `ChannelSetPartyMemberSilent` without direct CTProbe calls. A [recorded usage message](https://github.com/Ketho/vscode-wow-api/blob/master/luasrc/WikiParser/WikiText/FunctionArgument.lua#L44) identifies a channel number or name, member and silence flag. The [party annotation](https://github.com/Ketho/vscode-wow-api/blob/master/Annotations/Core/Data/Wiki.lua#L3417) lists the member and flag. The simulator requires known members and boolean flags for its request trace. Live permissions, flag coercion, moderation effects and callbacks remain unverified.

The shared SlashCommands files check game rules, kiosk mode, beta restrictions
and the script preference before calling the dump formatter. The offline
loader binds this handler only when the data-only formatter is available.
Both pinned Shared/SlashCommands.lua files also check these guards for
`SCRIPT` and `TABLEINSPECT`. The first calls `RunScript(msg)`. The second
requests a table from a return expression before opening the inspector.
The loader binds the first to the existing request recorder. The second
uses a raw data path lookup in place of compilation and records the path
in place of window creation. Frame picking and expression evaluation stay
unsupported. The census supplies handler names only. No CTProbe sample
establishes live execution or inspector behavior.

Forever ExpansionDocumentation and SubscriptionInterstitialUI specify
Clicked, Closed and WebRedirect responses. ItemInteractionUIDocumentation
and CompleteItemInteraction specify a zero-argument call after selection.
Both functions have native restrictions. Local requests do not simulate
authorization, cost checks, web navigation or completion. QuestInfo calls
`ProcessQuestLogRewardFactions()` while displaying selected log rewards.
The simulator records that request and leaves the reward rows intact.

### Unit and service requests

Both pinned UnitDocumentation files specify a single unit token for
`UNIT_MANA`. The historical Wrath AlternatePowerBar reads mana separately
from the primary resource. The simulator infers delivery from numeric
mana changes. Current live delivery and timing remain unmeasured. (gaps R1, R6)

Era UIParent defines an empty `MacroFrame_SaveMacro` at startup.
`Blizzard_MacroUI_Classic.toc` loads the editor through its XML and
replaces the function on demand. The runner checks editor creation
and save dispatch.
The startup inventory continues to report the empty function. The probe calls it before loading the editor and checks that it returns no values, keeps the editor unloaded and leaves the macro unchanged. The Era gap report records the verified dispatch separately under `verifiedAfterLoad`. The runner observes the real fixture edit with a post-hook and verifies the body by slot and name after two save calls. Only the first call dispatches an edit.

Both censuses expose [EditMacro](https://github.com/Ketho/vscode-wow-api/blob/master/Annotations/Core/Data/Wiki.lua#L3911-L3917). The stock editor passes a body with omitted name and icon. The icon selector uses the returned index. Both UIMacros documentation files declare synchronous `UPDATE_MACROS`. The fixture emits it on change, keeps indices stable after renames and treats edits as chosen. Native sorting and disk persistence remain unverified. (gap R11)

Era build 71313 returned true and an empty reason for cooldown viewer
availability and six sources for the sampled transmog query. Both pins
document cooldown catalog, override and transmog source callbacks.
SpecializationInfo documents an empty payload for pet specialization changes.
The harness compares explicit values for the same pet GUID. The Era queue
observer leaves an existing queue through `LeaveSingleLFG` while the dungeon
finder stays disabled. These fixture tests do not establish live callback timing.

Both HousingUIDocumentation files give the acquisition toast type, item
name and optional icon ID. The offline observer opts into the housing fixture
for list, tracking, favor, visit and editor callbacks. The acquisition notice
is incoming data. These observations establish no live housing availability.

Era 71313 and Forever 71346 HousingUI and HouseEditorUI declare zero-argument availability notifications. HousingCatalogCategories uses category and subcategory IDs. The storage callback takes a compound variant ID. The simulator compares enabled snapshots and reports storage changes after placement, return and destruction. The probe exercises neighborhood requests, roster updates, charters, layout edits and decoration changes against local records. Only Forever exposes the blueprint API. Its probe includes failed and successful requests. These scenarios verify listener delivery under explicit fixture conditions. CTProbe did not measure access, server decisions or timing (#877).

Only the Forever census lists the fast login, match search and prematch queries and ClearFastLogin. PlunderstormLobby, Blizzard_EndOfMatchUI and WM_WoWLabsAreaDataProvider supply call shapes in mode-specific code. The simulator assumes that clearing fast login resets only that flag. CTProbe did not measure these calls. The explicit party snapshot provides no evidence of mode availability.

Both censuses list the spectator request and target APIs. Only Forever supplies the relevant caller evidence. EventToastManager requests spectating from the loss toast. SpectateFrame reads targetName, sends a boolean direction and requests leave. WoWLabs ActionButtonOverrides passes a slot or zero. These mode-specific paths establish call shapes only. No live calls, event payloads or mode activation were verified. Era reuses those shapes only for explicit snapshots. Both clients mark the request and target paths as chosen. Era signatures remain unverified. (gap R2)

Only Era lists the global `WantsAlteredForm`. Classic MountCollection.lua:435 calls it without arguments in a player preview fallback. The shared UnitUtil and UnitAuraDocumentation support the existing `C_UnitAuras.WantsAlteredForm("player")` query. The legacy fixture uses that query for explicit booleans only. The global's live return remains unmeasured. (gap R6)

Both censuses list `C_SpectatingUI.IsSpectating`. The Forever Escape handler
reads the boolean. Era shares the explicit arena spectator flag. No live
sample establishes the Era idle result.

Both pins call [forceinsecure](https://warcraft.wiki.gg/wiki/API_forceinsecure)
before invoking handlers in SecureTemplates. Level 9 applies explicit taint
to nested calls. [Secure calls](https://warcraft.wiki.gg/wiki/Securecall)
restore the caller's previous state. The harness uses the same boundary
for script callbacks, chunks and runner steps. Native table restrictions
remain unresolved (#864). The model does not establish live taint propagation.

[Secret access](https://warcraft.wiki.gg/wiki/API:canaccesssecrets) and
[relinquishing access](https://warcraft.wiki.gg/wiki/API:dropsecretaccess)
refer to the immediate function. The simulator tracks the function identity
for the client session. The [value check](https://warcraft.wiki.gg/wiki/API:issecurevalue)
denies insecure calls. A simulated secure caller receives an unresolved
result because the harness cannot establish value provenance. No native
taint owner or live lifetime was measured.

### Battlegrounds, talents and group finders

The Forever census contains `SortBGList` with no observed call. Cata PVPFrame.lua:591 calls it before rebuilding the indexed battleground list. Mainline Blizzard_PVPUI.lua:889–890 reads rows with `C_PvP.GetBattlegroundInfo(index)`. These sources establish the list and call shape only. The simulator uses explicit ranks and stable ties. Native ordering and panel availability remain unverified.

Forever ColorManager.lua:289–291 describes override-aware item quality markup. ScrollingMessageFrame.lua:361–367 and 422–429 refresh visible font strings with history entries. SimpleFontStringAPIDocumentation lists a zero-argument `OnColorsUpdated` on both clients. The simulator resolves Forever item quality tags at text assignment and refresh from the same data as `C_ColorOverrides.GetColorForQuality`. CTProbe has no sample for the refresh. Cache timing is inferred. Era lacks this override API.

Both build snapshots contain `HUD_EDIT_MODE_NEW_LAYOUT` with the named tag `|cnPURE_GREEN_COLOR:`. The `NORMAL_FONT_COLOR_CODE` values differ between Era 71313 (`|cffffd100`) and Forever 71346 (`|cffffd200`). SharedXMLBase/Color.lua:80–88 builds the named palette from `C_UIColor.GetColors()`. The harness resolves named tags from the same captured color fields and matching codes at assignment and refresh. Tag resolution and timing are inferred. CTProbe did not observe the native refresh or rendered pixels.

Both pinned DebugTools copies call `HandleAtlasMemberCommand(assetName)` for atlases and `CopyToClipboard` for files (Blizzard_TextureInfoGenerator.lua:88). Forever Mainline ConquestFrame calls `JoinArena()` for the remaining rated choice. Era Classic ArenaFrame passes three arguments behind the TBC/Wrath gate. Only Forever models the zero-argument arena request.

The Era census contains the arena, skirmish, rated battleground and PvP information request globals. Classic ArenaFrame.lua:101–105 supplies the team index and literal flags for arena and group skirmish requests. Cata PVPFrame.lua:78–79 and 372 supplies the information and rated battleground call shapes. Those panels are outside the Vanilla load path. Both PvpInfoDocumentation files give five booleans for `PVP_TYPES_ENABLED` and no payload for `PVP_REWARDS_UPDATE`. Explicit fixtures supply those payloads. Next-frame delivery, request eligibility and server acceptance remain unmeasured. (gap R2)

Forever 71427 lists `LearnPvpTalents`. Era 71313 omits it. A [legacy addon caller](https://github.com/Drathal/wow_interface/blob/02a21fb72e1e20ce2da579cc2d8770d36860d5c3/Interface/AddOns/TalentSetManager/TalentSetManager.lua#L399-L420) passes a nonempty list of talent IDs in tier order through [a function alias](https://github.com/Drathal/wow_interface/blob/02a21fb72e1e20ce2da579cc2d8770d36860d5c3/Interface/AddOns/TalentSetManager/TalentSetManager.lua#L25-L27). A [community signature](https://github.com/nebularg/wow-selene-parser/blob/01c9f8dad3ad9fc1c7acebaaf4427b7a61e1cc51/Missing/Reference.lua) also lists numeric IDs. Only request order is simulated. There is no observed Forever result, event or evidence of active legacy UI. The pinned PlayerSpells slot template uses singular `LearnPvpTalent` (#969).

[TalentUI 7.3.5](https://github.com/Gethe/wow-ui-source/blob/7.3.5/AddOns/Blizzard_TalentUI/Blizzard_TalentUI.lua#L1650) passes the prior selection to `RemovePvpTalent`, present only in the Forever census. These callers establish argument shapes only. CTProbe has no observed results for these calls. The simulator records requests without asserting panel availability, clipboard effects, queue admission or changed talents.

Both censuses include the three legacy talent actions. [TalentUI 6.2.4](https://github.com/Gethe/wow-ui-source/blob/6.2.4/AddOns/Blizzard_TalentUI/Blizzard_TalentUI.lua) passes single IDs for pickup and removal and unpacks selections by tier. Its [learn button](https://github.com/Gethe/wow-ui-source/blob/6.2.4/AddOns/Blizzard_TalentUI/Blizzard_TalentUI.xml#L998) checks the result. Only request order and supplied outcomes are simulated. [WatchFrame 3.3.5](https://github.com/Gethe/wow-ui-source/blob/3.3.5/FrameXML/WatchFrame.lua#L1266) and pinned Wrath WatchFrame pass a quest index. Era reuses Forever's configured item cooldown. No live activation, protected authorization or native cooldown was measured.

Both censuses list the six-field flexible raid read used by [FlexRaidFrame 5.4.8](https://github.com/Gethe/wow-ui-source/blob/5.4.8/FrameXML/FlexRaidFrame.lua#L64) and the trial boost request in [CharacterCreate 8.2.0](https://github.com/Gethe/wow-ui-source/blob/8.2.0/GlueXML/CharacterCreate.lua#L2363). Forever lists the tier read in [LevelUpDisplay 7.3.5](https://github.com/Gethe/wow-ui-source/blob/7.3.5/FrameXML/LevelUpDisplay.lua#L802-L845). Era lists the arena point query in [QuestInfo 3.3.5](https://github.com/Gethe/wow-ui-source/blob/3.3.5/FrameXML/QuestInfo.lua#L290), the separate suppressed count in [FriendsFrame 8.2.0](https://github.com/Gethe/wow-ui-source/blob/8.2.0/FrameXML/FriendsFrame.lua#L2414) and the timer type request in [Timer 8.2.0](https://github.com/Gethe/wow-ui-source/blob/8.2.0/FrameXML/Timer.lua#L169). Historical callers establish argument and consumed result shapes only. Native responses and feature availability remain unverified.

Both censuses include legacy scenario and flexible raid queries. The pinned ScenarioFinder_Shared.lua reads a one-based random index, six result fields and a best choice. The target TOCs exclude that UI. Its callers supply signatures only. The historical [scenario order](https://warcraft.wiki.gg/wiki/API:GetScenariosChoiceOrder) refills a caller table. The [flex raid count](https://warcraft.wiki.gg/wiki/API:GetNumFlexRaidDungeons) is independent of the [eligible dungeon ID](https://warcraft.wiki.gg/wiki/API:GetBestFlexRaidChoice). Explicit lists and best IDs simulate those reads. CTProbe did not measure their results, eligibility rules or additional return fields.

Both censuses include the nine catalog reads. Classic LFGFrame.xml passes dungeon, shortage and reward indices. Shared LFGFrame.lua reads encounter counts, boss names, kill flags, reward caps and random slot pools. Classic LFDFrame.lua reads the best choice. The bar tuple follows the existing historical LFDFrame convention and the encounter texture follows the proposal fixture. These are signature references only. Era requires explicit catalog details. CTProbe did not observe calls or active Era finder access.

Era 71313 lists the five legacy browse actions. CTProbe reports both finders disabled. Historical [LFRFrame.lua](https://github.com/Gethe/wow-ui-source/blob/6.0.2/FrameXML/LFRFrame.lua#L420-L449) supplies the join, leave and refresh argument shapes. [LFRFrame.xml](https://github.com/Gethe/wow-ui-source/blob/6.0.2/FrameXML/LFRFrame.xml#L9) passes a sort key and line 247 passes comment text. Only explicit Era fixtures trace these calls as chosen. No Era responses, list updates or queue transitions were observed or simulated. (gaps R15, R2)

Era 71313 and Forever 71346 list `JoinLFG` and `JoinSingleLFG`. Shared `LFGFrame.lua` lines 1817–1828 pass the category after building a selection. Shared `RaidFinder.lua` line 318 passes a category and raid ID. Era uses these argument shapes for explicit request traces only. CTProbe reports both Era finders disabled. The trace does not establish a live queue response.

Both censuses include SetLFGDungeon and ClearAllLFGDungeons. Shared LFGFrame.lua clears and builds pending selections before issuing a separate join. Era uses these signatures only with a supplied selection map. Order and duplicate suppression follow the existing Forever simulation. CTProbe reports both finders disabled on Era. No successful join or live selection was observed.

Both censuses expose the four finder preference calls. Shared LFGFrame.lua uses caller-owned checkbox and collapse maps and applies header changes to matching group IDs. The Era fixture uses these signatures only when the corresponding map is supplied. No Era panel activation, native defaults or persistence were observed. CTProbe reports dungeon and raid finders disabled on Era 71313.

Era Classic QueueStatusFrame registers proposal, queue and role callbacks.
The fixture uses the existing queue and proposal snapshots for delivery.
CTProbe reports both dungeon and raid finders disabled on 71313. The probe
uses a supplied queue on Era and a local join on Forever.
Era LFGInfoDocumentation declares no arguments for `LFG_UPDATE_RANDOM_INFO`.
Addons read the random dungeon catalog on both clients. A fixture change
signals the new order independently of queue access.

Era 1.15.9.71313 CurrencyInfoDocumentation and AuctionHouseDocumentation declare
`ACCOUNT_CHARACTER_CURRENCY_DATA_RECEIVED` and `REPLICATE_ITEM_LIST_UPDATE`
as synchronous events without payloads. The Era function census lacks their
request APIs. Explicit notifications test listener delivery only. Forever
1.60.1.71346 exposes both requests. The simulator checks their separate
currency and auction paths. Only events used by the scanned addons enter the weighted report. Live activation and timing remain unmeasured. (gaps R1, R8)

Era 1.15.9.71313 and Forever 1.60.1.71346 both declare a unique, zero-argument `UI_MODEL_SCENE_INFO_UPDATED` in UIModelInfoDocumentation. ModelPreviewFrame refreshes the visible display. ClubDocumentation gives `CLUB_STREAMS_LOADED` one club ID and CommunitiesFrame checks the selected club. CTProbe lists the getters without direct samples. The harness delivers these callbacks after a scene catalog change or explicit pending club stream completion. Native timing and batching remain unmeasured. (gap R1)

The Era 1.15.9.71313 and Forever 1.60.1.71346 CTProbe inventories report Club Finder disabled. Both matching zero-argument samples report the encounter timeline unavailable. Era also reports disabled challenge mode and guild bank and no Recent Allies support. Forever reports no Recruit A Friend support and unavailable Trading Post. The corresponding generated event declarations identify service-specific actions. CommunitiesFrame listens for Club Finder availability changes. Shared MoneyFrame uses guild log and money events. Those signals stay in scope.

Both pinned UnitDocumentation files specify one synchronous direction string for
`ECLIPSE_DIRECTION_CHANGE`. The historical Cata EclipseBarFrame recognizes
`sun`, `moon` and `none`. Only Era exposes `GetEclipseDirection` in the
two censuses. Era models explicit direction changes without loading that UI. Forever accepts an incoming string only. The contract does not establish which values occur on Forever or what causes them.
Neither callback has a live timing sample.

Era 71313 and Forever 71427 `UnitAuraDocumentation.lua` specify an optional numeric continuation token followed by slot numbers for `C_UnitAuras.GetAuraSlots`. Both pinned `Blizzard_FrameXMLUtil/AuraUtil.lua` iterators pass that token back as argument four until nil or a successful callback. The simulator resumes at the next matching fixture slot and copies each result's `points` array. CTProbe recorded empty slot queries on both clients. Native token values, changes between pages and table identity remain unmeasured (gap U10, #961).

Era UnitDocumentation and the loaded BuffFrame and AuraUtil support the
player token for specialization changes. SharedTalentFrame handles tree,
entry, node, currency and configuration changes. Snapshot differences model
tree and entry changes. Era SharedTraitsDocumentation specifies a new
configuration record, a deleted ID and an empty list-update payload.
The harness infers these transitions from complete generic configurations
and pairs the empty active-specialization event with a player spec change.
Purchase and commit callbacks use the existing
trait draft. Live timing and talent panel availability are unmeasured. (gap R12)

Era PaperDollInfoDocumentation gives the group index and role for
`TALENT_GROUP_ROLE_CHANGED`. The simulator compares consecutive snapshots
using the same highest-point rule as `GetTalentGroupRole`. No active stock
listener or live sample confirms when the client sends this event.

Both ScenarioInfoDocumentation files specify the step flag, criteria ID, optional quest ID, XP and money, and zero-argument map and spell callbacks. The runner derives changes from explicit snapshots. The bonus tracker callback remains Forever-only. Neither live timing nor Era scenario availability was measured.

### PvP eligibility and scenario results

The 4.0.6 PVPFrame uses the battleground index and reads eligibility and size limits. Both censuses include the query and six lag categories. The 3.3.5 HelpFrame supplies lag arguments and the 7.3.5 HelpFrame checks form availability and throttling for feedback. Historical calls support fixture shapes only. No report is transmitted and no queue opens.

Both pinned CatalogShop outbound files save the current environment before
calling `SwapToGlobalEnvironment()`. The [API index](https://warcraft.wiki.gg/wiki/World_of_Warcraft_API)
lists the zero-argument environment functions. The simulator infers the
global predicate from table identity. Only addon functions temporarily
scoped by `pcallwithenv` can switch. The runner excludes Blizzard source
paths from addon scope changes and local diagnostics. These checks do not
establish native secure execution or live behavior.

Both censuses include [pcallwithenv](https://warcraft.wiki.gg/wiki/API:pcallwithenv) and [FrameXMLDebug](https://warcraft.wiki.gg/wiki/API:C_Debug.FrameXMLDebug). The runner accepts addon Lua closures, preserves nil result slots and rejects a protected original environment. Host functions and native taint propagation remain outside this model. The logging flag starts at zero by simulator choice.

Forever GameCursorDocumentation and the Soulbinds conduit list and tree provide the cursor arguments and virtual ID lookup. LobbyMatchmakerInfoDocumentation gives the playlist enum. Camelot excludes the Mainline queue button, so it supplies a call signature only. ArchaeologyUI checks affordability before solving. The historical Gamescom2025 kiosk checks for a pending reset. These fixtures establish no live transaction or mode availability.

Both CinematicFrame and MovieFrame XML files enable the mouse override when the cancel dialog opens and disable it on hide. CinematicDocumentation defaults the argument to false. The [frame text reference](https://warcraft.wiki.gg/wiki/API:addframetext) describes a bounded buffer across frames. The opt-in capacity and overflow rule are offline choices. The simulator produces no crash dump.

The [resistance query](https://warcraft.wiki.gg/wiki/API:ResistancePercent) and Forever UnitDocumentation give the input order. No curve is inferred. PlayerScriptDocumentation supplies separate boolean queries for insanity and splash display. The Mainline PvP panel supplies rated join signatures only. Camelot excludes the panel.

Forever CTProbe build 1.60.1.71346 reports the Trading Post unavailable. All pinned listeners for `PERKS_PROGRAM_CURRENCY_REFRESH` belong to Blizzard_PerksProgram, whose TOC excludes Camelot. The report defers that signal alone. Shared currency and activity updates remain in scope.

Both StoreUI variants register `UPDATE_EXPANSION_LEVEL`. The [event reference](https://warcraft.wiki.gg/wiki/Event:UPDATE_EXPANSION_LEVEL) gives four level arguments and an optional trial flag. Forever ExpansionTrial reads that flag. The snapshot trigger is inferred. Neither build has a measured timing contract.

CompactUnitFramesDocumentation declares a synchronous zero-argument profile load event. Both CompactRaidFrameManager setters update settings without signaling a completed load. Era SpecializationInfoDocumentation and Deprecated_Specialization_Vanilla describe the inspection query. The 2.5.4 UnitPopup supplies an arena team name when selecting a report target. The simulator stores only that selection.

LobbyMatchmakerInfoDocumentation exposes only queue membership on Era. On Forever, PVEFrame and QueueReadyButtonMixin check queue availability and party eligibility separately. BlizzCon2026Documentation and the kiosk selector use the two experience enum values. These fixtures leave the default mode unchanged.

Forever 71346 `TutorialDocumentation.lua` requires the new player restriction for the query and its synchronous event but lists no return fields. The load-on-demand `Blizzard_TutorialTutorials.lua` lines 1828–1848 read the aura effect, destination GUID and spell ID at positions 2, 8 and 12. The simulator limits these chosen values to the callback and restores the outer event after nested delivery. CTProbe has no direct sample. Era 71313 omits this query. (gap R3)

Historical InterfaceOptionsPanels and PVPUI supply the tutorial reset predicate and War Game target and map arguments. Forever world area requests use the battleground ID. The Mainline skirmish call supplies an arena ID, although Camelot excludes that panel. The Classic ReforgingUI and Forever RuneforgeCreateFrame supply the item request arguments. Request records prove local argument selection only. Server acceptance, player authorization and live activation remain unverified.

### Navigation, maps and model queries

Forever GamepadSmartNavigation imports the table returned by SecureHelper.lua. GamepadActionBars imports ActionBarFocusFX. The loader shares the stock relative-name resolver with addon Lua files during TOC loading. The addon scope, order and missing-module fallback are offline choices. No CTProbe result establishes arbitrary addon access or cross-addon imports.

Both WorldMap debug providers pass an object index or a map ID and normalized position. The GM fixture records only known targets. Era Housing/Game.lua starts a kiosk session without arguments. Forever BlizzCon2026/Glue.lua passes a duration. The requests model argument capture only. Historical Cata and 7.3.5 TalentUI calls distinguish point budgets and specialization IDs. Neither pin has live results for those reads.

The [Lua function reference](https://warcraft.wiki.gg/wiki/Lua_functions) describes signed `bit.mod`. Both censuses list it. The simulator uses the host remainder for integer dividends and nonzero integer divisors. Overflow and zero divisors remain unmeasured. (gap M5)

Era QuestDataProvider consumes `QUEST_POI_UPDATE`. The Wrath QuestMapFrame call after map selection supports reuse of the Forever refresh path. Both SocialQueueDocumentation files describe the group GUID and optional count. Queue diffs and synchronous refresh timing are simulator choices.

Both censuses list [GetInspectArenaData](https://warcraft.wiki.gg/wiki/API:GetInspectArenaData). Mainline InspectPVPFrame reads five results, but the Forever TOC excludes that file for Camelot. Era's Classic seven-field caller is restricted to other game types. Era uses the five-field fixture with the existing inspect honor reply. Neither client's response timing was measured.

The pinned `FrameScriptDocumentation.lua` files declare `SetTableSecurityOption(table, option)` on Era 71313 and `settablesecurity(table, option)` on Forever 71346. Both censuses confirm `DisallowSecretKeys` is option 1. `Blizzard_AuraContainerGroups.lua` uses that option on its aura map. Level 9 rejects explicit `rawset` with secret proxy keys on marked tables and checks retained secret proxy keys at `ctx.assertClean()` without changing table identity or reporting key data. The comment in `Blizzard_AuraContainerGroups.lua` lines 11–28 requires immediate errors for secret keys. When that file runs from the pinned UI source, level 9 guards normal lookups and assignments of absent keys in its fresh frame maps. This narrow simulation uses Lua metatables. It cannot intercept raw reads or normal access to keys already present. Only Forever stock aura maps receive this metatable check. On Forever 71427, an addon calling `AddAuraGroup` reaches `settablesecurity` at line 28 of the pinned `Blizzard_AuraContainerGroups.lua`. The offline trace follows the simulator bridge to that source line. The call limits confidence for the addon. Creating a group only in a test helper does not (#972). On Era, the retained-key audit is inferred from the option name. Neither build has a direct observation of native enforcement. Both APIs remain defaulted (#864).

On Era 71313 and Forever 71427 the manual scratch probe recorded errors with no change for all six operations on frozen tables. These were direct addition, replacement and deletion, raw addition and replacement, and metatable replacement. Level 9 replay matches all 12 operation and mutation flags on each build. The runner guards the assignment receiver in addon Lua from TOCs that mention `freeze`. This preserves key and right-hand-side evaluation before the error. The saved probes establish outcomes for plain scratch tables only. The separate key probe returned `no-secret` on Era. Forever logged 16 `ADDON_ACTION_FORBIDDEN` entries for CTProbe with unknown function names during the key probe. That count matches its 16 marking attempts but does not identify the blocked function. Discard the key comparison even though it reported completion. Live marking has been withdrawn (#971).

Both censuses include [table.freeze](https://warcraft.wiki.gg/wiki/API:table.freeze) and [table.isfrozen](https://warcraft.wiki.gg/wiki/API:table.isfrozen). The documented contract preserves identity and permits delegated writes. LuaJIT cannot enforce the full restriction through metatables. The harness checks raw entries and metatable identity on demand. Forced verification audits both frozen tables and secret keys before unloading each client. It copies the weak mode into the snapshot so that collection can remove weak entries from both tables. This is an offline audit convention. [Independent Era observations on build 68808](https://github.com/Questie/QuestieDB/blob/master/docs/table.freeze.md) support rejecting invalid arguments, explicit raw writes, metatable replacement and insert, remove and sort. The simulator applies these checks on both clients. Rejection of a hook on a frozen owner follows from the wrapper's raw write. Neither the exact error text nor live hook behavior has been measured on the pinned builds. On the older Era build, adding a field to a frozen plain table failed immediately. The level 9 harness models that error on both clients with a temporary `__newindex` guard. Addon `getmetatable` still returns nil. The guard leaves existing metatables alone and expires on client reset. Era LuaTableUtilDocumentation and Forever LuaTableExtensionsDocumentation restrict addon callers to their own tables. Level 9 rejects attempts to freeze the original global environment, standard libraries, client namespaces, Enum and Constants and their direct child tables. This identity check also covers frames present at setup. Shared widget metatables and their method tables belong to the client even when the addon creates the first instance of a widget type (#968). The exact error and ownership checks have no native sample. Unguarded writers, delegated metatables and general cross-addon ownership keep freeze defaulted (#869, #959).

Both pins declare no explicit arguments or results for model `AdvanceTime`, edit box `ResetInputMode`, model scene `TakeActor` and player model `ZeroCachedCenterXY`. The frame census supplies the receiver types. Character selection uses model time outside normal gameplay. Forever GarrisonTemplates uses the center reset after model reset. No native state changes are verified (#879).

Era exposes `StartAuction`. [The legacy API reference](https://warcraft.wiki.gg/wiki/API:StartAuction) describes its replacement by `PostAuction`. The Classic auction UI calls that replacement. A simulated legacy hook observes the arguments without posting or spending a deposit. This tests a guarded hook path and leaves live delivery unverified (#878).

Both censuses include [SetMoveEnabled](https://warcraft.wiki.gg/wiki/API:SetMoveEnabled), [SetTurnEnabled](https://warcraft.wiki.gg/wiki/API:SetTurnEnabled), [Stuck](https://warcraft.wiki.gg/wiki/API:Stuck) and [PortGraveyard](https://warcraft.wiki.gg/wiki/API:PortGraveyard). Their documented secure-only restriction drives the simulated denial. Both pinned GhostFrame.xml files call PortGraveyard from stock UI. The harness uses its existing caller classification and records blocked addon attempts for clean checks. It does not infer the native error event, taint owner or secure outcome. No live action was attempted.

Both client censuses include SetCursorPosition and SimulateMouseDown, SimulateMouseUp, SimulateMouseWheel and SimulateMouseClick. Both pins document gamepad allowances in InputDocumentation.lua and LimitedInputDocumentation.lua. Level 9 uses explicit Enum.LimitedInputType booleans. It assumes a denied click spends neither allowance. CTProbe did not exercise these calls. Hardware timing, focus eligibility, cursor motion and mouse dispatch remain unverified.

Era UnitDocumentation supplies the unit token for honor XP and booleans for faction selection, glide capability and gliding. Classic StatusTrackingManagerOverrides registers for XP, Shared MainActionBar refreshes end caps after faction selection and PlayerMovementFrameFader consumes gliding changes. The harness infers these notifications from explicit snapshots only. It does not establish live triggers, flight access or an honor level payload.

Era GlyphInfoDocumentation specifies one slot for each add, update and removal and one spell ID for use. Historical Wrath GlyphUI consumes these slot indices. That UI is outside the Era load path. The simulator compares explicit slot maps in numeric order for addon listeners only.

Forever UnitDocumentation marks rune type and power payloads secret and specifies a numeric slot. Both builds expose cooldowns. Only Era exposes GetRuneType. The simulator requires explicit type changes and uses the Forever all-secrets fixture for restricted delivery. Neither glyph nor rune fixture establishes native availability or timing.

Era build 1.15.9.71313 reports `C_Engraving.IsEngravingEnabled()` false. EngravingInfoDocumentation assigns `RUNE_UPDATED` to engraving. It stays in raw gaps and is deferred on matching disabled builds. Class rune type and power callbacks are independent.

Both pinned HybridScrollFrame files save the current environment to look up named buttons. Level 9 uses the addon's original global table for both environment queries even if the addon reassigns `_G`. Ordinary stock files keep their own export proxy. This models Lua table identity only.

Era ReforgeDocumentation defines the stat lists and six option fields. Classic ReforgingUI looks up the current reforge by ID. Explicit selections supply the data. The Vanilla UIParent has no matching panel loader. The guild bank bonus query shares the historical GuildBankUI money read only when the bank fixture enables it. Era's measured bank flag stays off.

### Stock panels and action bars

Forever uses the stock CovenantCallings, LandingSoulbinds and ArdenwealdGardening bootstrap files for load requests. ExpansionDocumentation supplies credits fields. QuestLogDocumentation and PVPMatchResults define and consume the zero-argument treasure picker notification. Cache timing, selected item results and credits contents remain unmeasured. (gap R14)

Both ErrorUtil and ScriptErrors send exception details, a message and a frame count. Forever MapCanvas reports pin errors with one frame skipped. The local trace uses the harness's 50-entry limit. Legacy HelpFrame and StaticPopup establish ticket requests. ClientDocumentation defines report arguments. No report text is retained or sent.

The two WM_DebugDataProvider files and SharedMapPoiTemplates establish the read-only debug pin fields. Forever RaidFinder reads a recommended raid after lock information arrives. MatchmakingQueueDisplay and EventToastManager supply party preference arguments. A historical PrematchUI caller supplies the optional playlist. These fixtures establish neither live availability nor service responses.

Era's SharedXML Vanilla TOC and Forever's middleclass TOC load the class library. Its private registry requires a single root per client. Both pinned libraries define empty Object initialization and subclass callbacks. The Forever ItemUpgradeUI bootstrap supplies load, show and hide functions. The MultiCast flyout callbacks, honor exhaustion tooltip and talent loader are empty on this pin. Era retains a functional talent loader.

Era 71313 lists `BuyArenaCharter` and `TurnInArenaPetition`. Forever 71346 omits both. The Era UIPanels TOC gates Classic `ArenaRegistrarFrame` to other game types. Its XML maps button IDs 1–3 to team sizes 2, 3 and 5. Its Lua defines 102 emblems and 6 borders and passes three RGB triples in the submission. The offline trace uses these argument shapes only with explicit team and arena petition fixtures. No UI activation, purchase or service reply was measured.

Both GuildRegistrarFrame definitions call TurnInGuildCharter. The fixture records a request only. Forever Anima Diversion confirmation handlers supply the talent and temporary flag. The 7.3.5 TalentUI caller supplies the PvP failure list contract. Era CharacterCreate and Forever ReadinessCheck supply the kiosk template queries. The historical Gamescom panel establishes the lobby and housing flag shapes only. No corresponding live effects were measured.

Both ActionBarFrame catalogs define a zero-argument multicast update. Classic and Shared MultiCastActionBarFrame read totem choices when handling it. The simulator uses a changed choice list as the trigger. Live timing is unmeasured. Both UIEventToastManager catalogs permit a level lookup with no results. Era's separate level display does not establish that the stock UI makes this call. (gaps R1, R12)

Wrath and 7.3.5 QuestMapFrame establish the quest ID list and visible index reads. Native sort order is unknown. Legacy QuestInfo, LFDFrame and Cata PVPFrame supply the group-size, reward-cap and rated battleground reads. BattlefieldFrame and PVPUI support recording query attempts only.

Forever MatchmakingQueueDisplay reads the queue start in milliseconds and the logout preference with its playlist. GluePartyPose and AccountStore supply roster fields. The fixture does not enable matchmaking. Both CharacterModelBase catalogs specify a false default for the one-shot flag on `ApplySpellVisualKit`. The widget records this request without rendering the effect.

The Cata and Mists PvP panels use visible War Game indices. The model retains the selected map and returns zero while its header hides it. Era ArenaFrame checks activity independently of the season number. The 3.3.5 GMSurveyUI reads one-based labels and submits zero-based answer ranks. Traces record attempts only and clear on reload.

Forever LegendaryCraftingDocumentation and LegendaryCraftingTypesDocumentation specify separate power lists, modifier lines and craft description fields. RuneforgeFrame and RuneforgeModifierSlot supply the argument order. Fixtures provide the lists and tooltip text. Native ranking and crafting outcomes remain unmeasured. ItemInteraction and ScrappingMachine handlers establish request boundaries only. (gap R14)

Forever 71346 lists `Kiosk.EnableGodMode`. The Gamescom2025 `Game.lua` world entry handler calls it without arguments. Era 71313 omits that function despite a reference in Housing UI source. The Era and Forever start calls take zero arguments and a duration respectively. The level 9 harness records opted-in requests as chosen, including the Forever housing reset. There is no observed service response or change to player abilities. (gap R4)

### Login, surveys and queue state

Era 71313 Classic/AccountLogin.lua:514–520 and Forever 71346 Mainline/AccountLogin.lua:661–667 check the first result of `Kiosk.GetKioskLoginInfo()` and unpack account, password and realm address. This is login UI evidence only. Both in-game censuses list the name. Neither CTProbe capture observed a return. The opt-in availability flag selects three fixed synthetic strings or no results. Both branches are chosen and cannot establish live access, exact return count or authentication. (gap R4)

Kiosk reads use the existing account opt-in. Era Housing and Forever BlizzCon2026, ReadinessCheck and GlueParent establish session reads. No live session or clock was measured. The Forever loader resolves POIButton before its map consumers and loads the original PetBattleUI and AdventuresFollowerTooltip callbacks. Tutorial replacements require both a reviewed empty source declaration and an empty harness method.

The Era census lists `QuestPOIGetQuestIDByIndex`. Wrath QuestMapFrame.lua uses `GetQuestPOIs` and the visible index query. The raw query uses one-based fixture list order and supplies only the quest ID. Forever lists `ClearAutoAcceptQuestSound`. The [legacy signature](https://github.com/Ketho/vscode-wow-api/blob/master/Annotations/Core/Data/Wiki.lua#L3450-L3451) takes no arguments. Mainline QuestFrame.lua calls the paired play function. Neither pin supplies a direct caller for the raw lookup or clear operation. Both behaviors are chosen. Native order, additional return values and effects on active playback remain unverified. (gaps R13, R15, R7)

Only the Era census lists `GetPreviousArenaSeasonUsesTeams`, `GetArenaTeamRosterShowOffline` and `SetArenaTeamRosterShowOffline`. No direct caller or CTProbe result establishes their signatures. Classic SlashCommandsOverrides.lua:56 reads the current season flag. Classic PVPFrameBase.lua:406 passes an explicit offline filter to the member count. The fixture uses the corresponding current-season and [guild roster](https://github.com/Ketho/vscode-wow-api/blob/master/Annotations/Core/Data/Wiki.lua#L8335-L8337) boolean conventions as chosen behavior. No implicit filter, sorting, event or cross-session persistence is assumed. (gaps R15, R2)

Both censuses expose `SetSpellbookPetAction(slot,target)`. Only Forever exposes `SetTradeCurrency(type,amount)`. The [legacy signatures](https://github.com/Ketho/vscode-wow-api/blob/master/Annotations/Core/Data/Wiki.lua#L8515-L8524) name the arguments. Neither pinned UI supplies a caller and CTProbe recorded no calls. The optional traces mark the input conventions as chosen. They provide no evidence of client acceptance, target meaning, currency balances or server effects. (gaps R12, R15, R8)

Both censuses list `GMSurveyNumAnswers`. The [legacy signature](https://github.com/Ketho/vscode-wow-api/blob/master/Annotations/Core/Data/Wiki.lua#L4015-L4016) takes no arguments. Neither pinned UI calls it. CTProbe supplied no result. The shared answer count is a chosen fixture value. No count is inferred from separate question lists. (gap R15)

Both inventories expose legacy survey and War Game queries. The 3.3.5 GMSurveyUI uses one-based question and answer indices. Historical HelpFrame checks the four Europa flags. The pinned Cata PVPFrame and 7.3.5 PVPUI define the War Game tuple. These callers establish fixture shapes only. The active clients supplied no default data or service availability evidence.

Both UserFeedbackDocumentation files specify boolean results and default notification suppression to false. The harness takes results from fixtures. Forever BrowserDocumentation and FullscreenBrowserSpinner establish the close request. Receipt traces retain timing only. Camelot tutorial logic and ExpansionTrialDocumentation establish the additional Forever call shapes. No transport or server response was measured.

Forever QueueStatusFrame and PVPHelper supply the lobby actions. Camelot FriendsFrame XML and UnitPopupShared supply the party arguments in login paths. These fixtures neither enable login features nor change membership. Era quest templates reuse the verified empty QuestInfo_ShowGroupSize callback. The loader checks each stock slot by function identity.

Forever FrameScriptDocumentation defines four script budget fields. CTProbe supplied no values. PlayerScriptDocumentation defines the weekly island visibility boolean. SharedMapPoiTemplates tests `info.type` while QuestPOIMapInfo documents `questTagType`. The test supplies the caller field explicitly. The loader publishes the two stock pet tooltip parsers from the private block in SharedPetBattleTemplates.

Both censuses list `SetPOIIconOverlapDistance` and `SetPOIIconOverlapPushDistance`. The [legacy signature list](https://github.com/Ketho/vscode-wow-api/blob/master/Annotations/Core/Data/Wiki.lua#L8451-L8456) gives one index each. Neither pinned UI supplies a caller. CTProbe captured names only. The optional trace accepts nonnegative integers as a fixture convention. Valid client ranges, returns and pin layout remain unverified.

Forever Camelot FriendsFrame uses zero-based party invite indices in its login branch. UnitPopupShared checks party state and identity there. These calls support explicit snapshots only. GuildControlUI and Social supply the Discord request paths. Classic GameDialogDefs passes an index to UnlearnSpecialization. Both censuses list this function. The [legacy annotation](https://github.com/Ketho/vscode-wow-api/blob/master/Annotations/Core/Data/Wiki.lua#L8911) lists a specialization index and a pet argument. Forever traces only explicit boolean calls with a matching catalog entry. The choice of fixture and flag type is a simulator convention. Neither client supplies a measured service outcome.

Both inventories expose achievement telemetry. Forever SplashFrame also calls splash telemetry. The harness records attempts only. Forever exposes GetRewardPackArtifactPower. The pinned PVPHonorSystem leaves the reward pack ID unset. The 7.3.5 PVPHonorSystem caller reads a numeric amount, so the fixture distinguishes zero from an absent reward.

Both LFGListInfo catalogs specify separate empty payloads for listing timeout and excess players. Supply the cause explicitly. The harness clears the entry before notifying listeners.

Both client inventories expose `IsSpellClassOrSpec`. The legacy spellbook caller supplies the return order. The pinned quest map records and LootDocumentation supply quest flags and the distinct item availability and won roll payloads. These fixtures do not establish native timing or item delivery.
Era LootDocumentation and Vanilla LootHistory agree on the roll ID and master loot flag for `LOOT_HISTORY_AUTO_SHOW`.

Both pinned experimental settings dialogs call the test CVar reset through CvarUtil. The fixture names test settings because CTProbe does not identify their native flags. Forever QueueStatusFrame reads the documented LobbyMatchmakerQueueInfo fields. Queue availability and native reset timing remain unmeasured. The Forever tutorial loader checks class callbacks against reviewed source lines and empty bytecode in RPE, Professions and PerksProgram. (gaps R3, R4)

Both LFGListInfo catalogs document failed searches, returned results and changed listings. The event probe exercises the existing premade search and advertisement report handlers independently of dungeon finder availability.

Both pins read kiosk state before enabling menu actions. GuildNews reads
the guild subset of the calendar even when the calendar button is disabled.
The harness compares guild rows across snapshots. It does not infer live
refresh timing. SecureTemplates and historical macro usage inform the
explicit running index and button. Live macro context remains unmeasured. (gap R11)
The Classic barber popup invokes the existing customization flow.
Forever GarrisonSharedTemplates checks the held item. Loot documentation
defines the quest item and currency payloads.

### Empty handlers and stock replacements

The source index verifies reviewed empty base and client methods in the
active file, including one-line declarations and inherited callbacks.
Examples include player choice, PvP results, role selection and nameplates.
Camelot checks Hardcore and guild leadership before showing the death
handoff. CTProbe recorded Hardcore inactive on both builds. Only the five
handoff dialog callbacks qualify for deferral. Shared death and guild
operations remain active.

Both PetJournalInfoDocumentation files specify one battle pet GUID for
`NEW_PET_ADDED`. Classic AlertFrames passes it to the pet alert. Journal
differences simulate acquisition after initialization. Live acquisition and
visible alerts remain unverified.

Both pinned OverrideActionBar XML files bind vehicle aim press and release.
The [3.0.2 vehicle signatures](https://warcraft.wiki.gg/wiki/Patch_3.0.2/API_changes#Vehicles)
and historical bindings support scalar request arguments. Both censuses
contain the names. No sample establishes clamping, range or response.

PetitionFrame and the guild, quest and PvP event documentation supply the
registrar, offer and update paths. The Forever Escape handler checks
spectating. QuestFrame requests auto-accept audio. SpellDisplay forwards
world loot buttons even outside interaction range. Fixtures supply the
sound kit and eligible signer. Native timing and service outcomes remain
unmeasured. (gaps R1, R2, R7)

Both EndOfMatchType definitions list Plunderstorm as the only match type
besides None. Both captures report `C_GameRules.IsPlunderstorm()` false.
The Forever map gates area selection and circle providers, and the action
bar loads the slot matcher only for Plunderstorm. Shared loot clicks and
lobby checks remain active. The loader also verifies empty catalog, hover,
ringed tooltip, slider and social callbacks by declaration and bytecode.

Both pins expose survey opening and mouse detection. WowSurveyUI and the
legacy mouse signature support a local request and a device flag. Historical
ChatFrame splits a leading opaque Battle.net name token from message text.
PartyInfo, QuestSession and AddFriendTemplates supply invite arguments.
Forever PlayerScript, Unit and RecentAllies documentation supply character
queries and the zero-argument location setting event. MatchCelebrationPartyPoseUI
checks for an extra action before dispatch. No server outcome or resistance
formula was measured.

The pinned global callback review covers the shared empty binding and multibar
functions, Era friend, chat, loot, merchant and quest callbacks and Forever
banner, tooltip and localization callbacks. A reviewed source path and empty
bytecode distinguish these from missing behavior. The active Era tooltip stays
outside that classification.

The event inventory uses the build recorded on each sample. Both timeline
availability samples in `measured-values.json` are false. The separate
enabled flag reflects player settings. The CTProbe inventories report combat
log access restricted on Forever and unrestricted on Era. A restriction
describes the capture context. It does not establish permanent unavailability.

FrameScript and SlashCommands supply the script text signature. Forever
SecureTemplates passes a unit token, button and modifier mask to ClickBindings.
The harness records those arguments without executing scripts or bindings.
ScriptWarnings and RestrictedActions define the warning text and forbidden
call payloads. The coverage probe counts supplied diagnostics, minimap pings
and item prompts separately as inbound fixtures. Only the selected trainer
description change in this group derives from a service update.

Both pins document unit form and movement callbacks and the Minimap ping
order. Forever wraps restricted ping values and reports quest blob boundaries.
The Forever talent census and historical 9.2.7 TalentUI failure handler support
reading and clearing talent IDs. Native failure conditions remain unmeasured. (gap R12)
The pinned Forever interaction manager supplies entry points for Azerite
respec, contributions, Obliterum, scrapping, Covenant Renown, Covenant Sanctum
and Soulbinds. Loader tests use stand-in panels after a successful load.

### Macros, input and client features

Both pins use SecureTemplates for macro dispatch, SlashCommands for stop
requests and GameDialogDefs for indexed URLs. URL and UIMacros documentation
describe restricted calls. Offline traces establish only the supplied arguments.
They cannot prove permission, execution or success. Era position queries reuse
the Forever Unit result shape. Era names are censused, with no direct sample.
Historical Classic PVPFrame supplies roster sort keys. PvpInfo documents the
optional query flag on the roster update.

Only Forever lists C_Trophy. Its census supplies MATCH_CONDITION_SUCCESS (57) and MATCH_CONDITION_WRONG_ACHIEVEMENT (34). GarrisonInfoDocumentation supplies the three boolean result events. The excluded Mainline Blizzard_GarrisonMonumentUI supplies index, ID, lock and preview call shapes only. The fixture assumes immediate supplied responses and a separate preview. No live result or availability was measured. Blizzard_GarrisonUI remains excluded on Camelot.

The Forever census includes all eight C_RemixArtifactUI methods. RemixArtifactUIDocumentation.lua gives the return shapes. Blizzard_RemixArtifactUI reads item details and camera IDs and clears the item on hide. Blizzard_RemixArtifactTutorialUI checks the equipped slot and specialization. The harness assumes the slot and camera catalogs survive closing the selection. No live call, season availability or panel activation was measured. Era lacks the namespace.

On Forever, TimerunningUtil distinguishes active and player seasons.
ArdenwealdGardening, LegendaryCrafting and ScrappingMachineUI documentation
provide result and event shapes. One refresh per bulk removal is a simulator
choice. Native timing remains unmeasured. The pinned Kiosk bootstrap delegates (gaps R14, R4)
only on a successful load. Camelot GameDialogDefs supplies the single nil
return from GetBindWarning. Empty callbacks for input capture, tab tooltips,
queue ownership, moved settings, action bar paging and unsupported message
deletion retain their stock implementations.

## Client services and empty overrides

The 11509 and 16001 censuses establish API presence. GameCursor documentation
separates pointer mode from held items. AchievementUI supplies search and focus
call sites. Historical achievement and LFR callers inform the stat ID lists and
explicit browse ordering. CTProbe reported LFR enabled only on Forever.
Era inventory hover and portrait fixtures do not sell items.

Forever PlayerScript and RestrictedEnvironment reference drivable areas.
PlayerInteractionManagerConstants, AnimaDiversionUI, CovenantPreview and
CovenantSanctum define the interaction types and payloads. CovenantRenown
requests catch-up state. Expansion documentation and the Camelot subscription
loader supply the interstitial route. Preferred play listeners read committed
settings. A rise in loaded archaeology history for the selected artifact
drives completion before update. Match by spell ID when both IDs exist,
otherwise by name. These are offline triggers. Live timing, server results
and availability of each service remain unmeasured. (gap R14)

The pinned source leaves three Classic sound settings, combined bag setup,
notification icons and two money scaling methods empty. Both tracks use
default tooltip anchors. Count an intentional hook only when the installed
empty function matches the documented declaration and source location.

## Panel loading, windows and request delivery

The Forever Camelot event router registers Mainline handlers and PaperDollFrame
calls Azerite entry points. Only the corresponding bootstrap Lua loads before
a panel is available. Both pins use ChatFrameBase slash callbacks to parse
war game requests. Evaluation commands remain excluded.

FrameScript documents nullable window creation. ToolWindowOwnerMixin and
TableInspector supply the method calls. The simulator applies size changes
immediately. Native focus, drag timing and rendering remain unmeasured. (gap R5)

Classic arena popups and slash handlers supply team requests. Vanilla
WorldStateFrame supplies scoreboard keys. IconIntroAnimation consumes a spell,
slot and button. Forever TutorialServices requests the bottom left bar.
QuestMapFrame orders category and quest sorts. The ranking is fixture data.
ArchaeologyUI exposes four keystone buttons. Removal order and bag reservations
are simulator assumptions. IslandsQueueUI requests reward data by quest ID.
No queue acceptance, membership change or item consumption is inferred.

## Stock panel and service coverage

Forever 71346 admits both DelvesCompanionConfiguration and CovenantToasts on
Camelot. The loader uses the configuration and choice toast scripts directly.
AuraContainerShared exports to the loader's global table during initialization.
Ordinary addons read the simulated globals. UnitFrameUtil uses native texture
methods to bypass instance overrides. SimpleFrame and SimpleVectorGraphics
describe SVG asset access. The fixture checks asset IDs, not pixels.

Both censuses include `NeutralPlayerSelectFaction`. Era 71313 `DestinyFrame.xml` lines 48 and 63 pass 2 for Alliance and 1 for Horde. Only the Mists TOC includes that file on the Era pin. An explicit neutral Era fixture records intent without opening the UI or firing a success event. Forever 71346 retains a chosen immediate response. No live confirmation timing was measured. (gap R15)

Era 71313 Classic TalentUI and PaperDollInfo separate player and pet previews.
SlashCommands and PvPInfo supply request shapes. Forever DestinyFrame accepts
Horde (1) or Alliance (2) for eligible neutral Pandaren. The quest auto-launch
query has only census evidence and needs an explicit fixture. Sanctum, Anima
Diversion, Runeforge, item interaction, scrap and DigSiteMapInfo documentation
supply fields. [Archaeology blob lookup](https://warcraft.wiki.gg/wiki/API_ArcheologyGetVisibleBlobID)
uses the last map update. None establishes live service access or timing.

The addon compartment (Forever, level 9, `tests/fake_compartment.lua`) reads TOC entries at `PLAYER_ENTERING_WORLD`, implements `RegisterAddon` and entry counts, and exposes a sorted menu whose entries invoke their click, enter, and leave callbacks; it stays hidden without an entry (source: `AddonCompartment.lua`, `Menu.lua`).

The settings panel (both clients, level 9, `tests/fake_settingspanel.lua`) opens `SettingsPanel` from `Settings.OpenToCategory` with its category list, rows, and tabs; clicking a row checkbox updates the setting and Close hides the panel (source: `Blizzard_SettingsPanel.lua`, `Blizzard_SettingsPanel.xml`, `Blizzard_CategoryList.lua`, `Blizzard_SettingsList.lua`).

## Callback metadata and progress events

The generated Era 71313 and Forever 71346 event tables mark 8 and 12 callback
events respectively. `C_EventUtils.IsCallbackEvent` reads that flag. Missing
flags default to false. Era LuaTableUtil documents indexed equality checks.
The model treats the first additional non-nil element as a mismatch.

Both NamePlateManager and AzeriteItem contracts distinguish forbidden plates
and changes to the active item. Forever uses the documented glide, delve,
archaeology and covenant fields. HelpFrame supplies the survey case index.
Legacy Era talent and item comparisons use historical callers and explicit
fixture data. Native timing, live unlocks and report submission remain unverified.

## Roster queries and session notifications

Era 11509 exposes legacy roster, craft and watch calls. Their fixtures use the
census, recorded signatures and historical Classic UI callers. Forever 16001
uses the generated loot, loot history, cooldown viewer and tracking contracts.
Both LootDocumentation files and the Era Classic LootFrame handler support
bonus roll notifications. The result preserves nine arguments including the optional currency
ID in position seven. The event probe checks delivery to an addon for these
paths, timed garrison operations on Forever, and combat lockdown and damage
meter resets on both clients. Native timing and server outcomes remain unmeasured. (gap R1)

## Spell and profession queries

| Topic or observation | Contract and evidence |
| --- | --- |
| Era spell queries (#547) | Blizzard’s SpellBookAPITransitionGuide maps level, rank, attack, talent and cooldown queries to the spell and spellbook providers. The fixture shares those rows with consumable checks. The legacy level display collects separate IDs. CTProbe establishes name availability. |
| Era craft and reputation panels (#547) | Vanilla CraftUI reads a title and a name, rank and maximum tuple. Index zero toggles all headers. ReputationFrame.xml passes selected visible indices to the legacy actions. Header, selection and watched state share the existing providers. |
| Quest offers (#545, #547) | Both QuestOfferDocumentation pins specify sender, title and quest ID for QUEST_ACCEPT_CONFIRM. The indexed lookup contracts supply levels. QuestFrame reads title and completion together. The fixture falls back to the matching active log entry for missing level and completion. |
| Class filters and panel visibility (#547) | Both pins supply ClassMenu and the SimpleCheckout inbound queries. Escape reports a visible checkout as handled and leaves it open. The harness models visibility only. Forever’s client scene manager watches open and close events. Its challenge tracker listens for earned achievements and rebuilds the category index. |
| Combat feedback (#545) | UnitDocumentation specifies five UNIT_COMBAT fields and two PARTY_KILL GUIDs. CombatFeedback consumes WOUND, flag, amount and school. The harness requires explicit outcomes and applies Forever amount and identity restrictions. |
| Inventory events (#545) | Both bag bars compare ITEM_PUSH with the backpack or equipped inventory slot. Forever’s container manager remembers closed bags for reopening after size changes. Loot and resize triggers simulate that flow. The deletion confirmation carries name, quality, bind type and quest warning. Forever adds an optional item GUID. Split stacks omit the GUID to preserve the original stack. Live ordering and split payloads remain unmeasured. (gaps R1, R8) |
| Store previews and catalog panels (#547) | The Era and Forever StoreUI and CatalogShop sources anchor item tooltips, send visibility changes and control previews. The top-up and refund inbound scripts set attributes on frames captured by CTProbe. The harness loads the matching attribute handlers and field setters. Private quantity formats show numbers only. Forever also loads the catalog gamepad helpers. No service request or transaction runs. |
| Permanent mail copies (#547) | Both MailFrame XML pins call TakeInboxTextItem. The census and letter tooltip confirm the command and the permanent copy action. The fixture creates a readable Plain Letter (8383) in a free slot. It uses the existing queued mail claim events. Live event order remains unmeasured. (gaps R1, R8) |
| Token dialogs (#547) | Both WowTokenUI pins use inbound frame attributes and private dialog scripts. AuctionPostMixin supplies the sell item GUID. The harness uses fixture quotes, explicit visibility and local pending state. It simulates refusal and confirmation without completing a sale. Private date range, balance comparison and countdown formats are placeholders because EnvironmentCleanup removes those strings. Native pricing, eligibility and final transactions remain unmeasured. (gap R4) |
| Store requests (#547) | Era’s Classic inbound file and Forever’s shared StoreUI XML provide the public wrappers. The harness connects the stock action handler to private frames for show, hide and escape. Category and product requests end at the attribute boundary. StorePublic visibility notifications stay local. Forever stringifies the context key. Era omits it. No purchase or service runs. |
| Camera centering (#547) | Both censuses expose CenterCamera. Forever TargetLogic and the center binding invoke it. The harness resets yaw and pitch and preserves zoom and the saved view slot. This is a simulation without measured angle readback. |
| Era bid attempts (#547) | The Era census lists [PlaceAuctionBid](https://warcraft.wiki.gg/wiki/API:PlaceAuctionBid). Classic Blizzard_AuctionUI passes the selected row and copper from its bid and buyout dialogs. The harness records the latest valid row request until close. Hardware input, server checks and outcomes remain unverified. CTProbe excludes this action. |
| Era auction posting (#547) | Blizzard_AuctionUI uses the sell cursor, checks PostAuction and passes confirmation on retry. AuctionHouseDocumentation defines multi-stack progress and failure events. The harness uses percentage units for the rate and a fixture price per item for each duration. The default rate of 5, stack timing and settlement are simulated. |
| Era auctions (#547) | Blizzard_AuctionData and Blizzard_AuctionUI use five percent of the current bid rounded down for cancellation. The fixture rejects sold or unaffordable rows and keeps per-list column direction. Native sort defaults and server settlement remain unmeasured. (gap R8) |
| Forever panel entry points (#753) | AuctionHouseUI, TrainerUI and GenericTraitUI use tagged bootstrap scripts. The auction and trainer scripts register with the existing player interaction manager. Only a successful load makes a panel available. |
| Spellbook commands (#547) | Era SlashCommandsOverrides passes spell names and SpellBookFrame uses slots and book types for visibility and autocast. Forever SpellBookItem and ActionBarButton query level link by spell ID. Both catalogs specify zero arguments for repeat start and stop. The fixture uses active spellbook IDs for these edges. |
| Panel transitions (#545) | Both catalogs define zero-argument show events for trainers, auction houses and trade skills. Era also defines CRAFT_SHOW. CTProbe observes trainer and auction opening. The simulator uses an explicit open flag to separate a visible panel from preloaded rows. |
| Global input and effects (#545) | Both catalogs supply a button for global mouse events, unit and index for added control effects, unit for updated effects and summons, and type and state for restrictions. Both SpellActivationOverlay documentation files distinguish one-argument glows from seven-argument screen overlays. Mouse phase order and effect matching are simulator choices. |
| Skill abandonment (#547) | Classic GameDialogDefs uses a visible row. Mainline GameDialogDefs and ProfessionsBook use the skill line ID. Both SkillInfoDocumentation files list SKILL_LINES_CHANGED without arguments. Blizzard Lua owns its profession callback. |
| Master loot and roll duration (#547) | Era uses item and player indices. LootDocumentation lists LOOT_HISTORY_ROLL_COMPLETE without arguments. The fixture treats players as eligible unless excluded. Forever restores active rolls by ID. The simulator prefers duration, falls back to timeLeft or zero and returns nil for missing rolls. |
| Raid markers (#547) | RaidMarkersDocumentation and CompactRaidFrameManager use eight slots and RAID_TARGET_UPDATE. The simulator signals changed active slots and omits native targeting. |
| Era bank slots | Vanilla BankFrame.lua compares the cost for the current purchased count with GetMoney and subtracts GetFirstBagBankSlotIndex from changed bag slots. The harness uses offset 28 as a simulation assumption. Prices come from one-based slotCosts. Missing prices cannot authorize a purchase. |
| Minimap zoom | Both MinimapDocumentation files specify a zero-argument zoom event. The main minimap emits it on changed values. Dispatch timing is simulated. |
| Chat notifications and blocked channel leaves (#545) | Era 71313 and Forever 71346 ChatInfoDocumentation give chat lines 17 and 18 fields respectively. ChatTypeInfoConstants, TextToSpeechFrame and FloatingChatFrame consume notices and sender messages. CTProbe reports voice enabled on both and pings enabled only on Forever. Forever ChannelFrame handles a prevented leave with only the channel name. ChannelList calls LeaveChannelByName. The block flag, sender requirements and delivery timing are fixture conventions. |
| Match and death event scope (#877) | Both pins restrict EndOfMatchType to None and Plunderstorm. Both route HARDCORE_DEATHS through the dedicated RaidWarning display. CTProbe recorded false for IsPlunderstorm and IsHardcoreActive on each build. A single matching false result defers SHOW_END_OF_MATCH_UI. HARDCORE_DEATHS stays active because both inventory and measured tables contain the gate. The Forever measured entry is also from 71309. Keep registration, generic mode changes and player deaths in scope. |
| Chat, nameplates and speech (#545) | Era 71313 and Forever 71346 ChatFrameOverrides, ChatFrameMenuButton, NamePlateUnitFrame, AudioAssist and TextToSpeechFrame consume these signals. Forever also distinguishes per-language permissions. CTProbe reports speech allowed but inactive and voice unsilenced on both. VoiceChatDocumentation defines utterance IDs and status codes. The fixture requires a queued request and uses explicit playback transitions. |
| Mail, bags and auctions (#545) | Both MailInfo, Container and Auction documentation pins provide the callback shapes. MailFrame closes a removed index. ContainerFrame receives a bag index. The auction delay pair gives purchase then cancellation. The harness uses explicit state and successful mail operations. |
| Gossip, quests and battlegrounds (#545) | Both GossipInfo and QuestOffer pins, GossipDataProvider and QuestFrame support the option, pin and item refreshes. PvpInfo, DeathInfo, BattlefieldFrame, PVPHelper and MapDataProviders support the battlemaster, challenge timeout, vehicle and cemetery shapes. Preserving the expiry across copied snapshots is a harness convention. No direct client timing measurements support these transitions. |
| Instance entry and preferences (#877) | Era 71313 and Forever 71346 generated events and Vanilla UIParent / Mainline EventImplementation distinguish raid welcome payloads. Era uses name, days, hours, minutes and lock flag. Forever uses name, seconds, lock and extension flags. Both daily welcomes use name and seconds. Party mismatch and taxi benchmark and low-level raid toggles have no arguments. Entry and transition timing is simulated. |
| Journal and service callbacks (#877) | Both pins document journal difficulty and loot, Adventure Map close, black market, dye and Azerite payloads. Forever also models Adventure Map inset and quest changes, digsite completion and auction item metadata. Generated signatures and UI consumers support the payloads. CTProbe supplied no matching live callback samples. |

## Calendar and service notifications

| Behavior | Source | Simulation and limits |
| --- | --- | --- |
| Calendar callbacks (#877) | Era 71313 and Forever 71346 CalendarDocumentation specifies pending state, alarm title and time, and three update error payloads. CalendarFrame formats a key alone, with a count or with a player name. | Snapshots supply the response. No reminder clock or native failure decision is inferred. |
| Auction results (#877) | Both AuctionHouseDocumentation files specify bid and expiration IDs and the deprecation notice. Forever documents a nil browse key for the addon results signal. BrowseResultsFrame handles failure. SellFrame watches message dispatch. | Query, send and response order follows the offline queue. Drops and browse failures require explicit flags. Native throttle timing is unmeasured. (gap R8) |
| Trial and unit callbacks (#877) | ExpansionTrial, MoneyFrame and tutorial consumers use trial experience, the money limit and soft interactions. Forever Unit documentation includes area changes. | The fixture uses a cap crossing, interaction counter and known area changes on stable GUIDs. |
| Forever activity callbacks (#877) | GameEvent, Minimap and GarrisonShared consume NPC, invasion, follower and mission payloads. PetBattleUI includes Camelot. ChatFrameOverrides handles DiscordChatInfo in field 18. | The cumulative XP field and guild stream routing are simulator conventions. No live delivery samples established timing. |
| Token and social notices (#877) | Both pins document token redemption indices, club errors, mute changes and voice failures. WowTokenUI receives the result before the choice. Forever also documents voice provider changes. | The simulator emits explicit token notices and compares social snapshots. No service outcome or live callback timing was measured. |
| Collection changes (#877) | Forever 71346 AlertFrames consumes scene and power IDs. RuneforgeUtil refreshes power information by ID. ContentTracking exposes distinct tracked entry and target updates. | Ownership changes announce scenes. An explicit power ID distinguishes learning from a metadata refresh. No live unlock order was observed. |
| Pet battle changes (#877) | Forever BattlePetDocumentation and PetBattleUI use owner and slot with a stat change, new value or aura instance ID. The PetBattleUI TOC includes Camelot. Era 71313 excludes Vanilla from that module. | Consecutive Forever battle snapshots supply the changes. No native battle timing or ability outcome is inferred. |
| Recruitment limits (#877) | Forever 71346 RecruitAFriendFrame reads limits from `RAF_SYSTEM_INFO_UPDATED`. CTProbe recorded `C_RecruitAFriend.IsSystemSupported()` as false. Era 71313 lacks that query. | Defer the limits response only for a matching unsupported build. Keep `RAF_SYSTEM_ENABLED_STATUS` visible on both. |
| Service responses (#877) | The pinned PhotoSharing and CatalogShop contracts describe errors. CharacterServicesPaidNameChange consumes assignment status and error. Forever CTProbe reports the Trading Post unavailable. | The probe exercises a disabled upload, closed shop, rejected assignment and closed vendor. Pending rewards use a separate query. The token confirmation stops before acceptance. |
| Progression callbacks (#877) | Both builds declare pending Azerite essence changes. Forever declares Soulbind edits, weekly rewards, shipment responses and mentor and leaver updates. CTProbe recorded no active Mythic Plus season. | Querying affixes, opening a fixture chest or changing a forge snapshot does not establish live feature availability. |
| Account callbacks (#877) | Era 71313 and Forever 71346 AccountSaveUI reads a result, folder and file on success. The save events have registration evidence only in the manifests. AccountStore documents the store, item, currency and transaction result IDs. | Explicit account snapshots drive enablement, lock and completion. Local store queries, purchase, duplicate purchase and refund exercise notifications. No file write or live purchase occurs. |
| Forever interactions (#877) | Garrison, LegendaryCrafting, CovenantPreview and IslandsQueue contracts describe the fixture callbacks. | The probe uses local building, follower and mission operations. Incoming interactions open the three panels' service paths. Delivery does not establish availability on a live character. |
| Registration without a matching trigger (#545) | Era 71313 has only off-track or commented references for `SUPER_TRACKING_CHANGED` and `HONOR_LEVEL_UPDATE`. Shared MoneyFrame registers `ACCOUNT_MONEY` only for account storage. Era's bank selects character storage and CTProbe reports `C_PlayerInfo.IsAccountBankEnabled` missing. Forever 71346 has `PLAYERBANKBAGSLOTS_CHANGED` in Vanilla BankFrame. The 71427 catalog still has no payload declaration for that event. Camelot BankFrame uses `BANK_TABS_CHANGED`. The Forever offline purchase test checks exactly one refresh with the new tab ID before a separate injection exercises the legacy handler. | All four stay unobserved. A missing query or an off-track listener cannot prove the event is disabled. |
| Equipment warnings (#545) | Era 71313 and Forever 71346 ContainerDocumentation gives the equipment slot on both builds and source location on Forever. Vanilla UIParent and Mainline GameDialogDefs route the refund and trade warnings to the pending equipment controls. | Refund eligibility and the bound trade flag select the simulated warning. Priority for overlapping flags is unmeasured. Overflow is an explicit notice. (gaps R1, R8) |
| Auction and chat notices (#545) | AuctionHouseDocumentation and AuctionHouseFrame give the notification, optional formatted ID, commodity and error payloads. ChatInfo and SocialRestrictions document suppression and regional alerts. Forever also has the regional failure and age alert. | No CTProbe sample establishes service outcomes or enforcement. |
| Corpse and summon events (#545) | Vanilla UIParent and DeathMapDataProvider, Forever EventImplementation and generated DeathInfo and Unit definitions specify instance, skinning and cancellation notices. Era supplies corpse position updates. | Snapshot transitions simulate delivery. Native timing is unknown. |
| Party and service notices (#545) | Era 71313 and Forever 71346 PartyInfo, EncounterInfo, SharedTraits and SpecializationInfo document confirmation and refresh payloads. Vanilla UIParent and Forever EventImplementation consume prompts. Forever QuestSession requests confirmation before raid conversion. SharedTalentFrame reads the trait cache. | Snapshot changes drive notices. Session termination and timer expiry are unmeasured. (gap R1) |
| Client notices (#545) | Both pins document Loot, Club, token, RestrictedActions, AddOns, System and ReportSystem events. LootFrame, StreamingFrame, UIErrorsFrame and auction views consume notices or reread status. | Explicit fixtures and local queries exercise delivery. No live timing, service availability, save threshold or macro enforcement inferred. |

## Gameplay and merchant events

| Topic or observation | Contract and evidence |
| --- | --- |
| Gameplay updates (#545) | Era 71313 and Forever 71346 PlayerScript, DuelInfo and Unit documentation specify target death, duel boundaries and normalized pitch followed by radians. CombatAudioAlertManager, UIParent or GameEvent and OverrideActionBar consume these events. The harness compares the same target GUID and requires an accepted duel. |
| Merchant and loot (#545) | Both ItemDocumentation pins, MerchantFrame and GameDialogDefs support the item link prompt and cursor confirmation. Bound and tradeable flags select the fixture path. LootDocumentation and both AlertFrames trees supply the five toast payloads. These displays do not assert loot grants or server timing. |
| Collection refreshes (#545) | Both pins declare an item ID for NEW_TOY_ADDED, no fields for the dig-site refresh and four optional fields for TRANSMOG_COLLECTION_UPDATED. Wardrobe refreshes its collection without requiring those fields. WardrobeCustomSets handles edits. CTProbe reports a limit of 25 custom sets on each build. Only Forever AlertFrames supplied the cosmetic alert consumer. Snapshot comparisons, batching and the cosmetic flag are local conventions without direct live timing samples. |
| Chat and Battle.net refreshes (#545) | Both pins use ChatFrameOverrides for disconnect and reconnect. Forever also handles regional availability. BNet.lua handles RID and CID block failures. SocialUITemplates refreshes the broadcast on BN_CUSTOM_MESSAGE_LOADED. Connection transitions, initial-message defaults and configured block failures are fixture rules. |
| Club and guild updates (#545) | Era 71313 and Forever 71346 ClubDocumentation specify member identity, presence, the invitation record, removal name and reason. CommunitiesFrame listens for finder status even with the finder off. GuildInfoDocumentation distinguishes changed rewards from a reward request reply. The rename requirement carries a boolean. The GuildRename UI uses the existing request path on both clients. |
| Voice refreshes (#545) | Both VoiceChatDocumentation pins declare separate input, output and speech voice list updates. ChannelFrame and AudioAssist consume changes. Channel display updates carry the ID and name. Member activity carries member ID, channel ID and a boolean. No matching direct CTProbe samples establish timing for these service refreshes. |
| Incoming server lines | Both ChatInfoDocumentation files use positions 5 and 13 for playerName2 and bnSenderID. Server notices may omit a sender in the fixture. These packets count only as inbound evidence. |
| Incoming message fixtures | Both ChatInfoDocumentation files specify nine addon message arguments. Chat lines carry 17 arguments on Era and an additional Discord table on Forever. CTProbe confirms default chat frame subscriptions and display behavior. Level 9 simulates prefix filtering, roster roles and local channel selection. The fixture uses neutral metadata and assumes delivery by the server. Live argument values, officer permissions and network timing remain unmeasured. (gap R10) |
| Level 9 consumes staged inventory alerts together and emits one empty `UPDATE_INVENTORY_ALERTS` if a visible status changed. | Both client censuses include `UpdateInventoryAlertStatus`. Both pinned `DurabilityFrame.lua` files read silhouette indices and colors. `PaperDollInfoDocumentation.lua` declares the event. [Historical DurabilityFrame](https://github.com/Gethe/wow-ui-source/blob/1.12.1/FrameXML/DurabilityFrame.lua#L76-L84) calls the function without arguments after a timer. Current pins have no caller or direct sample. Refresh and notification timing are chosen. (gaps R1, R8) |
| Level 9 `OpenTrainer()` changes an explicitly closed trainer to open once. It neither selects an NPC nor buys a service. | Era 71313 and Forever 71346 census names, [legacy signature](https://github.com/Ketho/vscode-wow-api/blob/master/Annotations/Core/Data/Wiki.lua#L7653-L7654) and both pinned `TrainerDocumentation.lua` files support the name, zero arguments and synchronous empty `TRAINER_SHOW` payload respectively. Neither pin has a caller or measured response. The trigger is chosen. (gap R1) |
