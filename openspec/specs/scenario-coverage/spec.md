# scenario-coverage Specification

## Purpose
Show which expected addon outcomes ran on each supported client.

## Requirements

### Requirement: Gate on observed outcomes
When a scenario manifest is supplied, ct test SHALL require exactly one passing test per declared client and scenario with every listed assertion label observed.

#### Scenario: No assertion
- **WHEN** a passing scenario runs no checks
- **THEN** coverage fails even if simulation confidence is HIGH

#### Scenario: Filtered run
- **WHEN** a filter omits a required client or scenario
- **THEN** the omitted requirement remains unresolved

#### Scenario: Pure logic
- **WHEN** a passing test verifies all required outcomes without UI interaction
- **THEN** the scenario counts as verified

### Requirement: Consistent CI result
Text, JSON and JUnit SHALL fail when any requested gate fails.

#### Scenario: Confidence threshold
- **WHEN** a passing test falls below the requested confidence
- **THEN** JUnit reports failure and the process exits with status 1

### Requirement: Verify observed event sequences
When a scenario declares an eventSequence with its checks, test and verification commands SHALL require those known client events to reach addon handlers in order, in addition to all named checks. Existing check lists SHALL retain their behavior.

#### Scenario: Repeated delivery
- **WHEN** a scenario requires two bag updates and a single dispatch reaches two addon handlers
- **THEN** the report lists one matched update and one remaining update and verification fails

#### Scenario: Unrelated deliveries
- **WHEN** only test listeners receive an event, dispatch fails, or a load names another addon
- **THEN** that dispatch contributes no evidence

#### Scenario: Reload
- **WHEN** the target handles its load before and after reload with unrelated events between
- **THEN** both loads count in order across the reload

### Requirement: Require event origin per delivery
The test runner SHALL accept an event name or an object with a known event and source simulator or injected in an event sequence. It SHALL preserve each requested entry in the matched prefix or missing suffix. A bare name SHALL continue to accept either source.

#### Scenario: Injection bypass
- **WHEN** a test directly fires the combat exit event then exits combat once
- **THEN** only one delivery can satisfy a requirement for two simulator combat exits

#### Scenario: Mixed origins
- **WHEN** an injected bag update reaches an addon before a simulated combat exit
- **THEN** the sequence can require both sources in that order

### Requirement: Separate static event knowledge from delivery
The static probe SHALL check the selected client catalog, distinguish modeled lifecycle events from other catalog names and exclude events from the headline API score.

#### Scenario: Absent event
- **WHEN** an event exists only on another client
- **THEN** the report marks it missing for the selected client

#### Scenario: Known event
- **WHEN** an event appears in the catalog outside the modeled lifecycle
- **THEN** catalog presence alone earns no measured delivery credit

### Requirement: Identify chosen default answers
The level 9 confidence report SHALL identify tracked fixed fallback calls from addon code separately from typed defaults. An observed chosen default SHALL prevent HIGH confidence for that client without changing test assertions or the strict stub rule.

#### Scenario: Idle count
- **WHEN** an addon reads the assumed display channel count before and after a reload
- **THEN** the report lists its name once and a HIGH gate fails

#### Scenario: Replaced answer
- **WHEN** a mock or measured template answers instead of the fallback
- **THEN** the call adds no chosen default

#### Scenario: Test-only call
- **WHEN** a test reads an assumed value directly and the addon does not
- **THEN** the test call does not lower addon confidence

### Requirement: Report confidence by type of claim
The confidence report SHALL give each client a level for logic, layout, drawing, event order and server answers. A type that no test touched SHALL say `NOT_CHECKED`. Drawing, event order and server answers SHALL NOT exceed PARTIAL, and no type SHALL exceed the overall level. The overall level and the `--confidence-min` gate SHALL NOT depend on the types. Finding the types SHALL NOT change the addon under test.

#### Scenario: A shadow the game does not draw
- **WHEN** an addon sets a text shadow and its test checks only the logic
- **THEN** logic is HIGH and drawing is `NOT_CHECKED`

#### Scenario: The addon reads its own frame
- **WHEN** addon code reads a size or color and the test code does not
- **THEN** layout and drawing stay `NOT_CHECKED`

### Requirement: Attribute mock answers to addon calls
Confidence SHALL report per-client counts of matched and unmatched addon mock calls by API under `mockAnswers`, without argument or result values. Unmatched calls SHALL prevent HIGH confidence in tests and verified offline blocks without changing mock behavior or strict stub rules.

#### Scenario: Unexpected arguments
- **WHEN** an addon invokes a configured mock outside every rule on one client
- **THEN** the call returns nothing and only that client records a miss and loses HIGH eligibility

#### Scenario: Intentional empty result
- **WHEN** a matching rule returns no values
- **THEN** the call counts as matched even after a dynamic replacement and reload

#### Scenario: Independent counters
- **WHEN** test code invokes a mock directly
- **THEN** the existing total call counter includes that call and the addon confidence counts exclude it

### Requirement: Align attribution with compiled addon paths
The runner SHALL use the same source directory as the TOC loader for addon event, nil read and API call attribution.

#### Scenario: Relative addon folder
- **WHEN** the TOC path starts with a relative directory component
- **THEN** levels 8 and 9 count calls from the normalized source path and earlier levels retain literal matching
- **AND** existing group mock counts remain unchanged

### Requirement: Report simulator event observations independently

The coverage tool SHALL identify callbacks received by a fixture addon from simulator actions without directly injecting event names. The report SHALL retain the independent static event inventory and exclude observations from the API score.

#### Scenario: Repeated callbacks
- **WHEN** inventory setup and a bag transfer both reach the addon with BAG_UPDATE
- **THEN** both triggers appear and the event contributes its family weight only once

#### Scenario: No observed delivery
- **WHEN** a used event does not reach the listener in these scenarios
- **THEN** the report lists the name as unobserved without inferring its live behavior

### Requirement: Inventory the full client census

The coverage tool SHALL optionally list the selected census build, callable name, implementation class and source for each global function, namespace function, distinct widget method and table function path. It SHALL count table methods independently and preserve the usage score.

#### Scenario: A function has no addon users
- **WHEN** the census contains a global that no scanned addon family calls
- **THEN** the inventory includes its implementation with zero users

#### Scenario: A numeric key holds a table
- **WHEN** a nested table has a method under a numeric key
- **THEN** the inventory checks the callable at the numeric key and leaves unknown method usage blank

### Requirement: Report empty Lua functions separately

The probe SHALL classify a client source or packaged Blizzard helper whose only instruction returns zero values as defaulted, including inside the UI source error wrapper.

#### Scenario: An extension point is present

- **WHEN** a client declares an empty function for addon hooks
- **THEN** a hook can target it and a direct call receives no substantive credit

#### Scenario: A working table includes verified extension points

- **WHEN** a table has implemented methods and verified empty client extension points
- **THEN** the table can count as modeled while each empty method counts as defaulted
- **AND** any remaining stub or unverified default prevents full table credit

#### Scenario: A one-instruction function returns an argument

- **WHEN** a Lua function returns its input
- **THEN** the probe distinguishes that return from a function with an empty body

### Requirement: Packaged high-use coverage guard
The packaged probe SHALL check headline names used by at least three addon families independently of configured UI trees.

#### Scenario: High-use default
- **WHEN** either packaged client supplies only a default or stub for a qualifying name
- **THEN** the guard fails and identifies the gap even if a local UI tree supplies an implementation

### Requirement: Character action event observations
The delivery fixture SHALL exercise vehicle exit and shapeshifting on both clients and use available PvP and specialization actions.

#### Scenario: Character actions reach the listening addon
- **WHEN** the fixture exercises each supported action
- **THEN** the report associates received callbacks with that action and leaves unavailable actions uncredited

### Requirement: Group and interaction event observations
The delivery fixture SHALL exercise group roles, role polls, ready checks, difficulty changes, quest offers and acceptance, failed purchases, merchant close, random rolls, action bar changes and spirit release on both clients.

#### Scenario: Actions remain distinguishable
- **WHEN** the fixture attempts an unaffordable purchase and closes the merchant
- **THEN** the report attributes the error to the purchase and the close callback to closing the merchant

### Requirement: Report delivered argument counts
The coverage report SHALL compare every observed callback for a used event with the documented argument range for its client. It SHALL keep receipt independent of this comparison.

#### Scenario: A callback varies across invocations
- **WHEN** one invocation falls outside the range and another fits
- **THEN** the report records the mismatch with its action and received count and preserves the observed event

#### Scenario: No documented range
- **WHEN** the listener receives a used name without an argument range
- **THEN** the report lists the name as unchecked

### Requirement: Observe collection and group actions
The fixture SHALL exercise pet changes, mount use, party invitations and ready checks, equipment sets, bank close, quest abandonment and available talent and PvP actions.

#### Scenario: Accept an invitation
- **WHEN** the addon receives a group join after accepting a party invitation
- **THEN** the coverage report associates that event with acceptance

### Requirement: Observe unit state changes
The fixture SHALL exercise player resources, healing, death, vehicle entry, spell delays and changes to interruptibility through simulator actions.

#### Scenario: A spell becomes interruptible
- **WHEN** an active cast loses its interruption protection
- **THEN** the fixture records the resulting interruptible callback with its triggering action

### Requirement: Exercise world and encounter changes
The listener fixture SHALL exercise indoor movement, player death and recovery, changes to unit identity attributes and threat, boss roster changes and encounter results.

#### Scenario: Encounter ends
- **WHEN** a completed encounter clears its final boss slot
- **THEN** the listener observes both the result and a roster change

### Requirement: Distinguish explicit incoming message coverage
The fixture report SHALL list names reached exclusively through inbound chat and addon messages and compute a second share without them.

#### Scenario: Incoming packet
- **WHEN** the fixture receives a message only because the scenario supplied an incoming packet
- **THEN** the event contributes to overall receipt and does not increase the share that excludes inbound messages

### Requirement: Observe item lifecycle callbacks
The event probe SHALL distinguish an uncached item query from an explicit load and observe bag, merchant, personal bank, book and loot actions through the addon listener.

#### Scenario: Cold query followed by cached request
- **WHEN** a cold query completes and the fixture explicitly requests the cached item
- **THEN** the listener records GET_ITEM_INFO_RECEIVED and ITEM_DATA_LOAD_RESULT under separate triggers

#### Scenario: Confirmation and completion
- **WHEN** the fixture confirms a binding item or a pending loot roll
- **THEN** the report separates the request and confirmation callbacks

### Requirement: Observe character actions
The probe SHALL exercise character transitions through level 9 actions.

#### Scenario: Flight
- **WHEN** a timed flight starts and lands
- **THEN** the addon records control loss and recovery under distinct triggers

### Requirement: Exercise engine callbacks
The probe SHALL distinguish action glows and screen overlay callbacks.

#### Scenario: Active effect cleared
- **WHEN** the screen effect and its glow clear
- **THEN** the listener reports both hide events

### Requirement: Exercise world, guild and commerce paths
The event probe SHALL drive client-supported calendar, guild, trade, profession, auction, combat and pet callbacks from simulator actions.

#### Scenario: Auction panel
- **WHEN** the probe opens and closes a simulated auction house
- **THEN** the listener reports distinct opening and closing triggers

### Requirement: Channel callback attribution
The listener SHALL distinguish incoming chat and logged addon delivery from local channel list queries.

#### Scenario: Query channel members
- **WHEN** the fixture requests a list for a channel with member data
- **THEN** the listener attributes the list callback to the query and excludes it from inbound-only delivery

### Requirement: Service action attribution
Event scenarios SHALL attribute mail, account, trade, guild, duel, group, stable, arena, widget, color, screenshot and played-time callbacks to their triggering actions.

#### Scenario: Mail outcomes
- **WHEN** a test collects money, attempts an invalid send and closes the mailbox
- **THEN** the listener attributes success, failure and close to separate actions

### Requirement: Player callback attribution
The event probe SHALL observe player changes through state and actions and distinguish local money feedback from incoming lines.

#### Scenario: Change an action in place
- **WHEN** a spell in the same slot becomes unusable
- **THEN** the listener attributes the usability callback to the state change

#### Scenario: Observe a player death
- **WHEN** the probe enables the Era death filter and enters the dead state
- **THEN** the listener records both combat log callbacks with no positional arguments

### Requirement: Character service attribution
The listener SHALL distinguish service actions, including travel, inspection, pet training, group formation, action range changes and encounter victory.

#### Scenario: Subscribe to range changes
- **WHEN** a subscribed slot changes range and usability
- **THEN** the listener observes range and usability callbacks from the slot change

#### Scenario: Complete an encounter
- **WHEN** an active encounter ends successfully
- **THEN** the listener observes the boss kill callback with encounter identity

### Requirement: Cast and grid observations
The listener SHALL record staged channel, reticle and drag callbacks from state and actions.

#### Scenario: Adjust a staged channel
- **WHEN** a channel with explicit stages and stable identity changes duration
- **THEN** the listener receives an empower update distinct from an ordinary channel update

#### Scenario: Swap two action slots
- **WHEN** an action replaces a held action on the cursor
- **THEN** the grid stays visible until the cursor clears

### Requirement: Observe layout and item feedback
The listener SHALL exercise layout, gamepad and socket callbacks through modeled actions.

#### Scenario: Activate a saved layout
- **WHEN** a local layout is saved and another is selected
- **THEN** each queued callback carries its own layout snapshot and a false reconciliation flag

#### Scenario: Commit a gem
- **WHEN** a gem is previewed, accepted and the socket window closed
- **THEN** the listener observes the cursor release, socket updates, success and close

### Requirement: Observe group formation and active input
The listener SHALL exercise premade group and input changes on both clients and dungeon queue callbacks when enabled.

#### Scenario: Resolve a dungeon proposal
- **WHEN** a pending Forever proposal is replaced with an explicit success or failure
- **THEN** the corresponding server result is delivered once and local acceptance alone cannot trigger it

#### Scenario: Change gamepad activity
- **WHEN** the current input crosses between gamepad and mouse or keyboard
- **THEN** the active flag changes once per crossing

### Requirement: Observe unit and combat state changes
The harness SHALL deliver unit, vehicle, combat, role and PvP transitions through fixture changes and actions.

#### Scenario: Reorder a party
- **WHEN** an existing party member changes slot and leaves range
- **THEN** the range callback identifies the new slot and reports false

#### Scenario: Enter combat from two sources
- **WHEN** a player fixture overlaps a combat lockdown
- **THEN** the listener receives one combat start and one end after both sources clear

#### Scenario: Enter a vehicle
- **WHEN** a vehicle entry fixture becomes active
- **THEN** both entering and entered callbacks carry the seven documented arguments

### Requirement: Observe storage changes
The harness SHALL deliver mail, trade, bag, inventory alert and bank callbacks from modeled actions and snapshot changes.

#### Scenario: Move an item from a bank slot
- **WHEN** the item moves to the backpack
- **THEN** the listener receives the changed bank slot and returning an item to the same slot produces no slot change

#### Scenario: Change an offered item
- **WHEN** a recipient changes a trade slot
- **THEN** the callback identifies that slot and repeating the same offer produces no second update

#### Scenario: Clear a paid draft
- **WHEN** the server accepts a paid draft
- **THEN** money listeners see the cleared amount and a failed submission retains the draft

### Requirement: Observe gameplay progress
The listener SHALL observe quest progress, map layers, pet actions, device connections and spellbook changes through fixture transitions.

#### Scenario: Complete a quest
- **WHEN** a quest with automatic completion reaches its goal
- **THEN** the listener receives the quest ID once even if the next snapshot reorders the log

#### Scenario: Refresh an override
- **WHEN** a replacement spell changes icon
- **THEN** the callback names its base spell

### Requirement: Observe loot history changes
The event probe SHALL exercise level 9 loot history transitions through fixture updates and record addon callbacks.

#### Scenario: Resolve an Era player roll
- **WHEN** an existing player's roll changes and the history row completes
- **THEN** the listener receives the history and player indices and a completion notification

#### Scenario: Update and clear a Forever encounter
- **WHEN** the test changes one drop in an existing encounter and then clears history
- **THEN** the listener receives the encounter ID and drop key followed by a clear notification

### Requirement: Achievement and recipe progress callbacks
The event probe SHALL observe achievement and recipe callbacks from successive level 9 snapshots.

#### Scenario: Progress on a tracked personal achievement
- **WHEN** a tracked criterion completes with a description
- **THEN** listeners receive a progress refresh, the tracked IDs and the client-specific criterion payload

#### Scenario: Learn a personal recipe
- **WHEN** the same personal recipe changes from explicitly unlearned to learned
- **THEN** listeners receive its recipe ID once

### Requirement: Equipment and ability progress
The event probe SHALL observe item level, instance size and flyout knowledge changes through addon listeners.

#### Scenario: Learn a flyout spell
- **WHEN** a known fixture slot changes from unlearned to learned
- **THEN** the callback identifies the flyout and spell and reports true

#### Scenario: Remove equipment
- **WHEN** a cursor operation reduces average item level
- **THEN** the listener receives the average item level update

### Requirement: Match and countdown callbacks
The event probe SHALL observe battleground timers, arena visibility and encounter cancellation through addon callbacks.

#### Scenario: Start an encounter during a player countdown
- **WHEN** an encounter starts before a player countdown expires
- **THEN** the listener receives one cancellation without an initiator

#### Scenario: Enter a timed battleground
- **WHEN** the player enters a battleground with a configured start timer
- **THEN** the listener receives the entry and timer events with the configured durations

### Requirement: Social and voice listener delivery
The event probe SHALL observe voice activity and account message delivery through registered listeners and separate inbound traffic from other triggers.

#### Scenario: Receive a Battle.net addon whisper
- **WHEN** an inbound account whisper matches a registered prefix
- **THEN** the addon receives the prefix, text, distribution and numeric sender ID

#### Scenario: Move a voice member between list positions
- **WHEN** the fixture reorders members without changing their IDs or activity
- **THEN** the listener receives no spurious membership or activity changes

### Requirement: Observe unit and dialog changes
The event fixture SHALL exercise soft targets, distance, level cap, gossip prompts and COD amounts on both clients.

#### Scenario: Explicit transitions
- **WHEN** a prompt appears and is withdrawn while gossip stays open
- **THEN** the fixture observes confirmation and cancellation separately

#### Scenario: Distance boundary
- **WHEN** a tracked unit moves from 249 to 250 yards
- **THEN** the distance update reports the unit outside the threshold

### Requirement: Observe loot refreshes, prompts and playback
The event probe SHALL exercise loot window updates, interaction requests, pet renames and playback transitions on both clients.

#### Scenario: Refresh master loot
- **WHEN** a selected master loot slot changes quantity and candidates under the same handle
- **THEN** listeners observe a slot update and a master list refresh

#### Scenario: Receive interaction requests
- **WHEN** a dead player receives a resurrection offer and later visits a spirit healer as a ghost
- **THEN** the probe records separate resurrection and XP loss prompts

### Requirement: Observe Era auction selection
The event probe SHALL exercise the existing cursor path into the Era auction sell slot.

#### Scenario: Select cloth
- **WHEN** the probe picks up cloth and selects it for sale
- **THEN** the subscribed addon receives NEW_AUCTION_UPDATE

### Requirement: Observe shared quest requests
The event probe SHALL exercise shared quest confirmation on Era and Forever.

#### Scenario: Receive an offer
- **WHEN** a quest snapshot adds a shared offer
- **THEN** the subscribed addon receives QUEST_ACCEPT_CONFIRM with sender, title and quest ID

### Requirement: Combat and inventory event delivery
The event probe SHALL observe addon callbacks for explicit combat hits, attributed kills, world drops, bag resizing and successful loot.

#### Scenario: Distinguish kill attribution
- **WHEN** the fixture supplies a hit followed by an attributed killing blow
- **THEN** both hits signal combat and only the killing blow signals a party kill

#### Scenario: Observe inventory transitions
- **WHEN** the probe requests deletion, resizes an open bag and successfully loots an item
- **THEN** subscribers observe the deletion request, bag closure and item push

### Requirement: Observe unit feedback and failed actions
The event exercise SHALL record addon callbacks from unit snapshots, encounter transitions, chat layout actions, failed screenshots and supported talent edits.

#### Scenario: Distinct layout notifications
- **WHEN** the exercise redocks and resets chat windows
- **THEN** the observer attributes the floating window update to redocking and the settings update to reset

### Requirement: Observe group lock and reward changes
The observer SHALL distinguish deferred lock replies, world loot updates, faction unlocks and renown level changes.

#### Scenario: Reputation rows change order
- **WHEN** a Forever fixture reorders major factions without changing their state
- **THEN** the observer receives no unlock or renown level change

### Requirement: Attribute evidence to the target revision
Inventory reports SHALL provide a comparison by client and build with census membership, provider class, reviewed probe status, live result and deferral recorded independently.

#### Scenario: A fixture belongs to a different build
- **WHEN** the captured build differs from the selected census build
- **THEN** the comparison flags the mismatch and omits the live result

#### Scenario: Shared code references a client-specific query
- **WHEN** a name appears in only one selected census
- **THEN** the other client shows absent membership without inheriting the provider or observed values

### Requirement: Account and activity evidence uses addon callbacks

The event observer SHALL exercise supported account, duel, activity and scenario changes through fixture transitions and client calls.

#### Scenario: Scenario completion

- **WHEN** a Forever scenario moves from incomplete to complete
- **THEN** the addon receives one completion callback with reward quest, experience and money

### Requirement: Distinct encounter warnings and chat messages

The event observer SHALL count chat and encounter warnings separately through addon callbacks.

#### Scenario: A targeted boss warning

- **WHEN** the test supplies a boss chat line with the target, duration and sound flag
- **THEN** the addon can read the chat line and receive the four-field warning

### Requirement: World and channel notifications reach addon listeners

The observer SHALL drive chunk, far sight and channel updates through state changes on both revisions.

#### Scenario: The channel display changes

- **WHEN** a channel leaves a list with header rows
- **THEN** the addon receives the previous display index and channel name

### Requirement: Combat and interface transitions reach listeners

The observer SHALL use state changes and journal calls for companion, interface and combat callbacks.

#### Scenario: A cooldown override changes on Forever

- **WHEN** a snapshot changes a base spell's override
- **THEN** a listener receives the base spell ID and its new override

### Requirement: Observe trade warnings and character updates
The observer SHALL exercise trade warnings, tabard changes and involuntary talent resets through character fixtures.

#### Scenario: Trade item appearance warning
- **WHEN** a Forever trade offer adds an item flagged for appearance loss
- **THEN** the observer records the warning from the trade change

### Requirement: Equipment and character notifications
The observer SHALL exercise equipment, achievement and talent signals on both clients and minimap, achievement search and bonus criteria updates on Forever.

#### Scenario: Simultaneous hand changes
- **WHEN** a snapshot replaces both hand items
- **THEN** one weapon slot notification reaches listeners

#### Scenario: Changed minimap visibility
- **WHEN** a known vignette changes its minimap visibility
- **THEN** the event supplies its GUID and new visibility

### Requirement: Observe client readiness and world changes
The event observer SHALL exercise login, rendering, trainer and companion updates on both clients and Forever navigation, scenario, survey and journal changes.

#### Scenario: Navigation arrival
- **WHEN** a Forever fixture reports arrival at a waypoint
- **THEN** the observer records the destination signal and its argument count

### Requirement: Inbound loot coverage
The observer SHALL distinguish explicit incoming loot notices from state-driven callbacks when calculating independent coverage.

#### Scenario: Event reached by a notice only
- **WHEN** only the incoming loot fixture reaches an event
- **THEN** the report includes it in inboundOnly and excludes its weight from withoutInboundShare

### Requirement: Incoming item event attribution
Event reporting SHALL keep explicit incoming item notices separate from simulated state transitions.

#### Scenario: Injected enchant completion
- **WHEN** an addon receives enchant completion only from an incoming item fixture
- **THEN** coverage counts the event as inbound only

### Requirement: Arena and barber transitions
Coverage SHALL observe arena cooldown and barber visit changes through addon callbacks on both clients.

#### Scenario: Repeated visit state
- **WHEN** the fixture updates an already open barber visit
- **THEN** the listener receives no duplicate open event

#### Scenario: Spectator cooldown changes
- **WHEN** a spectator receives a changed arena cooldown timer
- **THEN** the fixture delivers the affected unit and a general cooldown update

### Requirement: World and mission event evidence
The Forever event exercise SHALL record addon callbacks for day transitions, weather changes, mission board activity and shipment updates.

#### Scenario: New mission arrives
- **WHEN** a new available random mission appears in an existing mission list
- **THEN** the listener receives its follower type and mission ID and can read the new list

#### Scenario: Several shipments arrive
- **WHEN** the received count increases by several shipments in one snapshot
- **THEN** the listener receives one receipt notification

### Requirement: Round and progression evidence
The level 9 coverage exercise SHALL use addon listeners for pet battle transitions on both pins and keystone and covenant fixtures on Forever.

#### Scenario: Changed pet
- **WHEN** a team changes its active pet and the fixture completes a round
- **THEN** the listener records the owner and round callbacks

#### Scenario: Covenant fixture
- **WHEN** the selected covenant changes to a known ID and supplies calling slots
- **THEN** the listener observes the choice and the requested calling reply

### Requirement: Observe session and bonus roll callbacks
The event probe SHALL exercise damage meter resets on both clients and distinguish incoming Forever bonus rolls from simulated rewards.

#### Scenario: An item roll has no currency ID
- **WHEN** a Forever fixture reports an item bonus roll without currency
- **THEN** the addon receives nine arguments with nil at position seven and no inventory award

### Requirement: Dispatch item progress for an unchanged physical item
Level 9 SHALL supply item locations and prior and current values for observed Azerite XP and level changes.

#### Scenario: Replace an equipped item
- **WHEN** a fixture replaces an equipped item with another instance of the same item ID
- **THEN** the first progress snapshot for the replacement establishes a baseline without a progress callback

### Requirement: Distinguish pet and player talent previews
Era talent previews SHALL dispatch the corresponding player or pet event with talent, tab, group and points.

#### Scenario: Preview a pet talent
- **WHEN** an Era addon allocates an available pet point
- **THEN** the pet preview callback receives four values and the player preview is unchanged

### Requirement: Separate incoming arena invitations from action results
The coverage report SHALL classify an Era arena team invitation supplied only by an incoming fixture as inbound.

#### Scenario: A team invites a player
- **WHEN** the event probe supplies an invitation in a team season
- **THEN** the addon observes the inviter and team fields without joining a team

### Requirement: Empty override attribution and service callback evidence
The inventory SHALL separate verified empty stock overrides from models and record service delivery through addon observations.

#### Scenario: Empty Classic override
- **WHEN** the installed empty method matches its pinned declaration and documented reason
- **THEN** the inventory attributes the method to a client hook without model credit

#### Scenario: Artifact callback labels
- **WHEN** the probe advances loaded artifact history
- **THEN** the listener observes completion and update under the action that advanced history

### Requirement: Stock entry points and observed social and bank replies
The harness SHALL preserve Forever kiosk bootstrap and Camelot bind warning ownership and exercise actual ignore and account bank callbacks.

#### Scenario: Social and money delivery
- **WHEN** the probe adds an ignore on either client and withdraws from the Forever account bank
- **THEN** it records the ignore update on each client and the account money event on Forever

### Requirement: Inbound diagnostics and interaction loader provenance
Coverage SHALL separate supplied client diagnostics and pings from simulated causes and retain stock ownership of pinned interaction bootstraps.

#### Scenario: Probe receives a forbidden call notice
- **WHEN** the fixture supplies an addon name and forbidden call
- **THEN** the addon listener receives both strings and the observation is excluded from the share without inbound fixtures

#### Scenario: Forever interaction panel unavailable
- **WHEN** a stock interaction bootstrap cannot load its panel
- **THEN** the harness preserves the stock loader result

### Requirement: Event scope preserves raw delivery statistics
The inventory SHALL partition unobserved event names into active, deferred and restricted groups while preserving all delivery denominators.

#### Scenario: Disabled feature with exact evidence
- **WHEN** a matching build supplies a single false availability result for a reviewed event
- **THEN** the event retains its gate and remains unobserved

#### Scenario: Inconclusive evidence
- **WHEN** evidence is stale, ambiguous or a player preference
- **THEN** the event remains active

#### Scenario: Empty stock global
- **WHEN** the pinned script path and empty implementation match a reviewed global
- **THEN** the inventory identifies a client hook without simulated behavior credit

### Requirement: Mode-specific map paths and shared stock hooks
The inventory SHALL defer only reviewed Plunderstorm paths on a matching inactive capture and identify verified empty stock callbacks without behavior credit.

#### Scenario: Shared world loot widget
- **WHEN** the capture reports Plunderstorm inactive
- **THEN** the mode-specific slot matcher is deferred and the shared click handler stays active

### Requirement: Reviewed callback declarations and Hardcore handoff scope
The inventory SHALL verify empty implementations before attributing reviewed one-line callbacks and limit inactive Hardcore handoff deferrals to the reviewed dialog.

#### Scenario: Inactive Hardcore mode
- **WHEN** the matching build records Hardcore inactive
- **THEN** shared death and guild functions remain active while the five handoff callbacks are deferred

### Requirement: Premade search delivery and nested tutorial attribution
Coverage SHALL exercise premade searches independently of dungeon queues and verify nested stock tutorial hooks before attribution.

#### Scenario: Browse without a dungeon finder
- **WHEN** a premade search fails, retries successfully and reports a listing
- **THEN** the probe observes failure, results and listing update separately

#### Scenario: Class callback has no instructions
- **WHEN** a reviewed nested tutorial callback matches its pinned declaration and empty body
- **THEN** coverage classifies it as an intentional client hook

### Requirement: Era quest template callback attribution
Coverage SHALL recognize Era quest template slots that refer to the confirmed empty group size callback.

#### Scenario: An adjacent callback has a different identity
- **WHEN** a template includes the verified group size function beside another callback
- **THEN** group size attribution applies only to the matching slot

### Requirement: Source-backed tutorial and panel callbacks
The pinned loader SHALL resolve map inheritance before loading consumers and preserve existing nonempty tutorial behavior.

#### Scenario: An inherited map method is empty
- **WHEN** the vignette mixin inherits the reviewed empty POI method
- **THEN** coverage attributes the original stock callback

### Requirement: Multicast event probe
Event coverage SHALL verify multicast bar refresh through the fixture listener on both targets.

#### Scenario: Supply slot choices with a totem
- **WHEN** the probe places a totem and supplies spell choices
- **THEN** the listener observes the multicast callback with zero payload values

### Requirement: Class root hook provenance
Coverage SHALL identify empty Object callbacks only when the installed stock function agrees with the reviewed source declaration and empty bytecode.

#### Scenario: A class constructor has behavior
- **WHEN** the stock class library provides an empty subclass hook and a working constructor
- **THEN** only the empty callback receives hook attribution

### Requirement: Separate engraving availability from class rune resources
Coverage SHALL defer an unobserved RUNE_UPDATED only on matching evidence that engraving is disabled and keep the raw event gap.

#### Scenario: Disabled engraving with class resource callbacks
- **WHEN** the matching build reports engraving disabled
- **THEN** the engraving callback is deferred and class rune type and power callbacks keep their original status

### Requirement: Reviewed expansion event range
The coverage report SHALL identify the source for a reviewed expansion update range when generated metadata lacks the range and both builds match the review.

#### Scenario: Optional trial flag
- **WHEN** a reviewed expansion callback supplies four or five arguments
- **THEN** the report accepts the count and links its reference while other counts remain mismatches

### Requirement: Trading Post currency event scope
Coverage SHALL defer the vendor currency refresh on matching disabled Trading Post evidence only.

#### Scenario: Vendor is unavailable
- **WHEN** the active build reports Trading Post availability false
- **THEN** shared currency and activity updates stay active and the raw vendor gap stays visible

### Requirement: Observe scenario transitions independently of perks
Coverage SHALL exercise configured scenario snapshots on each client with ScenarioInfo independently of the perks service.

#### Scenario: Era scenario callback evidence
- **WHEN** the event observer exercises Era scenario fixtures
- **THEN** it can record map, spell, criteria, stage and completion callbacks without enabling gameplay

### Requirement: Pet collection observation after initialization
Coverage SHALL observe new pet additions through journal changes on both clients.

#### Scenario: Collect a known species
- **WHEN** the initialized journal gains a collected GUID
- **THEN** the callback receives the GUID and can resolve its species through the updated journal
- **AND** repeating the same snapshot sends no additional callback

### Requirement: Unobserved event source evidence
The pinned UI source report SHALL list unobserved events with scope, gate, usage and manifest payload evidence separately from delivery.

#### Scenario: An event literal appears in multiple files
- **WHEN** loaded and excluded Lua files reference an unobserved event
- **THEN** their paths appear in separate columns and comments and generated API documents supply no references

#### Scenario: Wrong event source revision
- **WHEN** the manifest names a different source pin
- **THEN** inventory setup rejects the mismatch

### Requirement: Exercise Era queue and trait callbacks without panel activation
The observer SHALL use explicit queue state on Era and existing purchase and commit actions for trait callbacks.

#### Scenario: Disabled finder
- **WHEN** the Era observer exercises queue and proposal callbacks
- **THEN** it supplies queue state without joining a dungeon

#### Scenario: Trait commit retry
- **WHEN** a configured Era commit fails and a second draft succeeds
- **THEN** the observer records both failure and configuration update callbacks

### Requirement: Isolated offline housing event observation
The observer SHALL distinguish the incoming housing item notification from callbacks driven by simulated service operations.

#### Scenario: Fixture visit
- **WHEN** the observer enables a housing fixture and exercises ownership, tracking, favor, visiting and editing
- **THEN** it records the delivered callbacks, counts the acquisition notice as inbound only and resets the fixture

### Requirement: Observe Era queue removal
The observer SHALL exercise the existing queue removal API with dungeon finder access disabled.

#### Scenario: Remove the supplied queue
- **WHEN** LeaveSingleLFG removes the supplied Era queue
- **THEN** the observer records LFG_UPDATE and LFG_QUEUE_STATUS_UPDATE

### Requirement: Observe Era generic configs and active selection
The observer SHALL exercise Era generic config additions, deletions and active player specialization changes.

#### Scenario: Change unlocked specialization
- **WHEN** a snapshot selects a different unlocked specialization in the same group
- **THEN** the observer sees both the player unit event and the active specialization event

### Requirement: Independent idle widget evidence
The coverage report SHALL identify W23 as the source of the idle widget reads and preserve the inventory as a separate check.

#### Scenario: Compare the later Forever capture
- **WHEN** the two Frame getters agree with the independent 71346 capture
- **THEN** their comparison records agreement and their W23 provider remains modeled

### Requirement: Observe catalog and direction changes
Event coverage SHALL exercise fixture changes through the character runner.

#### Scenario: Era listener delivery
- **WHEN** the probe changes Eclipse direction and supplies then removes a random dungeon pool
- **THEN** the listener observes one direction argument and zero catalog arguments on each respective callback

### Requirement: Observe color override delivery on each build
Event coverage SHALL observe both color events on each build.

#### Scenario: No Era setter
- **WHEN** the probe supplies and resets an Era color override
- **THEN** a listener receives the update and reset without a simulated Era setter

### Requirement: Observe class slot callbacks
The event probe SHALL distinguish glyph use from slot changes and class runes from engraving.

#### Scenario: Explicit snapshots
- **WHEN** the probe changes glyph slots on Era and rune types on both clients
- **THEN** listeners observe the separate glyph use and slot transitions on Era and a rune type update on each client

### Requirement: Observe both research paths
The event probe SHALL observe map opening, survey outcomes and research closure on each build.

#### Scenario: Client-specific research closure
- **WHEN** the probe closes research
- **THEN** it changes the explicit open state on Era and calls CloseResearch on Forever

### Requirement: Observe Era player transition events
The event probe SHALL exercise explicit Era changes independently of unavailable game calls.

#### Scenario: Era listener coverage
- **WHEN** the probe supplies eligible faction, honor and complete glide transitions
- **THEN** listeners observe faction success, honor XP, glide capability and gliding callbacks

### Requirement: Verify stock editor dispatch separately from startup
The UI source report SHALL keep the startup provider and report verified load-on-demand behavior separately.

#### Scenario: Era editor replaces its placeholder
- **WHEN** the pinned editor replaces MacroFrame_SaveMacro and dispatches the changed text once to EditMacro
- **THEN** the Era gap report and requested helper output identify that dispatch while preserving the empty startup provider

#### Scenario: A load succeeds without a verified replacement
- **WHEN** the targeted probe fails or omits the expected dispatch evidence
- **THEN** verification fails without assigning post-load credit

### Requirement: Scope suggested raid selection to raid finder availability
The inventory SHALL defer GetBestRFChoice only with one false boolean raid finder gate for the matching client build. The raw entry and implementation class SHALL remain in the census.

#### Scenario: Disabled raid finder
- **WHEN** the matching capture reports the raid finder disabled
- **THEN** the suggested raid and raid choice order are deferred
- **AND** shared role, lock, queue and flexible raid queries remain active

#### Scenario: Ambiguous gate
- **WHEN** gate observations disagree or contain multiple values
- **THEN** the suggested raid remains active

### Requirement: Separate static caller leads
The source inventory SHALL list other Lua callers and XML handlers independently of loaded Lua callers.

#### Scenario: Call in a skipped file and an XML handler
- **WHEN** a missing function appears only in a skipped Lua file and an inline XML script
- **THEN** the gap evidence names both files without adding a loaded caller

### Requirement: Reviewed request and outcome evidence
The inventory SHALL distinguish reviewed request-only providers from simulated outcomes per client without changing coverage classes, census totals or observed live results.

#### Scenario: Finder request has different outcomes
- **WHEN** Era records a join request and Forever simulates the queue
- **THEN** both remain modeled and the revision report identifies the distinct scopes

#### Scenario: Provider no longer matches
- **WHEN** a reviewed function uses a different provider
- **THEN** its previous scope is absent from the inventory and scope totals

#### Scenario: Addon requests an Era join
- **WHEN** an addon records a batch or single dungeon request
- **THEN** the confidence report attributes the chosen call to the addon and cannot grant HIGH from the request

### Requirement: Reviewed request confidence ceiling
Level 9 SHALL limit confidence to PARTIAL or lower when addon code calls a reviewed request-only provider for that client. It SHALL preserve caller filtering and unsupported-call diagnostics.

#### Scenario: Addon requests rated information
- **WHEN** an addon calls RequestRatedInfo and the test confirms the request
- **THEN** the assertion passes and the HIGH gate fails on both clients

#### Scenario: Test setup requests information
- **WHEN** only test setup calls the request provider
- **THEN** that request does not lower addon confidence

### Requirement: Audit simulator callback argument types
The delivery report SHALL compare supplied primitive argument types with the selected client's documented fields without recording argument values or changing delivery totals.

#### Scenario: A callback has correct arity and a wrong primitive
- **WHEN** the probe receives a number where a string is required
- **THEN** the report identifies the event, trigger, one-based position, expected type and received type
- **AND** the arity report stays unchanged

#### Scenario: A field is opaque or lacks type metadata
- **WHEN** a callback supplies an opaque type or a manifest or trace lacks field types
- **THEN** the report lists that event as unchecked for types and retains the available arity checks

#### Scenario: A nullable primitive is omitted or nil
- **WHEN** the callback omits an optional trailing primitive or passes nil at its position
- **THEN** the report records no type mismatch for that field

### Requirement: Audit callback aliases against build evidence
The simulator callback report SHALL use matching build declarations for structure and numeric enumeration checks and keep secrets unchecked.

#### Scenario: Enumeration needs numeric evidence
- **WHEN** the client's integer enumeration values and payload declaration agree on the build
- **THEN** a string instead of a numeric bag index is a type mismatch
- **AND** absent or mismatched evidence leaves that alias unchecked

#### Scenario: Absent required GUID
- **WHEN** the callback reports nil at a required WOWGUID position
- **THEN** the report lists the event, trigger and position for review without claiming live agreement

#### Scenario: Secret argument
- **WHEN** the probe receives a secret proxy
- **THEN** it records only the secret marker and leaves the underlying type unchecked

### Requirement: Attribute literal hook registrations to client functions
The scanner SHALL count literal hooks on known global, namespace and direct table functions separately from calls. The probe SHALL flag forbidden hook targets as missing.

#### Scenario: Table hook without invocation
- **WHEN** an addon registers a literal method hook on a known global namespace
- **THEN** the hook counts under the qualified name without credit for calling the method

#### Scenario: Local owner
- **WHEN** a local table shadows a client namespace at registration
- **THEN** the scan gives no client hook credit for that table

### Requirement: Count event names from the event registry
The scanner SHALL use the event manifest's events collection for event names.

#### Scenario: Payload type string
- **WHEN** a literal matches only a payload field type
- **THEN** the scanner records no event for that literal

### Requirement: Separate verified startup placeholders from unfinished work
The inventory SHALL report a verified replacement separately in gapWork without changing the startup provider, its defaulted class or its fidelity score.

#### Scenario: Empty startup save and functional loaded editor
- **WHEN** the startup save neither loads the editor nor edits the macro and the loaded save persists the expected edit exactly once
- **THEN** the work report counts the empty startup provider under verifiedAfterLoad and retains its dispatch evidence

#### Scenario: Premature edit
- **WHEN** the startup save edits the macro before the editor loads
- **THEN** the probe fails and awards no post-load verification

### Requirement: Distinguish reproduced stock scene errors from missing harness behavior
Level 9 SHALL preserve direct stock reset and rotate button load errors. The inventory SHALL keep matched failures defaulted and identify them separately from unresolved dependencies.

#### Scenario: Stock failure reproduced
- **WHEN** a pinned button load fails on the absent base OnLoad and the isolated client file gives the same error
- **THEN** the work report counts a verified stock error without awarding behavior credit

#### Scenario: Packaged fallback
- **WHEN** the installed method lacks its dependency and no matching stock provider ran
- **THEN** the missing dependency remains unresolved

#### Scenario: Normal template creation
- **WHEN** an addon creates the scene control frame from its template
- **THEN** the parent initializes the buttons without invoking the two unbound child load methods

### Requirement: Recording label isolation
The inventory SHALL classify the installed provider independently of explicit mock labels.

#### Scenario: Recording label isolation
- **WHEN** a recording names a census stub
- **THEN** the stub keeps its classification

### Requirement: Incoming trigger attribution
The event report SHALL exclude events observed exclusively through incoming- triggers from independent delivery credit.

#### Scenario: Mixed sources
- **WHEN** an incoming notice and an independent action both deliver an event
- **THEN** independent delivery credit remains for that event

### Requirement: Snapshot event provenance
The report SHALL distinguish Era incoming snapshot notices from Forever currency and auction requests.

#### Scenario: Different request surfaces
- **WHEN** both clients exercise the account currency and auction replication listeners
- **THEN** only Era gives these callbacks inbound-only attribution

### Requirement: Full event inventory independent of addon usage
Inventory reports SHALL evaluate the matching client event catalog from the same listener output as the usage report, preserving separate denominators and gate splits.

#### Scenario: No addon uses an observed event
- **WHEN** the fixture receives a catalog event outside scanned usage
- **THEN** the catalog records its triggers and checks its payload without changing the usage report

#### Scenario: Stale event catalog
- **WHEN** client, interface or build differs between the catalog and census
- **THEN** inventory reporting fails before publishing mismatched catalog totals

### Requirement: Exercise modeled services outside addon usage
The event probe SHALL exercise existing service providers and distinguish actions from supplied notices without assigning extra addon usage weight.

#### Scenario: Commerce
- **WHEN** a fixture accepts an attachment warning and sends mail
- **THEN** the listener observes the lock, attachment update, unlock and successful send on both clients

#### Scenario: Auction outcomes
- **WHEN** the Forever fixture bids, buys, cancels and posts with a confirmation
- **THEN** the listener distinguishes the outcomes from a rejected post

#### Scenario: Social and character services
- **WHEN** the fixture uses community, voice, quest session, aura and pet operations
- **THEN** the report attributes their callbacks to the actions and checks the catalog payloads

#### Scenario: Supplied notifications
- **WHEN** the fixture supplies loot availability or a war game invitation
- **THEN** receipt alone adds no independent service credit

### Requirement: Service and world callback evidence
The catalog probe SHALL distinguish action outcomes and supplied notices through registered listeners on both builds.

#### Scenario: Socket confirmation
- **WHEN** a test previews a refundable item and then attempts to complete a binding change with a locked source
- **THEN** the report distinguishes the refund prompt, binding confirmation and failure

#### Scenario: Simulated transactions on Forever
- **WHEN** the fixture confirms a valid commodity quote and repeats the confirmation
- **THEN** the listener attributes the purchase and rejection to separate actions

#### Scenario: Supplied and requested status
- **WHEN** the fixture supplies ticket availability and requests the current support status
- **THEN** availability is incoming-only and the response remains visible without claiming a documented argument count

### Requirement: Feature gate attribution for catalog actions
The inventory SHALL retain unobserved events in the catalog when a matching false service gate defers their implementation.

#### Scenario: Disabled Club Finder
- **WHEN** the client reports Club Finder disabled on the same build
- **THEN** application updates are deferred while availability changes and unknown names remain active

#### Scenario: Guild bank cash flow
- **WHEN** bank tab actions are disabled
- **THEN** the tab note update can be deferred while shared guild log events stay active

### Requirement: Catalog event reference evidence
The pinned source scan SHALL report unobserved catalog events separately from addon listener gaps and distinguish loaded Lua, other Lua and XML references.

#### Scenario: Unused template
- **WHEN** an XML template references an unobserved catalog event
- **THEN** the report includes the XML reference without granting event delivery credit

### Requirement: Service callback attribution
Catalog coverage SHALL distinguish incoming service state from callbacks caused by addon requests on the same client.

#### Scenario: Era multi-stack cancellation
- **WHEN** the listener observes a multi-stack post, one completed stack and cancellation
- **THEN** the start and progress callbacks identify the post and the failure callback identifies cancellation

#### Scenario: Forever instance vote
- **WHEN** the harness starts a vote, submits a response and advances through expiry
- **THEN** the listener attributes the start, update and finish to those respective actions

### Requirement: Isolated game mode events
Catalog coverage SHALL defer HARDCORE_DEATHS and SHOW_END_OF_MATCH_UI only with exact-build false evidence for their respective Hardcore and Plunderstorm modes.

#### Scenario: Inactive mode
- **WHEN** matching evidence reports both modes inactive
- **THEN** player deaths and shared game mode updates remain in scope

### Requirement: Fallback and injected event holdouts

The offline addon report SHALL preserve the names of unmodeled calls and defaults by client. Scenario matching SHALL distinguish an injected notification from a simulator trigger.

#### Scenario: Fallbacks in a passing addon test

- **WHEN** a passing test uses unresolved API answers
- **THEN** the client report identifies the fallback names and misses a HIGH confidence gate

#### Scenario: A listener receives only an injected event

- **WHEN** the same addon listener is tested against injected and simulator requirements
- **THEN** only the injected sequence is verified

### Requirement: Keep duplicate checks independent of test name filters
When a required scenario runs, the gate SHALL count every registration for that scenario on the same client, including tests filtered by name in other files.

#### Scenario: Name filter hides the second definition
- **WHEN** a passing test is selected and another test for the same client and scenario is filtered out
- **THEN** the gate reports a duplicate without executing the filtered test

#### Scenario: Separate implementations for the two clients
- **WHEN** the same scenario has one applicable registration on each client
- **THEN** neither client receives a duplicate from the other client's registration

### Requirement: Attribute uncertain merchant resale prices

Level 9 SHALL report addon calls that depend on assumed resale prices as chosen defaults and preserve supplied and recorded prices, including zero.

#### Scenario: Resale relies on a fallback

- **WHEN** an addon checks sale eligibility or attempts a sale with a missing or estimated price
- **THEN** the confidence report lists the affected call and cannot award HIGH confidence

#### Scenario: Purchase without a resale check

- **WHEN** an addon only buys an item whose resale price is unknown
- **THEN** the unused resale estimate does not reduce confidence

### Requirement: Reject conflicting assertion labels

A required label SHALL receive no credit if any assertion with that label fails during the same test, including a caught assertion failure.

#### Scenario: Repeated label with a caught failure

- **WHEN** a test passes and fails the same required label in either order and catches the error
- **THEN** the test can pass but the scenario remains unverified and lists that label under missing checks
- **AND** independent labels with only successful checks retain credit

### Requirement: Attribute simulator calls to scenarios

A required scenario with one matching test SHALL retain its own measurement and mock counts and observed simulator limitations. Client totals SHALL continue to include all tests.

#### Scenario: Two tests use different providers

- **WHEN** a test relies on a chosen default and another test in the same file supplies a mock
- **THEN** the scenario details distinguish these calls and preserve measurement counts across reloads
- **AND** passing assertions retain their verified status independently of simulator confidence

### Requirement: Verify callable and structural assertion evidence
Required scenario labels SHALL receive credit only for callable error checks and structurally present fields in table comparisons. Reusing a rejected label SHALL NOT restore credit in the same test.

#### Scenario: Missing callback
- **WHEN** a required raises check receives a non-callable value and the attempted call throws
- **THEN** ordinary test execution retains the error result and the scenario lists the missing check

#### Scenario: Hidden callable
- **WHEN** a real call metamethod raises the expected error behind a protected metatable
- **THEN** the label remains eligible for credit

#### Scenario: Lazy setting
- **WHEN** a structural comparison succeeds only because a missing key on either side is supplied by a metatable
- **THEN** the required label remains unverified even if the lookup populated the missing key
- **AND** an independent explicit comparison of the effective value can verify its own label

### Requirement: Attribute usage to the host addon clients
The corpus scan SHALL select host clients from the addon and subaddon TOCs outside recognized embedded library folders. It SHALL still count the libraries for supported clients.

#### Scenario: A dependency supports additional clients
- **WHEN** a Forever host bundles a library targeting both clients
- **THEN** the library TOC does not add the host to the Classic Era ranking
- **AND** the library usage still contributes on Forever

#### Scenario: A separate addon targets both clients
- **WHEN** a sibling addon TOC or standalone library root names both clients
- **THEN** both client declarations are retained for that root

#### Scenario: A login snapshot omits verified optional names
- **WHEN** the Forever player choice module is absent during the login census
- **THEN** the scan recognizes the four previously censused frames and the option mixin declared by the pinned module without assuming they are loaded

### Requirement: Keep support decisions separate from provider evidence

The pinned UI report SHALL classify unresolved client behaviors by reviewed client, build and exact name. It SHALL keep the underlying inventory, trace targets and confidence evidence unchanged.

#### Scenario: Excluded operational effect
- **WHEN** a reviewed operator action appears in the matching inventory
- **THEN** the scope report shows it as excluded, with no supported behavior credit and no exclusion of sibling reads

#### Scenario: Unreviewed change
- **WHEN** a new name or build appears, or a reviewed gap disappears
- **THEN** the report identifies the change for review without transferring a decision or declaring a verified fix

#### Scenario: Independent coverage commands
- **WHEN** a maintainer runs ordinary coverage without an event sample
- **THEN** the command still prints its standard summary

### Requirement: Check required addon decisions independently of native evidence

The offline suite SHALL distinguish mock score decisions, simulated bank refreshes and injected legacy delivery. These regressions SHALL leave native scoring and legacy trigger confidence unchanged.

#### Scenario: Era team scores
- **WHEN** an addon compares asymmetric team results after a score update
- **THEN** the regression distinguishes a close result, a shutout and swapped teams, without attributing supplied scores to the game

#### Scenario: Forever bank tab purchase
- **WHEN** a tab is purchased in a simulated bank
- **THEN** a listener sees the new tab exactly once before any injection, and a separately injected legacy callback can exercise that handler again

### Requirement: Distinguish critical outcomes and their supporting evidence
The verifier SHALL separate named scenario execution, successful offline checks, conditional dependencies and current live step agreement for each client. An author-supplied answer in a required scenario SHALL prevent an unconditional compatibility claim.

#### Scenario: Controlled answer
- **WHEN** a required scenario passes using a matched mock and all live cards agree
- **THEN** the report retains the assertion result and live evidence but identifies the conditional scenario and withholds verification

#### Scenario: Missing capacity refresh
- **WHEN** only the maximum power changes after a player spends power
- **THEN** each simulator must detect a removed maximum power listener from the resulting stale display

### Requirement: Prove pilot assertions can detect the intended fault
The release pilot SHALL reject a clipped selected label on either horizontal edge and SHALL require independent fault detections in the intended scenario on each client and UI provider.

#### Scenario: Empty replacement assertion
- **WHEN** a broken row escapes its required assertion or fails only at a different assertion
- **THEN** the pilot cannot certify that workflow

### Requirement: Preserve failed runtime observations without credit
The pinned trace SHALL distinguish listener registration, simulator delivery and operation use by client and build. It SHALL retain failed observations on request without granting credit.

#### Scenario: Failed pinned test
- **WHEN** a failed test observes a scoped name and the maintainer opts to retain the diagnostics
- **THEN** the trace returns failure and leaves every candidate for that client unresolved without exposing private failure details

### Requirement: Identify addon-inferred results
The simulator SHALL keep addon-inferred score pairs distinct from measured answers and unsupplied defaults. Inferred calls SHALL remain traceable and SHALL limit confidence.

#### Scenario: Era completed match
- **WHEN** a completed Era battleground supplies current and maximum points per team
- **THEN** a score callback reads the supplied pair for its requested team, with an inferred scope and conditional confidence

#### Scenario: No score for this team
- **WHEN** the requested team is absent or its match has been replaced
- **THEN** the ordinary default remains visible without deriving a score from the winner

#### Scenario: Other clients
- **WHEN** a Forever addon reads the same API
- **THEN** the Era inference supplies no answer

### Requirement: Report bounded inferred workflows
The simulator SHALL distinguish an exercised inference from a client observation and a mock. It SHALL preserve the ordinary fallback when an optional assumption is absent. An inferred result SHALL limit confidence and remain traceable.

#### Scenario: Indexed result with an unknown layout
- **WHEN** an addon reads a supplied result in a matching context
- **THEN** it reads the selected values with their supplied arity and nil positions and cannot mutate the stored result

#### Scenario: An unavailable listener
- **WHEN** a test selects a build-specific unavailable registration and the addon attempts that registration
- **THEN** the new listener cannot receive the event and the result is conditional, without changing unrelated subscriptions

#### Scenario: No cross-client inference
- **WHEN** a test supplies client-specific data
- **THEN** it does not install a method absent from that client or enable a disabled service
