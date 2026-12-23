# addon-verification Specification

## Purpose
Combine independent signals for testing addons on Classic Era and Forever.

## Requirements

### Requirement: Distinguish observed and approximate answers
The report SHALL record the names of measured-value calls actually answered by the simulator and distinguish nearest templates from exact ones.
#### Scenario: Different argument
- **WHEN** an addon receives a nearby unit template
- **THEN** the report identifies the approximation without exposing arguments or values

### Requirement: Verify both clients
A release claim SHALL require verified critical scenarios, passing tests, no unresolved simulator gaps, successful seeded detection, replay, matching probes, build provenance and current finished plan results for both clients.
#### Scenario: Local CI only
- **WHEN** the developer requests offline checks without any live evidence
- **THEN** offline success may return zero and the combined status stays unverified
#### Scenario: Missing client
- **WHEN** only one client has a current run
- **THEN** the report identifies the outstanding checks on the other client and fails full verification
#### Scenario: Unpredicted live step
- **WHEN** no test predicts a required step
- **THEN** the gate reports the missing link and cannot silently pass

### Requirement: Verify plan handoff
Addon verification SHALL reject inconsistent version checks and ambiguous verdict checklists before simulation.
#### Scenario: Alternatives on a card
- **WHEN** a purpose-tagged plan presents different verdicts as separate Expect checkboxes
- **THEN** strict validation identifies the step and requests one visual decision
#### Scenario: Unexpected version
- **WHEN** the first step requires an exact addon version different from the target
- **THEN** verification rejects it before replay
#### Scenario: Manual override
- **WHEN** the player passes an automatic step manually
- **THEN** strict evidence cannot count the result as automatic

### Requirement: Show completed background checks
An open tracker SHALL refresh when background checks settle without a foreground result.
#### Scenario: Hidden card
- **WHEN** a background check passes behind a hidden manual card
- **THEN** the expanded step and category counts update while the card remains hidden and focus stays unchanged
#### Scenario: Visible card
- **WHEN** a background check completes while a manual card is visible
- **THEN** progress updates without dropping the note or changing the selected step
#### Scenario: Background checks waiting for the observation window
- **WHEN** a selected background check still needs the end of the run to judge absence or a maximum
- **THEN** the handoff describes how to finish the observation without requiring another action after all results exist

### Requirement: Bind evidence to compiled plan bytes
The verifier SHALL derive the same plan digest as the compiler, including inferred revision requirements.
#### Scenario: Background step without explicit revision
- **WHEN** compilation infers revision 5
- **THEN** the matching saved run is current for that plan and revision 1 imports remain unchanged

### Requirement: Prepare focused live checks
The verifier SHALL preserve the original compiled bytes and recommend only unresolved categories and their capture prerequisites for each client.
#### Scenario: Separate categories
- **WHEN** a remaining step reads a capture from a previously verified category
- **THEN** the focused replay includes both categories in plan order and omits unrelated categories
#### Scenario: No remaining steps
- **WHEN** all current steps match on one client
- **THEN** no start command is offered for that client

### Requirement: Attribute measured answers
Verification SHALL check the build of each measured answer used by addon code against its client census.

#### Scenario: Partial import
- **WHEN** a newer import omits a template or loses to a richer existing answer
- **THEN** the surviving answer retains its own build

#### Scenario: Legacy answer
- **WHEN** the selected row has no build
- **THEN** the answer stays usable offline and cannot certify a live result

#### Scenario: Mixed builds
- **WHEN** a measured call uses a source from a different build
- **THEN** the report counts it as stale and full verification fails even if the table build matches

### Requirement: Review open conflicts before handoff
The guide SHALL identify conflicting open attempts before offering a new import or suggesting the player end that run.

#### Scenario: Mixed open run
- **WHEN** a run has three matching automatic steps and a partial visual result
- **THEN** the guide names the partial step for review and withholds end instructions for the client

### Requirement: Verify replay results per client
The verifier SHALL support explicit trusted Lua hooks for full and focused replays and require a final passing attempt for each selected step on each applicable client.

#### Scenario: Hook prints a pass
- **WHEN** a hook prints a pass but the run records a partial
- **THEN** verification fails and writes no new focused guide

#### Scenario: Manual override
- **WHEN** a player press supplied by a hook passes an automatic check
- **THEN** verification rejects the override

#### Scenario: Different client results
- **WHEN** one simulator passes and another skips an applicable check
- **THEN** the successful client cannot establish coverage for both

### Requirement: Retain finished checks during calibration
The verifier SHALL identify unopposed finished matches on the probe build as pending calibration when they remain unresolved against the simulator. These matches SHALL NOT establish release verification or independently prompt another player run.

#### Scenario: Player closes the run
- **WHEN** the run ends with matching steps for the probe build and the simulator uses another build
- **THEN** the guide requests a calibration recheck without asking for a fresh import

#### Scenario: Conflicting finished result
- **WHEN** a matching probe build run and a partial result cover the same step
- **THEN** the verifier keeps that step out of pending calibration

### Requirement: Verify distributed toolkit contents
CI and release validation SHALL run the two-client offline gate from a fresh extraction of the generated toolkit ZIP. A successful result SHALL include a fresh report with both clients passing and a matching guide and import.

#### Scenario: Missing runtime dependency
- **WHEN** the ZIP lacks a required verifier module available in the checkout
- **THEN** the archive check fails and release validation withholds the toolkit and plugin

#### Scenario: Stale report
- **WHEN** the bundled command exits successfully without a fresh two-client result
- **THEN** the gate fails even if an earlier report passed

#### Scenario: Review evidence
- **WHEN** both simulations pass and the guide and valid import match the report digest
- **THEN** the workflow retains all three files as offline evidence

### Requirement: Attribute optional offline blocks
Verification SHALL check each client path against the target TOC before replay and execute the block with the selected interface, logical addon name and default addon-test API. It SHALL require passing checks, matching simulator build and client, and HIGH block confidence. Block measurements SHALL contribute to approximation and provenance gates.

#### Scenario: Swapped client
- **WHEN** a Forever path selects an Era-only TOC or another addon
- **THEN** verification rejects the plan before running it

#### Scenario: Shared client TOC
- **WHEN** a TOC lists both interfaces
- **THEN** each requested client uses its matching interface and an unqualified standalone run retains its default

#### Scenario: Passing check with approximate answer
- **WHEN** a block passes its assertions using a nearest measured template
- **THEN** verification fails offline and the report counts the approximation without exposing its arguments

#### Scenario: Stale answer
- **WHEN** only the block uses an answer from a different build
- **THEN** that client cannot pass live verification

### Requirement: Run policy holdouts before publication
Linux CI and release jobs SHALL install the same checksum-pinned policy runner before executing the suite.

#### Scenario: Missing or corrupt policy tool
- **WHEN** download, verification or installation fails
- **THEN** the job stops before publication

### Requirement: Check the packaged pilot against the checkout
The ZIP gate SHALL compare the decoded RowCheck plan, scenarios, event requirements and seeded outcomes against the checkout for both clients. It SHALL reject live verification claims in offline results.

#### Scenario: Missing control
- **WHEN** either client reports success with an absent fault outcome or scenario
- **THEN** the archive fails validation

#### Scenario: Live steps remain pending
- **WHEN** the archive produces an offline report
- **THEN** all applicable steps remain unresolved and the report and both clients have verified set to false

#### Scenario: Failed rerun
- **WHEN** the previous run passed but the next one fails
- **THEN** the previous report, guide and import are absent and any fresh diagnostic report remains available

### Requirement: Isolate archive verification from optional UI sources
Both the packaged pilot and the packaged behavior check SHALL disable optional client UI trees without modifying the caller's environment.

#### Scenario: User settings and shell overrides
- **WHEN** one client has a configured source in the shell and another in a settings file
- **THEN** both archive checks use only the bundled simulator and independent source-backed tests can still use the configured trees

### Requirement: Enforce independent offline checks
Addon verification SHALL require every seeded case on both clients and fail when a named test sends an error to the default handler.

#### Scenario: Named test opts out of strict mode
- **WHEN** a test sets failOnError to false and a handled error occurs
- **THEN** verify-addon fails and ordinary strict test runs honor the opt-out

#### Scenario: Counts hide an omitted case
- **WHEN** all counts agree but a required defect is absent from the case verdicts
- **THEN** offline verification fails

### Requirement: Require calibration inputs before awarding live credit
Verification SHALL require measured value templates and the core level 9 calibration readings on each client before crediting its live result.

#### Scenario: Matching headers with missing evidence
- **WHEN** a bundle contains no usable return records or lacks a required calibration input
- **THEN** that client loses live verification and keeps its independent offline result

#### Scenario: Duplicate readings
- **WHEN** multiple observations exist for a single-session replay
- **THEN** the verifier reports ambiguous calibration and withholds live credit

### Requirement: Continue unfinished checks in the original run
The handoff SHALL list pending selected steps on matching open runs before recommending a new import or treating the run as ready to end. Pending steps SHALL supply no verification credit.

#### Scenario: Automatic results precede a visual decision
- **WHEN** the three automatic RowCheck results match and the selected visual card is pending
- **THEN** the guide directs the player to the open visual card and withholds the focus and end commands

#### Scenario: The player finishes the open run
- **WHEN** the player confirms the visible row, its evidence agrees and the finished run is exported
- **THEN** all four checks match and no pending card remains

#### Scenario: A stale run is still open
- **WHEN** the version, plan digest or applicable build differs
- **THEN** that pending card cannot divert the player to the stale run

### Requirement: Check packaged calibration and handoff contents
The toolkit gate SHALL check the extracted pilot against the checkout's build provenance, confidence evidence and required cards on both clients. The distributed harness SHALL include its provider inventory.

#### Scenario: Internally consistent stale pilot
- **WHEN** a pilot and its seeds agree on a different build from the current checkout
- **THEN** validation fails even if both claim HIGH confidence

#### Scenario: Incomplete player guide
- **WHEN** the guide digest matches but a focus command, required card mode or scenario link differs
- **THEN** validation fails

#### Scenario: Local overrides
- **WHEN** developer settings supply external UI source, census paths or Lua startup code
- **THEN** the packaged pilot and widget tests run independently of those overrides

### Requirement: Bind a live pilot comparison to a clean Git tree
The candidate checker SHALL run fresh offline and live verification from the committed tree and emit only a sanitized success summary with the tree, versions, plan digest, client builds and counts.

#### Scenario: Matching open attempt
- **WHEN** a required step matches only in an open run
- **THEN** the command emits no verified summary

#### Scenario: Candidate changes during verification
- **WHEN** the checkout becomes dirty or its tree changes before the comparison finishes
- **THEN** the command refuses the claim

#### Scenario: Previous report present
- **WHEN** an earlier report exists but the verifier produces no new result
- **THEN** the command refuses the claim

### Requirement: Attribute complete pilot sequences
Candidate verification SHALL require a finished run matching every pilot step per client and distinguish its writer version from the candidate.

#### Scenario: Separate runs match different steps
- **WHEN** all steps match across runs but no run matches them all
- **THEN** general verification retains the individual matches and the candidate checker refuses the pilot claim

#### Scenario: Earlier export writer
- **WHEN** a finished matching run was saved by an earlier version
- **THEN** the summary records that writer separately without exposing the run identity

### Requirement: Replay calibration on the candidate tree
Private candidate verification SHALL require successful calibration tests consuming every required sample group on both clients.

#### Scenario: One client missing
- **WHEN** the suite succeeds but never reads a required Forever measurement
- **THEN** the candidate emits no verified summary

#### Scenario: Panel layout regression
- **WHEN** the candidate diverges from the recorded W24 panel anchor after hiding
- **THEN** calibration fails before private evidence is used

### Requirement: Separate visual instructions from automatic checks
The handoff SHALL show the selected cards' player instructions and expected results separately from labeled required assertions.

#### Scenario: Resume a visual card
- **WHEN** the automatic checks have finished but the player has not reviewed the selected row
- **THEN** the guide describes the remaining visual decision without repeating the initial install or selection action

#### Scenario: A packaged guide loses an expected result
- **WHEN** a RowCheck guide omits or changes the expected result for either client
- **THEN** the toolkit check rejects the guide

### Requirement: Publish attributable pilot counts
The candidate summary SHALL report required and exercised scenarios, exact and derived answer counts, distinct measured APIs, stub and typed default counts and unresolved steps separately for each client without including API labels.
#### Scenario: No measured calls
- **WHEN** verified scenarios use no measured answers
- **THEN** the summary reports zero measured APIs and answers for that client
#### Scenario: Invalid input counters
- **WHEN** a measurement row has no calls, invalid counts or inconsistent attribution before aggregation
- **THEN** verification fails even if another source masks the invalid counts

### Requirement: Replay error handler measurements
Candidate verification SHALL require each client's H10 error handler observations and replay every recorded session.
#### Scenario: Missing restoration evidence
- **WHEN** a recorded session lacks the setter result for restoring the original handler
- **THEN** that client cannot receive verification credit
#### Scenario: Error handler drift
- **WHEN** the handler call count for a protected call differs from a recorded session
- **THEN** candidate calibration fails

### Requirement: Replay installed and missing addon queries
The level 9 verifier SHALL check installed, lowercase and missing addon lookups against both clients' H9 measurements and require those measurements for candidate verification.
#### Scenario: Installed addon
- **WHEN** an addon queries its metadata using a lowercase name
- **THEN** the six results preserve the requested spelling and return the installed title and notes
#### Scenario: Wrong enable state argument order
- **WHEN** the first argument to C_AddOns.GetAddOnEnableState is nil and the second is the addon name
- **THEN** level 9 raises the recorded usage error and earlier levels retain their behavior

### Requirement: Replay fixed Lua helper probes
Candidate verification SHALL replay the fixed M6, M7 and M8 readers and compare the retained results against both clients' measurements.
#### Scenario: Large whole number
- **WHEN** Forever groups one trillion
- **THEN** the result has four thousands separators and no integer overflow
#### Scenario: Missing table item
- **WHEN** the probe looks up a missing item with tIndexOf
- **THEN** Era returns no values and Forever returns one nil value
#### Scenario: Missing group
- **WHEN** a client lacks the recorded format or helper or number group
- **THEN** the verifier withholds live credit for that client

### Requirement: Replay item queries
Level 9 candidate verification SHALL check I19 range answers, I20 item links and U9 GUID lookup results on each client.
#### Scenario: Recorded link with empty fields
- **WHEN** an addon requests an item whose recorded link has blank character fields
- **THEN** the simulator supplies the client link format with the simulated level and preserves explicit fixture links
#### Scenario: Unmeasured range input
- **WHEN** the range query returns the fallback answer for an input outside I19
- **THEN** confidence reporting identifies the chosen default

### Requirement: Replay loot and merchant observations
Candidate verification SHALL replay loot and repair observations for Era and Forever and require the non-repair merchant capture on Forever.
#### Scenario: Era auto-loot enabled
- **WHEN** a loot window opens with auto-loot enabled
- **THEN** the ready and opened events both carry true on Era
#### Scenario: Known quote
- **WHEN** a repair vendor quotes a total in copper
- **THEN** the quote survives insufficient funds and clears after repair or equipment replacement
#### Scenario: No price information
- **WHEN** the harness estimates a repair cost from the default rate
- **THEN** the confidence report identifies the chosen default

### Requirement: Verify storage callbacks
Level 9 candidate verification SHALL compare bank snapshots and complete bag movement traces with the client observations.
#### Scenario: Queued move
- **WHEN** an addon picks up an item and moves it before queued events reach the addon
- **THEN** GetCursorInfo inside the pickup callback still identifies the picked item
#### Scenario: Return to source on Forever
- **WHEN** the picked item returns to its own slot
- **THEN** GetCursorInfo identifies the item during the unlock callback and reports an empty cursor during the following cursor change
#### Scenario: Partial trace
- **WHEN** only default cursor changes or incomplete pickups remain
- **THEN** the trace cannot establish bag transfer calibration

### Requirement: Player and instance snapshot calibration
Candidate verification SHALL replay U1 through U4, U11, U13 and U14 against matching builds for both clients and preserve secret markers and return counts.

#### Scenario: Missing successful health snapshot
- **WHEN** the Forever U4 capture contains only a failed secret number read
- **THEN** verification reports missing evidence

#### Scenario: Idle difficulty
- **WHEN** the Era U11 probe reads idle legacy raid difficulty
- **THEN** the replay expects one nil result

### Requirement: Console, picker and sound file replay
Candidate verification SHALL require matching C1, C2, C3, C4 and P7 observations on both clients. It SHALL compare command metadata by name, picker entries in order, CVar flags and result counts, bitfield reads and sound file response shapes.

#### Scenario: Summary without a complete list
- **WHEN** a client supplies only counts and examples for its commands or icons
- **THEN** the verifier rejects that client's calibration input

#### Scenario: Listed CVar without a result
- **WHEN** a measured CVar reports zero results for its information query
- **THEN** the simulator returns zero values and the replay distinguishes that response from one nil

### Requirement: Binding profiles and player spell callbacks
Candidate verification SHALL replay C5, M11, M12, S8, S11, U6, U7 and U8 on matching builds for both clients. It SHALL preserve explicit binding inputs and check successful casts from inside the callback.

#### Scenario: Successful player cast
- **WHEN** the replay receives a successful player spell event
- **THEN** the callback receives four arguments and the completed cast has zero casting information results

#### Scenario: Target observations distributed across sessions
- **WHEN** each recorded scene is available across multiple sessions on one build
- **THEN** the verifier accepts the combined scene inventory and the replay checks every observation

#### Scenario: Learned player spell in Forever
- **WHEN** the fixture places Attack in the first player book slot
- **THEN** the query returns slot one and player bank zero

### Requirement: Clock and companion addon calibration
Candidate verification SHALL replay H1, H2, H7, M1, I16, I18 and W1 against the matching client builds. The replay SHALL load the companion addon files and compare recorded alpha steps, calendar fields, pet counts and timer responses.

#### Scenario: Realm month change
- **WHEN** the virtual realm clock crosses midnight on the last day of the month with no selected calendar month
- **THEN** the current calendar month and game clock advance together

#### Scenario: Breath timer in progress
- **WHEN** a timer supplies separate start event, initial and progress values
- **THEN** the start callback can read the initial slot and current progress without changing its event arguments

### Requirement: Recorded item query calibration
Level 9 SHALL use complete build-matched I6 data for bundled item records. Candidate verification SHALL compare minimum level, stack limit, vendor price, bind type, expansion ID, set ID and reagent status for every recorded item.

#### Scenario: Missing or mismatched build
- **WHEN** the item field observation does not match the active client build
- **THEN** the simulator leaves existing harvest values intact and verification cannot credit that observation

#### Scenario: Merchant price override
- **WHEN** a test supplies a vendor price of zero on a bag item with a positive recorded price
- **THEN** the simulated merchant refuses the sale and leaves the balance unchanged

### Requirement: Calibrate measured frame parents
Candidate verification SHALL require one complete W13 capture per census build and compare its eligible roots and named parents with the level 9 parent map.

#### Scenario: Partial scans disagree
- **WHEN** partial scans disagree about a parent
- **THEN** the complete reading takes precedence and the generator omits the disputed parent if no complete reading resolves it

#### Scenario: Missing complete scan
- **WHEN** only partial W13 scans exist for a client
- **THEN** the verifier withholds calibration credit for that client

### Requirement: Replay addon load and interface queries
Candidate verification SHALL require build-matched H12, I13, M13 and M17 readings on both clients and replay the measured addon load, gossip, city and atlas cases.

#### Scenario: Gossip captures span sessions
- **WHEN** Forever options, empty and quest menus occur in separate captures
- **THEN** the verifier requires each scene exactly once and compares the menu at GOSSIP_SHOW

#### Scenario: Client differences
- **WHEN** an addon loads before login and reads map and texture information at level 9
- **THEN** the simulator uses the client-specific restriction state, map fields and recorded atlas geometry
- **AND** an unrecorded atlas marked false in the fixture returns no values and stays out of the atlas list

### Requirement: Apply calibration requirements per client
The candidate gate SHALL require replay of C7, I15 and U10 on both clients and M3 and M4 on Forever.

#### Scenario: Forever waypoint and rule captures
- **WHEN** the candidate has all shared replays but lacks a Forever waypoint or rule replay
- **THEN** verification withholds a successful result without requiring either capture from Era

#### Scenario: False game-rule result
- **WHEN** a game-rule query returns false during a new M4 capture
- **THEN** CTProbe records false separately from a call error and marks the capture as preserving false

#### Scenario: Recorded interface scenes
- **WHEN** chat messages, nameplate settings and helpful auras are replayed
- **THEN** the checks compare timestamp and link structure, default return counts, and the recorded aura fields for that client

### Requirement: Calibrate load outcomes, idle queries and tooltip shapes
Verification SHALL require H4, I12, M15 and T3 readings and matching offline replays for each client.

#### Scenario: A stock addon exists but cannot load
- **WHEN** the simulated client receives a load request for an addon recorded as incompatible with the game type
- **THEN** it returns false and WRONG_GAME_TYPE without firing ADDON_LOADED

#### Scenario: A timer loads XML
- **WHEN** a callback loads a valid addon containing an inline XML handler
- **THEN** the loader compiles that handler and runs it without exposing host file loaders

#### Scenario: A recorded idle profile opens a tooltip
- **WHEN** a test supplies synthetic character data and tooltip lines
- **THEN** the replay compares the recorded query tuples and tooltip shapes, including spell title color and the first setter result

### Requirement: Replay client-specific character and runtime observations
The verifier SHALL require S2, S3, U12, M5, P9 and W22 on both clients, S5 on Era and I14, I17, S4, S6 and S13 on Forever. The replay SHALL preserve explicit fixture precedence and limit comparisons to observed fields.

#### Scenario: Partial encounter timeline
- **WHEN** a Forever bundle contains only one Edit Mode state
- **THEN** verification withholds calibration credit

#### Scenario: Recorded trait catalog
- **WHEN** a matching build supplies ordered tree nodes and a test sets an empty node list
- **THEN** the explicit empty list wins

#### Scenario: Incomplete language capture
- **WHEN** the only Era M5 reading is the early integer overflow
- **THEN** verification reports missing evidence

### Requirement: Reject misplaced or inconsistent evidence
Required drift evidence and addon verification SHALL reject a stored revision whose supplied identity disagrees with its collector path. A passing step SHALL agree with its latest attempt and all supplied claim and evidence markers.

#### Scenario: Older result renamed
- **WHEN** a revision is stored under a higher revision number than its contents declare
- **THEN** the mismatch counts as unreadable and blocks verification even with a readable fallback

#### Scenario: Unfinished retry
- **WHEN** an earlier pass is followed by an attempt without a verdict
- **THEN** the earlier pass cannot establish agreement or a complete run writer

#### Scenario: Contradictory claim
- **WHEN** an automatic step says pass but its attempt records an unverified evidence marker
- **THEN** the step remains unresolved

### Requirement: Explain unresolved observations without granting credit
Verification SHALL distinguish a missing record from a recorded verdict and category selection. Only reviewed fields may enter the observation summary. The summary SHALL NOT grant live verification.

#### Scenario: Pending card and omitted category
- **WHEN** a selected card is pending and another was deselected
- **THEN** their observation rows describe different recorded verdicts and selections
- **AND** neither supplies a matched result

#### Scenario: Reopened card
- **WHEN** an open current run awaits a retry
- **THEN** the guide identifies the card and withholds end instructions

#### Scenario: Saved run may predate closure
- **WHEN** every selected card has a matching pass without an end time
- **THEN** the guide requires no closure or replay of these cards

### Requirement: Reconcile pending cards with independent observations

The handoff SHALL limit continuation to unresolved checks without an unopposed matching result. A current pending card with conflicting category or order data SHALL require review even when another run passes.

#### Scenario: Split finished and pending observations
- **WHEN** an open run includes a pending check already matched in a finished run and a second unresolved check
- **THEN** the guide lists only the second check for continuation

#### Scenario: A new probe arrives before a run closes
- **WHEN** all checks match in a complete run without an end time on the simulator build and the probe reports a newer build
- **THEN** the guide reports the calibration gap and withholds verification and repeat checks

### Requirement: Verify the toolkit runtime before replay

The gate SHALL compare every packaged runtime file and the version stamp against the checkout before launching the pilot. An offline report SHALL leave all pilot observations absent on both clients.

#### Scenario: Same version with changed simulator data
- **WHEN** a toolkit contains a different recording, harness or seeded fixture
- **THEN** the gate rejects the toolkit before launching its runner

#### Scenario: Offline report contains a recorded pass
- **WHEN** an offline report includes a matched live observation despite leaving the step unresolved
- **THEN** the gate rejects that report

#### Scenario: Wrong number of ZIP files
- **WHEN** archive selection finds zero or multiple ZIP files
- **THEN** the gate fails and clears prior handoff artifacts for that mode

### Requirement: Failed item cache calibration
Verification SHALL require the client-specific I4 lookup results, request arity and ordered pair of failed item events with matching timestamps.

#### Scenario: Reversed callbacks
- **WHEN** GET_ITEM_INFO_RECEIVED precedes ITEM_DATA_LOAD_RESULT in the failed item reading
- **THEN** the verifier reports a mismatch and withholds verification

### Requirement: Timer frame calibration
Verification SHALL compare the relative frame counts for both nested timer paths with independently attributed client readings. The level 9 probe SHALL reproduce one tick on both supported clients.

#### Scenario: Timer scheduled during update
- **WHEN** the one-shot update handler schedules a zero-delay timer
- **THEN** the probe observes one tick of its earlier counter before that timer runs

#### Scenario: Widget observations survive a reload
- **WHEN** a saved widget reading matches but the timer session is missing or has a different build
- **THEN** the verifier withholds live credit and identifies the timer evidence gap

### Requirement: Reload and viewport calibration evidence
The verifier SHALL require each H3 and H5 session to agree with the recorded reload contract and W6 to match the simulated viewport fields for the selected client.

#### Scenario: Earlier sessions agree but one later session differs
- **WHEN** a dependent addon reads a previous counter inconsistent with the current session
- **THEN** verification fails for that client

#### Scenario: Multiple groups fail on one build
- **WHEN** an incomplete reload sample and a divergent viewport occur together
- **THEN** the verifier names both groups on standard error without printing session keys

### Requirement: Fresh widget call contracts
The level 9 runner SHALL distinguish zero returns from one nil and reproduce measured missing-argument errors. Verification SHALL require matching idle protection results and fresh geometry for the recorded types.

#### Scenario: Anonymous widget before anchoring
- **WHEN** an addon reads its name and left edge
- **THEN** the name returns one nil and the edge returns zero values

### Requirement: Historical regression isolation
Format 2 gap observations SHALL retain an explicit build. A historical replay SHALL NOT supply a current calibration log entry or populate the normal item or trait caches.

#### Scenario: Historical measurements in an offline toolkit
- **WHEN** the checkout and packaged pilot agree on a mixed gap bundle and the other build inputs match
- **THEN** offline regression results may pass only with false alignment and no live claim

#### Scenario: Incomplete observation metadata
- **WHEN** a format 2 source build is missing
- **THEN** verification and merge reject the bundle without inferring the latest build

### Requirement: Independent current calibration scenes
During the Forever 71309 to 71346 migration the verifier SHALL evaluate each required group using 71346 sessions alone. An eligible group SHALL still require a successful current replay before a live claim.

#### Scenario: Only an older session supplies a chat scene
- **WHEN** current sessions cover CHANNEL, SYSTEM and YELL but only an archived session covers SAY
- **THEN** readiness names SAY and the candidate check stops before archive creation

#### Scenario: Current sessions independently cover all required scenes
- **WHEN** current sessions cover the entire group alongside older sessions
- **THEN** the archived sessions do not block a current replay and cannot supply any of its inputs

### Requirement: Build-specific item capture selection
The offline client SHALL select exactly one complete I6 capture from the active build before overlaying item fields.

#### Scenario: Earlier capture retained
- **WHEN** the bundle contains one current complete capture and an older capture
- **THEN** only current fields apply

#### Scenario: Unusable current data
- **WHEN** current data is missing, incomplete or ambiguous
- **THEN** normal addon runs keep the base item data without a historical overlay

### Requirement: Bounded Forever calibration reads
The probe SHALL isolate manual item and node-list reads from broad scans. The Forever 71346 item refresh SHALL require every bundled full item ID before import and calibration.

#### Scenario: A request times out
- **WHEN** a batch still has missing items after bounded retries
- **THEN** the probe stops issuing requests and retains resumable progress outside the completed readings

#### Scenario: An item is substituted
- **WHEN** the 71346 capture contains the right count but a different set of IDs
- **THEN** import and calibration reject it

#### Scenario: Manual trait read
- **WHEN** a tester requests node lists on Forever
- **THEN** the probe reads each class tree once without inspecting a view configuration or requesting node details

#### Scenario: Frame enumeration fails
- **WHEN** the frame stage has no usable frame list
- **THEN** it preserves previous readings and adds no reload for the empty part

### Requirement: Focused Forever collection
The 71346 refresh SHALL run only explicitly selected groups and SHALL preserve existing observations when a reader fails.

#### Scenario: Batch interrupted
- **WHEN** a manual batch stops or the character key changes
- **THEN** pending callbacks stop taking readings and completed observations remain available

#### Scenario: Background observation
- **WHEN** the tester turns on the focused watch
- **THEN** the probe listens only to selected scenes until disabled or reloaded

#### Scenario: Consecutive loot windows
- **WHEN** a complete nonempty loot window is followed by another close
- **THEN** the watch preserves the opening observations and event order from the first complete window

#### Scenario: Loot evidence is incomplete
- **WHEN** Forever 71346 supplies a close without matching opening events
- **THEN** the verifier rejects the group even if the bundle contains historical openings

### Requirement: Isolated Forever calibration readers
The probe SHALL serialize focused asynchronous readings and associate results with the originating build and character. Verification SHALL distinguish historical tree evidence from current observations.

#### Scenario: Callback after cancellation
- **WHEN** a stopped reader returns late
- **THEN** the probe discards its result and does not advance the batch

#### Scenario: Callback timeout
- **WHEN** a focused asynchronous reader exceeds its deadline
- **THEN** the probe requires a reload before a new scan

#### Scenario: Companion restart
- **WHEN** the load-on-demand companion has only loaded once
- **THEN** the probe requests a reload and leaves the reading open

#### Scenario: Tree observations disagree
- **WHEN** current sessions disagree on the hash or ordered node list for the same tree
- **THEN** verification reports a mismatch

### Requirement: Bounded Forever inventory observations
The focused slot reader SHALL restrict item identity checks to the first backpack slot and omit the GUID. The focused link reader SHALL require the level 10 profile and all 18 fixed samples.

#### Scenario: Unrelated backpack item
- **WHEN** the first slot lacks a Hearthstone
- **THEN** the focused reader skips item identity lookup and retains independent spell readings

#### Scenario: Missing link
- **WHEN** one fixed link is missing
- **THEN** the probe leaves the group open for retry

### Requirement: Scoped Forever UI calibration
The focused refresh SHALL restrict calls to reviewed contracts and keep historical evidence separate. It SHALL leave stock timeline events under player and client control.

#### Scenario: Widget refresh
- **WHEN** the player requests the focused widget contracts
- **THEN** the probe reads the protection tuple and explicit method outcomes without executing restricted snippets or discovering getters

#### Scenario: Private tooltip
- **WHEN** equipment, bag, aura or spell tooltips contribute evidence
- **THEN** the focused reader retains line shapes and bounded fixture metadata without tooltip text or item links

#### Scenario: Player opens Edit Mode
- **WHEN** a closed timeline observation is pending and the player opens Edit Mode
- **THEN** the probe checks at most six stock preview events and captures neither unrelated events nor a partial list

#### Scenario: Intentional probe error
- **WHEN** the focused Lua check tests callback failure
- **THEN** only its marked error is suppressed and any replacement handler remains installed

### Requirement: Profile-specific calibration
The verifier SHALL reproduce reputation row types without retaining faction identities and SHALL resolve the sampled starter class. The probe SHALL permit recovery from an incomplete startup or loot reading.

#### Scenario: Reputation content exceeds the viewport
- **WHEN** the sampled list contains more rows than fit at the initial scroll position
- **THEN** the offline frame count matches the visible range and the full list determines scroll extent

#### Scenario: Loot readings disagree
- **WHEN** an existing event sequence disagrees with the saved ready or opened snapshot
- **THEN** the next complete window replaces that observation and an incomplete window leaves it intact

### Requirement: Forever refresh build isolation
The probe SHALL support Forever 1.60.1 builds 71346 and 71427 on interface 16001 and store readings by actual build. Both builds SHALL use the same reference item IDs and completeness checks.

#### Scenario: Interrupted scan across builds
- **WHEN** a user starts an item scan on 71427 after a partial scan on 71346
- **THEN** the probe reads the reference IDs again and retains prior completed readings under their original build

### Requirement: Preview merged calibration evidence
The importer SHALL preview the same merge as import without writing a file. Candidate validation SHALL run without inherited name filters and require the complete reviewed load sample.

#### Scenario: Current scene with historical census
- **WHEN** a new scene complements another scene on the same build and profile but the census is older
- **THEN** the preview includes both scenes and reports the mismatch without awarding replay credit

### Requirement: Focused character and play readings
The refresh checklist SHALL account for each required Forever calibration group once. The character batch SHALL read stats, specializations and item flags. Play mode SHALL isolate seven additional scenes from the standard watch.

#### Scenario: Player changes scene modes
- **WHEN** the player changes from play to watch
- **THEN** the hover prompt disappears and the probe stops collecting play events

### Requirement: Select readings by source build
Candidate calibration SHALL isolate snapshot paths and validate observation origins before selecting the newest reviewed readings. Only current readings SHALL earn replay credit.

#### Scenario: Historical profile remains in the save
- **WHEN** a 71427 scene has a complete current reading and an older 71346 profile
- **THEN** the current reading can pass independently and the older profile supplies no current evidence

### Requirement: Required watch scene variants
Readiness SHALL require the matching client variants for bank, breath and vendor readings on one profile per group. Chat, target and conversation variants MAY span profiles on the same build. Import SHALL preserve independent variants within a build and profile.

#### Scenario: Separate timer events
- **WHEN** a profile records a breath timer and a later file records a fatigue timer on the same build
- **THEN** both variants remain and only the breath variant satisfies the breath check

#### Scenario: Bank interaction only
- **WHEN** the only bank event is a banker interaction
- **THEN** the bank reading stays incomplete until a bank opening is recorded

### Requirement: Independent conversation observations
The focused watch SHALL distinguish quest windows from gossip menus. Replay SHALL check each profile separately and require a zero-option gossip menu with quests to satisfy the quest-only case.

#### Scenario: Vendor with available quest
- **WHEN** one profile sees a vendor choice with a quest and another sees only choices
- **THEN** both observations replay as options and neither supplies quest-only evidence

### Requirement: Forever watch profile calibration
Replay SHALL account for character-specific inputs and check the measured repair quote shape, cleared-slot count and map flags.

#### Scenario: Damaged gear at a non-repair merchant
- **WHEN** the Forever character visits an open merchant without repair service while wearing damaged equipment
- **THEN** the repair cost query returns a single zero

#### Scenario: One cleared loot slot
- **WHEN** the Forever loot window closes after its only slot was cleared
- **THEN** the slot count remains one inside the close event and returns to zero afterward

### Requirement: Idle profile calibration and XP thresholds
The idle replay SHALL use the recorded character level and SHALL NOT award binding replay credit. The Forever simulator SHALL use the measured level 2 threshold of 900 for both XP queries and quest rewards unless the fixture supplies a threshold.

#### Scenario: Reward crosses level two
- **WHEN** a Forever player at level 2 with 890 XP earns 25 XP
- **THEN** the player reaches level 3 with 15 XP

#### Scenario: Independent binding profile
- **WHEN** the idle replay runs alone with a different binding count
- **THEN** it can check the idle results without reading or crediting the key binding calibration

### Requirement: Error handler startup evidence
The H10 collector SHALL require a matching companion build and a callable prior handler before replacement. Replay SHALL compare the companion startup handler and require restoration.

#### Scenario: Previous build retained
- **WHEN** the most recent companion reading belongs to another build
- **THEN** H10 waits without replacing the handler

### Requirement: Archived widget transitions
Level 9 SHALL replay the full W23 setter sequence for archived widget samples and compare supported getter results before and after each call and its error outcome.

#### Scenario: Value before the first range
- **WHEN** the archived sequence sets a fresh slider value to 0.5 before setting a range
- **THEN** its value remains zero

#### Scenario: Focused widget sample
- **WHEN** W23 contains only the focused getter readings
- **THEN** verification checks getters without granting setter evidence

### Requirement: Widget color calibration
Level 9 SHALL compare the archived W23 color transitions on both clients using the original setter sequence.

#### Scenario: Shared vertex and text colors
- **WHEN** W23 sets font string vertex channels to (0.1, 0.2, 0.3, 0.4)
- **THEN** the subsequent text color read returns the normalized bytes (26, 51, 77, 102)

#### Scenario: Untextured status bar
- **WHEN** an addon reads the texture and sets the color on a fresh status bar
- **THEN** the texture remains absent and the color remains white

### Requirement: Fresh widget getter outcomes
Full historical W23 replay SHALL compare recorded boolean results, raised errors and window references on each client without requiring full captures from focused collection.

#### Scenario: Fresh frame
- **WHEN** an addon calls GetWindow on a fresh frame without a window
- **THEN** it receives a single nil value

#### Scenario: Missing required index
- **WHEN** an addon requests a mask texture without an index
- **THEN** the level 9 client raises an error

### Requirement: Shared recorded widget state
Historical W23 replay SHALL enable the bundled recordings. Level 9 SHALL preserve assigned texture regions across reads and use only type-matched recordings for fresh defaults.

#### Scenario: Button receives an existing texture
- **WHEN** an addon sets a normal texture to an existing region and then changes its file
- **THEN** the original region reports the new file and no new region appears

#### Scenario: Fresh cooldown
- **WHEN** an addon requests the countdown font string
- **THEN** the result is the existing cooldown region

#### Scenario: Font width before manual sizing
- **WHEN** the recorded text metrics run on a font string without an assigned width
- **THEN** the initial width reading does not limit the line length

### Requirement: Level 9 caller attribution
Level 9 SHALL retain caller locations for textures, font strings and lines created through widget methods. Verification SHALL distinguish modeled actions with no return values from defaulted actions.

#### Scenario: Excluded region factory
- **WHEN** an excluded factory creates a region
- **THEN** the source location identifies its first non-excluded caller

#### Scenario: Addon calls modeled and fallback actions
- **WHEN** modeled and defaulted actions both return no values
- **THEN** only the defaulted action receives a default flag

### Requirement: Consistent live step histories
The candidate gate SHALL require an empty unresolved observation map and a list for each step containing a finished match and only matches, open matches or stale plan, version or build results.

#### Scenario: Conflicting summary
- **WHEN** a live step reports both a match and missing evidence
- **THEN** the gate rejects the claim

### Requirement: Recorded gossip option identity
I13 SHALL retain and compare integer option IDs for the first six options or all options when fewer are present.

#### Scenario: Index substituted for ID
- **WHEN** the first recorded option has ID 95408 and the simulator returns 1
- **THEN** calibration fails

### Requirement: Detect consumed secure callback errors
Forced addon verification SHALL fail a test if a secure callback raises an error during any load, even when a custom error handler returns normally.

#### Scenario: A background task fails before reload
- **WHEN** a timer invokes a failing secure callback, a custom handler consumes its error and the test reloads
- **THEN** verification reports the failure even if the test opts out of ordinary strict error checks

### Requirement: Replay captured bag moves by destination
I10 SHALL require both pickups and the second drop on one profile. Forever SHALL also require a return to the original bag and slot in the first trace. Replay SHALL compare the events of all captured moves independently of historical totals.

#### Scenario: Two movements on Forever
- **WHEN** an item returns to the original slot then moves to an empty slot with the same number in another bag
- **THEN** matching event traces satisfy both move requirements

### Requirement: Session-specific console and event replay
C3 SHALL compare the completed callback with the saved console metadata. P9 SHALL use the recorded traffic counts as inputs and verify registration, delivery counts and listener cleanup.

#### Scenario: Active session
- **WHEN** a ten-second sample includes aura, health and power events
- **THEN** replay checks each registered delivery without treating the historical idle rate as a client guarantee

### Requirement: Preserve grouped item transfers
The probe SHALL end a same-slot hold at unlock. Calibration SHALL accept two complete recorded moves in one burst when both drop records match it and a same-slot return precedes a transfer.

#### Scenario: Cursor clears after unlock
- **WHEN** the first burst includes the complete return and subsequent transfer
- **THEN** the verifier replays both event sequences without requiring another burst

### Requirement: Per-request quest loading delay
The Forever level 9 simulator SHALL accept optional nonnegative integer frame delays keyed by quest ID in `quests.loadFrames`. Pending requests SHALL retain their original delays. The default SHALL remain asynchronous with zero intervening frames.

#### Scenario: Another request completes first
- **WHEN** an addon requests a delayed quest followed by a quest with no configured delay
- **THEN** the second response arrives first and the first response arrives after its configured frame count

### Requirement: Private tooltip fade and reuse
Forever level 9 SHALL preserve immediate visibility after a private tooltip fade request and hide it by the two-second sample unless reused.

#### Scenario: Tooltip is reused
- **WHEN** a tooltip is assigned another owner or shown again during its pending fade
- **THEN** the previous fade cannot hide the replacement

### Requirement: Full macro icon profiles
Level 9 SHALL replay every complete C2 profile in picker order. Optional Forever profiles SHALL preserve existing entries in the destination table and the default catalog.

#### Scenario: Smaller profile has a wrong order
- **WHEN** two adjacent icons are swapped only in the shorter complete profile
- **THEN** calibration fails even if the larger profile matches

### Requirement: Forever console and item profile isolation
Level 9 SHALL preserve historical CVar metadata and explicit item links when replaying recorded Forever profiles.

#### Scenario: Replay a different source build
- **WHEN** C3 selects Forever 71427
- **THEN** the replay uses its recorded security flag and default marker without replacing player overrides

#### Scenario: Change the item link class
- **WHEN** the player changes between Mage and Rogue on Forever
- **THEN** generated item links use the recorded class field and explicit links remain unchanged

#### Scenario: Replay an extended tooltip
- **WHEN** T4 runs for Forever 71427
- **THEN** the replay supplies the two synthetic footer rows only with consistent T3 evidence for the same build and profile

### Requirement: Safe chat and companion collection
CTProbe SHALL preserve player drafts and distinguish a disabled load-on-demand companion from an unknown loader failure.

#### Scenario: Disabled companion
- **WHEN** the focused companion load returns DISABLED
- **THEN** chat identifies CTProbeLoD and asks the player to enable it for the character while H5 stays incomplete

#### Scenario: Draft changes
- **WHEN** the chat box cannot be verified as empty and focused or a hook replaces the inserted link
- **THEN** the probe leaves the draft untouched and records no successful insertion

### Requirement: Repeated Forever companion and starter checks
The verifier SHALL accept matching current Forever refresh readings across profiles for H1, H2, H7, S1 and S11 and reject contradictory values.

#### Scenario: Two matching profiles
- **WHEN** the main and starter record the same fixed query results
- **THEN** the replay checks both profiles and credits each group once

#### Scenario: A result changes type
- **WHEN** a repeated result switches between true and one
- **THEN** the verifier rejects the conflicting profiles

#### Scenario: Only channel chat was observed
- **WHEN** the current capture contains only a channel line with the Forever hunter color
- **THEN** the line replays and the missing chat scenes still prevent a pass

### Requirement: Fresh widget font references
Level 9 SHALL distinguish absent button references from assigned font strings and font objects on both clients.

#### Scenario: Fresh button or check button
- **WHEN** a test queries the label or the normal, highlight or disabled font before assignment
- **THEN** the getter returns a single nil and later returns the assigned reference

#### Scenario: XML button label
- **WHEN** a button has a font string under Text or text
- **THEN** GetFontString returns that label

#### Scenario: Fresh edit box or message frame
- **WHEN** a test reads the font before assigning one
- **THEN** GetFont returns nil, zero and an empty string even after a GetFontObject query

### Requirement: Focused chat capture feedback
CTProbe SHALL report missing public chat kinds for the current build during focused play. It SHALL exclude its own feedback and consume each event and line at most once in the same frame. Diagnostics SHALL omit message text and player names.

#### Scenario: Missing chat output
- **WHEN** a public event has no matching first-window line in its frame
- **THEN** the probe reports that kind once per watch and leaves the reading pending

#### Scenario: Separate messages in one frame
- **WHEN** a repeated say line and a new system line arrive in one frame
- **THEN** only the system line supplies the new system observation

#### Scenario: Unavailable listener
- **WHEN** chat hook setup or event registration fails
- **THEN** the probe reports the failure and retries setup on the next play command

### Requirement: Build-specific frame replay and roll input
The frame parent generator SHALL require one complete current scan. An older Forever scan SHALL supply no parents to this scan. System chat calibration SHALL replay standard roll shapes with the simulated roll API and compare the full masked line.

#### Scenario: Two generations of frame evidence
- **WHEN** a complete older Forever scan accompanies a complete current scan
- **THEN** the current tree supplies parents and the archived scan causes no duplicate error

#### Scenario: Ambiguous current evidence
- **WHEN** two complete current frame scans exist
- **THEN** generation and replay both reject the ambiguity

#### Scenario: Standard system roll
- **WHEN** the recorded system line has the standard roll layout
- **THEN** replay uses a deterministic roll and verifies its punctuation and numeric fields

### Requirement: Friendly reaction direction
A new friendly U6 observation SHALL include the target-to-player reaction alongside the player-to-target reaction. Replay SHALL validate the inputs independently of the measured selection color.

#### Scenario: Different reactions
- **WHEN** a friendly target has different reactions in the two directions
- **THEN** replay applies each reaction to its corresponding destination and compares selection type and color

#### Scenario: Legacy observation
- **WHEN** a saved friendly observation lacks a reverse reaction
- **THEN** replay keeps the original player default and compares every previously recorded field

### Requirement: Explicit game rule observations
Current M4 verification SHALL require a boolean for each active flag and a single return in each matching same-build value template. Legacy false/error markers SHALL remain historical diagnostics only.

#### Scenario: Marker presented as a current answer
- **WHEN** an active flag contains an error marker instead of a boolean
- **THEN** verification and replay reject the current observation

#### Scenario: Extra return
- **WHEN** a same-build template supplies the expected first value plus an extra return
- **THEN** the verifier rejects the template

#### Scenario: Historical false marker
- **WHEN** a known older capture uses the original ambiguous encoding
- **THEN** the verifier can diagnose a historical sample without giving current credit

### Requirement: Unique public chat attribution
Focused play SHALL save public chat only when a single event and first-window line match each other in the same frame. Raw message bodies SHALL remain transient.

#### Scenario: Filtered say before a visible yell
- **WHEN** a say event has no matching output and a yell is visible
- **THEN** the probe records only the yell regardless of which listener ran first

#### Scenario: Ambiguous output
- **WHEN** a line matches two public events
- **THEN** the probe leaves both readings pending

### Requirement: Complete frame observation counts
Frame verification and replay SHALL check the declared total and representative parent frames. Only the documented Forever 71346 legacy pair of 10,710 recorded and 10,732 counted names may differ.

#### Scenario: Truncated observation
- **WHEN** the capture retains the representative child names but loses the rest of the scan
- **THEN** verification and replay reject it

### Requirement: Selection and chat preflight
The calibration preview SHALL reject incompatible selection results for the same recorded inputs and incomplete public chat structures before replay.

#### Scenario: Two friendly targets
- **WHEN** equal recorded inputs on one build yield different selection colors
- **THEN** preview reports a U6 mismatch without disclosing character names

#### Scenario: Distinct reaction directions
- **WHEN** two readings differ in their recorded target-to-player reactions
- **THEN** the verifier checks the observations independently

#### Scenario: Placeholder public chat
- **WHEN** a public sender line lacks the masked layout or player link
- **THEN** preview reports missing evidence

### Requirement: Partial widget transitions
W23 replay SHALL compare the before value, error outcome and after value of the cursor setter. Replay SHALL retain the separate check for the initial text of a bare font string.

#### Scenario: Captured cursor results
- **WHEN** a full EditBox sequence sets text and later sets the cursor position
- **THEN** the probe records intermediate cursor positions after each intervening setter and replay checks each available observation

#### Scenario: Older observation
- **WHEN** a historical scan lacks intermediate positions
- **THEN** replay checks both recorded endpoints without counting missing intermediate positions as observations

#### Scenario: Quick cursor sequence
- **WHEN** a fresh edit box receives the text probe, a five-letter limit and numeric mode
- **THEN** the cursor moves from five to zero when numeric mode is enabled

### Requirement: Nonempty text on Lua-created font strings
At level 9 on both clients, a FontString created with CreateFontString SHALL require a font before accepting nonempty text. The check SHALL leave levels 1 through 8 unchanged.

#### Scenario: Missing font
- **WHEN** an addon writes nonempty text to a bare Lua font string
- **THEN** SetText raises a missing-font error and GetText still returns nil

#### Scenario: Assigned font
- **WHEN** a font string has an explicit font, assigned font object or font template
- **THEN** the addon can set and read its text

### Requirement: Validate every frame parent outcome
W13 preflight and calibration replay SHALL require exactly one outcome per named frame. The outcome SHALL be a nonempty parent name or a true root, anonymous parent or parent error flag.

#### Scenario: A complete scan omits one parent result
- **WHEN** a frame retains its type but loses its only parent outcome and the frame count still matches
- **THEN** verification and replay reject the scan

### Requirement: Reject invalid frame observations before writing
The W13 importer SHALL reject a complete scan with conflicting or missing parent outcomes or an inconsistent declared count before replacement. Generation SHALL validate each current parent observation, including partial rows, before writing the parent maps. The documented Forever 71346 count exception remains valid.

#### Scenario: A partial observation supplies incompatible parent states
- **WHEN** a partial observation identifies a frame as both a root and a child
- **THEN** generation fails and preserves the existing output

### Requirement: Preserve independent friendly target diagnostics
The focused Forever watch SHALL retain at most one valid reaction 5 friendly NPC observation per build, reverse reaction and selection type 2 or 3. These observations SHALL NOT replace prior U6 evidence or confer calibration credit.

#### Scenario: The same profile already has a friendly reading
- **WHEN** the player selects friendly NPCs with distinct reaction or selection results during the watch
- **THEN** the diagnostic records both results independently and preserves the original reading

### Requirement: Exercise the active chat reader in calibration
Chat calibration SHALL dispatch simulated messages through the focused play reader on Forever and the general scene reader on Era. Synthetic sender colors SHALL come from the corresponding client census.

#### Scenario: Focused matching stops recording
- **WHEN** a simulated Forever message and its chat line fail to pair in focused play
- **THEN** calibration fails even if the general reader would accept the line

#### Scenario: A recorded sender color belongs only to another client
- **WHEN** the sender color has no matching class in this client census
- **THEN** calibration rejects the sample

### Requirement: Verify item field completeness
Item calibration SHALL require nonnegative integer minimum level, bind type, price and expansion, a positive integer stack limit and an explicit reagent flag of zero or one. A present set ID SHALL be a positive integer. The Era 71313 item list SHALL match the bundled item IDs exactly.

#### Scenario: Missing false value
- **WHEN** an item lacks its reagent flag and the simulator returns false
- **THEN** verification and replay reject the missing observation

#### Scenario: Equal size with a different item
- **WHEN** an Era 71313 scan replaces one expected ID with a different ID
- **THEN** the importer and verifier reject the scan

### Requirement: Detect stale report timers and lost disabled settings
Paired controls SHALL detect both a stale callback clearing a replacement run's queued report and a saved false setting reverting to true on reload on both clients.

#### Scenario: An old timer fires with another report pending
- **WHEN** the new run receives another bag event before its own timer fires
- **THEN** the clean case delivers one report and the faulty case fails the report count check

#### Scenario: A player disables a default setting
- **WHEN** the addon reloads after a click saves false
- **THEN** the clean case retains false and the faulty case fails the saved setting check

### Requirement: Separate probe conflicts from simulator evidence
When the builds differ, the verification report SHALL list probe-build conflicts by step independently of simulator-build evidence. The guide SHALL request export review before asking the player to repeat or end a run with a category or order conflict on either build.

#### Scenario: A pass on the simulator build and a partial on the probe build
- **WHEN** both runs match the plan and addon version
- **THEN** the guide identifies the partial on the probe build without awarding it credit

#### Scenario: Inconsistent order in the probe build export
- **WHEN** a finished or open probe-build result is missing from its saved step order
- **THEN** the guide withholds import, focus and end instructions for that client

### Requirement: Explain missed public chat observations
CTProbe SHALL distinguish focused watch and play in its session log. It SHALL report the first missed event per pending public chat type during play without message text or sender identifiers.

#### Scenario: The event body is unavailable
- **WHEN** a public chat event carries unreadable text during play
- **THEN** the probe reports the event type and reason while keeping the scene pending

#### Scenario: A later event succeeds
- **WHEN** an unambiguous match arrives after a warning
- **THEN** the probe records its structure and confirms success

### Requirement: Decode plain client snapshot strings directly
The shared JSON reader SHALL decode unescaped keys and string values without joining fragments and preserve existing escape handling.

#### Scenario: Plain and escaped strings share a snapshot
- **WHEN** the reader encounters empty, plain and escaped strings in one snapshot
- **THEN** it returns the original values and joins fragments only for strings that contain escapes

### Requirement: Consistent pilot release reports
Every RowCheck release comparison SHALL require the current integer verification format and reject contradictory probe or scenario details.

#### Scenario: Successful summary with contradictory details
- **WHEN** a live or offline report includes a different-build probe conflict field, a failed check or no missing-event result for a required event sequence
- **THEN** the gate rejects the report even if the scenario status is verified

### Requirement: Replay captured roll shapes and report reader failures
Forever chat calibration SHALL replay both observed roll prefix lengths through RandomRoll and compare the complete anonymized structure.

#### Scenario: Roll with three words before the result
- **WHEN** the observed shape contains three words before the roll result
- **THEN** replay uses a synthetic two-word player name and rejects a changed range separator

#### Scenario: Focused chat reader raises an error
- **WHEN** a public chat reader raises an error on a pending type in play mode
- **THEN** CTProbe reports the first miss without error text or credit and keeps listening

### Requirement: Inspect the selected friendly target at watch start
Focused watch SHALL check a preselected friendly NPC for the reaction diagnostic without emitting a target change or writing a calibration scene.

#### Scenario: Target already selected
- **WHEN** watch starts with a qualifying NPC selected
- **THEN** the probe preserves the first diagnostic for its reaction and selection pair and leaves existing calibration alone

#### Scenario: Reading unavailable
- **WHEN** a friendly target diagnostic lacks the reverse reaction or raises an exception
- **THEN** the probe reports the reason once per watch without identifying the target or copying exception text

### Requirement: Separate retained behavior from newer probe sessions
Verification SHALL preserve the widget build and use a newer same-interface timer session for player guidance without awarding live credit.

#### Scenario: Completed run after a patch
- **WHEN** the saved session is newer than the widget trace and a matching finished run exists on the newer build
- **THEN** the report identifies both builds and the guide avoids repeating completed checks while calibration is pending

#### Scenario: Legacy report
- **WHEN** the report lacks the optional session build
- **THEN** the guide continues to use its original probe build

### Requirement: Private Forever calibration preview

A private preview SHALL compare only explicitly attributed observations from the latest saved Forever build against the same or an earlier reviewed simulator build. It SHALL grant no candidate credit.

#### Scenario: A selected comparison skips the sample

- **WHEN** the selected test consumes no private reading from the requested group
- **THEN** the preview fails even if the test process succeeds

#### Scenario: A candidate receives a newer sample

- **WHEN** candidate logging is active and a newer sample is supplied with preview enabled
- **THEN** the build mismatch still fails

### Requirement: Independent friendly selection diagnostics

A private U6 preview SHALL replay every available friendly NPC diagnostic from the selected build independently of the original observations and SHALL preserve failures from either source.

#### Scenario: A later selection differs

- **WHEN** the original reading matches and a current repeat differs from the simulated selection
- **THEN** the preview fails and reports the reverse reaction and selection type without revealing the character profile

#### Scenario: Only older diagnostics exist

- **WHEN** no matching build has a friendly diagnostic
- **THEN** the original U6 result stands without substitution from prior builds

### Requirement: Session context in addon and calendar comparisons

Level 9 SHALL distinguish account and character enablement and replay calendar observations without assuming a fixed capture day.

#### Scenario: An addon is disabled for one character

- **WHEN** that character differs from the enabled account default
- **THEN** the aggregate state is Some and the character state is None
- **AND** a saved override survives reset and reload

#### Scenario: A clock tick separates consecutive readings

- **WHEN** the server time was one second below the later local timestamp
- **THEN** the replay advances one second between reads and still checks exact simultaneous time and calendar agreement

### Requirement: Confirm run completion before collection

A nonempty run SHALL count as complete when every selected applicable card has Pass, Partial, Fail or Skip. Explicit closure SHALL remain supported. Verification SHALL check evidence independently. The addon SHALL show completion without requiring closure.

#### Scenario: The original character is unknown
- **WHEN** an incomplete run needs another result
- **THEN** the guide points to Past runs and Open run without printing a character name

#### Scenario: A selected card is reopened
- **WHEN** a tester reopens a completed card
- **THEN** its earlier result cannot complete the run until the tester records another result

#### Scenario: A completed run includes a skip
- **WHEN** a selected card has Skip and the other cards have Pass
- **THEN** the run is complete and the skip supplies no pass credit

### Requirement: Unambiguous RowCheck selection

RowCheck SHALL hide its manual position action during the bundled automatic plan and retain it for older manual plans.

#### Scenario: A saved selection exists

- **WHEN** the bundled RowCheck run starts
- **THEN** only the selection button is available before reload
- **AND** a premature position report cannot satisfy the reload check

### Requirement: Distinguish private static round trips

The private diagnostic SHALL default to comparison against the bundled providers. A static round trip SHALL require explicit selection and never change candidate credit or API surface identity.

#### Scenario: The item binding differs from the bundled provider

- **WHEN** a current capture differs from the bundled item fields
- **THEN** the default preview fails
- **AND** the reviewer may separately test ingestion of the current fields

#### Scenario: A tooltip companion belongs to a different character profile

- **WHEN** the tooltip refresh preview needs companion data and no current companion matches the profile
- **THEN** the comparison rejects the input

### Requirement: Private calibration batch accounting

The Forever batch diagnostic SHALL assign every required group to exactly one of direct match, static round trip or unresolved. Only direct matches for all groups SHALL permit a successful exit.

#### Scenario: Two comparisons consume the same observation

- **WHEN** one comparison fails and another succeeds
- **THEN** the group cannot be a direct match

#### Scenario: One file contains independent comparisons

- **WHEN** one group fails and another completes successfully
- **THEN** the diagnostic preserves each group's result independently

### Requirement: Private calibration client isolation

Private replay SHALL identify exactly one supported client from the saved observations and apply that client's required group list. Era comparisons SHALL require the bundled census build.

#### Scenario: Era batch replay

- **WHEN** an Era save contains current observations
- **THEN** Era and Vanilla cases run without requiring Forever-only measurements

#### Scenario: Saved observations span both clients

- **WHEN** the private input includes both Era and Forever
- **THEN** the command rejects the input before replay

### Requirement: Observe Forever selection and Macros without bulk loading

CTProbe SHALL report run-scoped evidence for the Forever selection and Macros plan on Forever 71427 without loading addons or reading macro contents.

#### Scenario: A yellow target precedes the Macros action

- **WHEN** a fresh qualifying friendly NPC selection occurs before the Macros window opens
- **THEN** the probe records both reaction directions and the later selection card accepts this run's fact

#### Scenario: The panel starts unloaded

- **WHEN** the stock Macros addon starts unloaded
- **THEN** the panel fact requires its load event, both loaded flags and the shown frame under UIParent

#### Scenario: The run ends

- **WHEN** the matching run ends
- **THEN** the probe stops checking the panel and target changes

### Requirement: Use the pinned Forever editor on demand

With pinned Forever UI source the level 9 runner SHALL use the stock Macros editor when ShowMacroFrame requests it.

#### Scenario: First and subsequent editor opens

- **WHEN** ShowMacroFrame opens a previously unloaded editor
- **THEN** one ADDON_LOADED event occurs for Blizzard_MacroUI and MacroFrame is shown under UIParent
- **AND** a second call preserves the startup function and sends no second load event

#### Scenario: Editor source unavailable

- **WHEN** the runner has no pinned stock editor TOC
- **THEN** the existing load status fallback remains available without creating editor frames

### Requirement: Keep pilot evidence consistent with the candidate and capture

The verification tools SHALL reject contradictory plan ordering and source attribution and preserve accepted observations across same-run reloads.

#### Scenario: Reordered saved plan

- **WHEN** known steps in a saved selection contradict the matching plan order
- **THEN** the selection cannot earn verified credit or supply a failed fact fixture
- **AND** asynchronous completion alone is valid

#### Scenario: Conflicting report metadata

- **WHEN** the default report includes UI providers, declared pins differ from the verified client pin, or a complete run writer is newer than the candidate
- **THEN** the candidate command rejects the claim

#### Scenario: Resuming the Forever probe

- **WHEN** an accepted observation already exists for the same run
- **THEN** the listener preserves it and arms only outstanding observations

### Requirement: Preserve stock panel dependencies at level 9

The harness SHALL reuse stock panel bindings and child identities when the matching UI source is active.

#### Scenario: Open Forever Macros

- **WHEN** the stock macro editor opens
- **THEN** microbuttons use their stock updates and modes, group finder resolves named tabs and Legacy starts locked unless configured otherwise

#### Scenario: Initialize Communities by global name

- **WHEN** the named Communities list initializes its view
- **THEN** its scroll target and shadow textures belong to the same list reached through the parent key

### Requirement: Explain unresolved batch calibration groups

The batch preview SHALL report unresolved groups by reason without including private profile names or granting verification credit.

#### Scenario: Partial scene collection
- **WHEN** the current selection sample includes only a friendly scene
- **THEN** the diagnostic lists the remaining required scenes for that client

#### Scenario: Comparison failure
- **WHEN** a complete group fails replay and has no successful static fallback
- **THEN** the diagnostic distinguishes the failure from an absent current sample

### Requirement: Replay bare widget metrics on both clients

Level 9 SHALL replay W23 pushed text offsets and distinguish the fresh font height from the line height of a Lua font string.

#### Scenario: Offset override
- **WHEN** XML sets a pushed text offset and a later call sets a new pair
- **THEN** the button returns the XML values first and the new pair after the call

#### Scenario: Unstyled text
- **WHEN** a Lua font string has no font yet
- **THEN** its font path is nil and its line height is zero

### Requirement: Isolate quick widget observations

The optional CTProbe quick check SHALL preserve the first successful numeric result per build separately from W23.

#### Scenario: Bad cursor reading
- **WHEN** the cursor returns nonnumeric data
- **THEN** the probe hides the temporary widgets and saves no sample for that attempt

### Requirement: Attribute guide cards to verified scenarios

Handoff cards SHALL link only required scenarios verified for that client that predict the card.

#### Scenario: Additional unchecked prediction
- **WHEN** verified and unchecked tests both predict the same visual step
- **THEN** both fresh and resumed guides list only the verified scenario for that step

### Requirement: Compare isolated quick widget observations

The maintainer preview SHALL compare the newest quick sample for one client with the same probe in the fake client. It SHALL show both builds and report numeric differences without crediting W23.

#### Scenario: Intermediate cursor movement
- **WHEN** a cursor position differs after two setters but the final position agrees
- **THEN** the preview reports both differences in setter order and exits with a mismatch

#### Scenario: Unexpected fields
- **WHEN** the saved quick sample includes extra fields or nonnumeric results
- **THEN** the preview rejects it without printing those fields

### Requirement: Review conflicting finished evidence before requesting another run

The guide SHALL withhold a new focus request that repeats a disputed finished pass on the simulator or probe build. Independent categories SHALL remain eligible. Review advice SHALL grant no release credit.

#### Scenario: Disputed setup
- **WHEN** a finished pass and a partial disagree on a step that supplies a captured value
- **THEN** the guide requests review and excludes both the provider category and its dependent categories from new focus commands

#### Scenario: Prior version passed
- **WHEN** only an older addon version passed and the current version still needs a check
- **THEN** the older pass does not prevent a new focus request

### Requirement: Report independent calibration results from a partial save

A missing sample SHALL leave unrelated group comparisons in the same calibration file eligible for diagnostic matches on each client.

#### Scenario: Partial Lua, item and unit collection
- **WHEN** M7, I20 and U13 are absent and the save contains matching M6, M8, I19, U9 and U14 readings
- **THEN** the preview reports those five matches and keeps the three absent groups unresolved

### Requirement: Report incomplete recorded item results

Level 9 SHALL limit confidence to PARTIAL or lower when an addon receives a missing value in a recorded non-nil item return position. The item harvest SHALL retain available static minimum level, stack limit, sell price, expansion ID, set ID, reagent flag and description from the existing call as optional fields.

#### Scenario: Unrecorded description

- **WHEN** an addon queries an item with 18 recorded results, only position 16 marked nil and no description available for replay
- **THEN** the report identifies the item API as a chosen default

#### Scenario: Complete record with empty values

- **WHEN** the item result contains every recorded non-nil position including zero, false and empty text
- **THEN** the item result does not reduce confidence

### Requirement: Verify saved attempt order

Strict drift, addon verification and failed fact replay SHALL require a verdict for every attempt used as settled evidence and check each supplied attempt number against its one-based position.

#### Scenario: Reordered attempts

- **WHEN** a saved step lists attempt 2 before attempt 1
- **THEN** the step cannot supply a verified result, a complete run writer or a failed fact fixture

#### Scenario: Valid retry

- **WHEN** a completed retry passes after an earlier failure with no recorded number
- **THEN** the missing number alone does not invalidate the final pass

### Requirement: Reconcile pilot scenario calls

Author verification SHALL include available scenario call details. Candidate verification SHALL reject a RowCheck summary whose clean controls conflict with the scenario details.

#### Scenario: Inconsistent client summary

- **WHEN** a RowCheck scenario reports a simulated default or its measured calls disagree with client totals
- **THEN** the candidate checker withholds the claim

### Requirement: Avoid stale probe instructions

The guide SHALL exclude older probe runs from pending continuation, closure and calibration advice while retaining probe conflicts for review.

#### Scenario: Older session and older completed run

- **WHEN** the newest probe session predates the simulator and matches a completed run
- **THEN** the guide identifies the older probe and retains current unresolved checks

### Requirement: Attribute fresh HTML height assumptions
Level 9 SHALL report the initial SimpleHTML height fallback as a chosen default for addon calls.

#### Scenario: Populated HTML control
- **WHEN** test setup reads an initial height and the addon reads a measured paragraph
- **THEN** the setup call does not lower addon confidence

### Requirement: Recorded times bound each card's attempts

Strict drift, addon verification and failed fact replay SHALL require recorded times to be numeric and nondecreasing from run start through each attempt start and finish on the same card to run end. Missing times SHALL remain optional.

#### Scenario: A card finished after the run ended

- **WHEN** an attempt records a finish later than the run end
- **THEN** it cannot supply verification credit or a failed fact fixture

#### Scenario: Concurrent background work

- **WHEN** two attempts on one card share a boundary time and a later card finishes first
- **THEN** neither equality nor the other card's completion order invalidates the history

### Requirement: Frozen observations constrain Forever static previews

The Forever 71427 batch preview SHALL leave a group unresolved if its complete item data or overlapping talent evidence contradicts the frozen 71427 observations. Agreement alone SHALL NOT confer independent calibration credit.

#### Scenario: Self-consistent change in a measured value

- **WHEN** a valid recorded price, talent mapping, ordered node list or hash changes and the provider replays the changed input
- **THEN** the batch reports the affected group as unresolved

#### Scenario: Another class

- **WHEN** a different class supplies a distinct tree and specialization
- **THEN** the Rogue fixture does not invalidate it

### Requirement: Explicit friendly target recapture

Forever 71427 CTProbe SHALL capture fresh nonplayer friendly observations with forward reaction 5 and reverse reactions 4 and 5 by input alone. The original U6 save and default preview SHALL remain unchanged.

#### Scenario: A reaction repeats before completion

- **WHEN** a repeated input produces a different result
- **THEN** the probe keeps the first reading and the separate set fails import

#### Scenario: The maintainer selects the new set

- **WHEN** the maintainer requests the pair and both inputs are complete
- **THEN** the importer requires each earlier partial observation to match all its recorded fields together in the new set
- **AND** fully specified input conflicts still block verification
- **AND** no other target scene needs to be repeated

#### Scenario: Only watch results exist

- **WHEN** either fresh reading is absent
- **THEN** no diagnostic substitutes for it

### Requirement: Selection history across imports

Explicit selection import SHALL compare both fresh observations with same-build diagnostics and prior fully specified observations before replacement.

#### Scenario: A diagnostic contradicts a fresh observation

- **WHEN** the measured reactions agree but the recorded outputs differ
- **THEN** explicit pair import fails before writing the bundle

#### Scenario: An earlier import has only forward reactions

- **WHEN** both new observations are complete and reproduce every old partial result
- **THEN** the separate merged set uses the new pair and preserves other scenes

### Requirement: Forever 71427 calibration baseline

The Forever 71427 simulator SHALL use its matching UI source and clean census. Current calibration replay SHALL require the matching build for every group while preserving prior value origins.

#### Scenario: Backpack tracker placement

- **WHEN** the current clean W13 observation is checked
- **THEN** both verification and replay require the backpack token under UIParent and the parent present in the scan
- **AND** the historical 71346 observation retains the ContainerFrame1 requirement

#### Scenario: Console defaults differ across contexts

- **WHEN** ordinary calls and the explicit C3 replay query the six observed world quest cache counts
- **THEN** ordinary calls use the census strings and explicit replay uses the measured absent defaults

### Requirement: Reviewed query inventory integrity
The inventory regression SHALL compare the full catalog and reject unrecognized return markers before classifying differences.

#### Scenario: A missing query marker is split into characters
- **WHEN** a fixture contains the individual letters of a missing marker as multiple return values
- **THEN** the regression fails even if the fixture classifies the query as an offline omission

### Requirement: Distinguish an open skip from another matching run
For an explicit open skip and a separate matching observation of the same card on the census build, the guide SHALL identify the skipped card by title and direct the player to the original character.

#### Scenario: A passing run already exists
- **WHEN** a matching plan and version have a passed card and another open run skipped that card
- **THEN** the handoff directs the player to Past runs and the tracker without asking for a repeat of the passing run

### Requirement: Refresh previously answered Forever templates
The development probe SHALL restrict a targeted refresh to current built-in jobs previously answered on the same client line. It SHALL preserve functions already saved on this build and pause in combat.

#### Scenario: A historical function is absent from the current list
- **WHEN** the tester refreshes values
- **THEN** the probe omits the function and never invokes arguments supplied by a save

#### Scenario: A tester chooses one batch
- **WHEN** the tester runs the next batch command
- **THEN** the probe records at most 60 functions and waits for another command

### Requirement: Collect final inventory context in one command
The development probe SHALL support a single explicit command to observe related inventory queries in the same frame. The command SHALL use a private table for the freeze check and keep text out of context readings.

#### Scenario: A player has existing measurements
- **WHEN** a player runs the final Forever check
- **THEN** unrelated measurements and longer existing returns remain intact

#### Scenario: A player is in combat
- **WHEN** the player attempts to start the final check during combat
- **THEN** the probe requests a later attempt without starting the check

### Requirement: Same-frame inventory outcomes
Level 9 SHALL reproduce measured player gear result counts and idle cursor eligibility on both clients. The simulator SHALL distinguish the default collection filter group from explicit filter selections.

#### Scenario: Empty player gear slot
- **WHEN** a player gear slot from 1 through 19 contains no item
- **THEN** its item ID query returns zero results

#### Scenario: Empty cursor
- **WHEN** a tester requests automatic equipment with an empty cursor
- **THEN** the eligibility query returns true but no item moves

#### Scenario: Forever default filter group
- **WHEN** the Forever 71427 collection filters are at their defaults
- **THEN** the default filter query returns true while the collection group reports false

### Requirement: Guide complementary open runs independently
The guide SHALL keep pending cards and open matches separate by run and build when choosing a single run to finish. It SHALL NOT request closure to resolve missing evidence.

#### Scenario: Two characters have complementary passes
- **WHEN** either open run can cover all outstanding checks by finishing its pending cards
- **THEN** the guide lists the pending cards of a run with the fewest such cards
- **AND** neither open run receives completion credit from the other

#### Scenario: Incomplete save has no resumable card
- **WHEN** open matches remain unresolved and no pending card is available
- **THEN** the guide directs the player to check the tracker and collect again before starting another run

### Requirement: Verify query result counts independently
Private candidate verification SHALL compare current CTProbe query result counts with the level 9 harness on both clients while recorded answers are disabled. It SHALL require successful comparison for each client before using private evidence.

#### Scenario: Empty results lose a field
- **WHEN** a selected query returns zero results for an input with one measured nil
- **THEN** the comparison identifies the query and fails

#### Scenario: One client missing its query replay
- **WHEN** a candidate runs all required gap groups but omits the query comparison on one client
- **THEN** verification fails and identifies the missing client

### Requirement: Validate complete RowCheck handoffs and report scope

The toolkit gate SHALL check each instruction in both client sections and reject unexpected lines. The RowCheck pilot SHALL reject a reported offline block or categories that disagree with unresolved steps.

#### Scenario: Extra command after a complete guide
- **WHEN** the guide contains every expected instruction followed by another card command
- **THEN** the toolkit gate rejects the guide

#### Scenario: A conflicting report claims verification
- **WHEN** the live pilot reports a category requiring checks despite no unresolved steps
- **THEN** the candidate comparison rejects the claim

### Requirement: Diagnostic handoff for assumed behavior
The verifier SHALL offer an explicit diagnostic handoff when scenario-linked typed or chosen defaults are the only offline blockers. It SHALL preserve the original report and failing exit status. It SHALL reuse the focused replay and evidence checks for new runs.

#### Scenario: Default limited to one client
- **WHEN** a passing required scenario on one client uses a default and predicts an unresolved card
- **THEN** the diagnostic guide identifies the assumption and targets the affected client and linked categories with their prerequisites
- **AND** normal handoff and verification still fail

#### Scenario: Missing evidence link
- **WHEN** a default lacks a verified scenario with a predicted card or another offline criterion fails
- **THEN** no diagnostic guide is issued

#### Scenario: Existing matching results
- **WHEN** affected cards already have matching evidence without conflicts
- **THEN** the diagnostic guide does not request the same checks again

### Requirement: Completed diagnostic scope
A diagnostic guide SHALL avoid directing the player to unrelated open work after all affected cards have passed without conflicts.

#### Scenario: Separate unfinished cards
- **WHEN** an affected card has a matching result and an unrelated card remains pending or partial
- **THEN** the guide requests no new player checks and leaves unrelated results unchanged

### Requirement: Check installed toolkit files
A trusted checkout SHALL support comparing an installed toolkit against its expected files without running the installed code or changing pilot reports.

#### Scenario: Same version with different providers
- **WHEN** installed simulator data or code differs, is absent or contains an extra provider
- **THEN** the comparison fails and names a differing path

#### Scenario: Generated Python bytecode
- **WHEN** the only additional installed files are generated Python bytecode under __pycache__
- **THEN** the installed comparison passes and the ZIP comparison remains strict

### Requirement: Gate toolkit publication on both offline modes
The Release workflow SHALL require the extracted toolkit to pass its default and pinned UI checks before publishing the toolkit or plugin.

#### Scenario: Provider regression on a tag
- **WHEN** the default archive passes and the pinned check fails
- **THEN** toolkit and plugin publication stop and game addon publication remains independent

#### Scenario: Inspect a pinned comparison
- **WHEN** the pinned comparison writes a report
- **THEN** the workflow attempts to retain that report separately from the default pilot

### Requirement: Check matching pilot copies

The verifier SHALL run pilot fault checks on the submitted RowCheck directory when the compiled plan matches the bundled pilot.

#### Scenario: Copied test loses its viewport assertion
- **WHEN** the copied pilot accepts a clipped label
- **THEN** the report records a surviving fault and withholds the offline pass

#### Scenario: Different project
- **WHEN** another project does not use the bundled pilot
- **THEN** pilot fault injection does not apply to it

### Requirement: Separate current writer evidence from historical comparisons

The candidate summary SHALL show whether each client and both clients together have a complete matching run saved by the candidate version.

#### Scenario: One earlier writer
- **WHEN** only one client has a matching writer
- **THEN** the ordinary comparison identifies the other client's historical evidence and strict writer review refuses a success report

### Requirement: Diagnose the same assumption across pilot faults

RowCheck SHALL allow diagnostic review when all expected faults fail at the intended checks and only assumptions from the clean scenario remain. Verification SHALL still fail.

#### Scenario: Same assumed event in the clean and broken workflows
- **WHEN** both workflows use the same default for a predicted card
- **THEN** the diagnostic guide identifies the default and the fault earns no detection credit

#### Scenario: Additional limitation
- **WHEN** a mutant relies on an additional default or survives the test
- **THEN** the diagnostic guide stays blocked

### Requirement: Check declared addon defects

Author verification SHALL support optional, named faults using existing mutation operators on isolated copies of the submitted addon. It SHALL require a supported clean scenario, the designated required check and its expected failure for each selected client. Toolkit and RowCheck controls SHALL remain independent.

#### Scenario: Constant assertion survives
- **WHEN** a test retains its label but passes after the selected defect
- **THEN** the client report identifies the surviving fault and withholds verification

#### Scenario: Wrong reason
- **WHEN** an unrelated error, unsupported answer, different check or different diagnostic explains the failure
- **THEN** the fault earns no detection credit

#### Scenario: Untrusted or stale selector
- **WHEN** the supplied selector names a non-addon file, an unknown check, an unknown operator or a site that no longer matches exactly once
- **THEN** verification rejects it without running a supplied replacement or editing the original

#### Scenario: Existing caller
- **WHEN** no author faults are requested
- **THEN** prior verification requirements and results still apply

### Requirement: Exercise mutation support in the distributable toolkit

The extracted kit SHALL list real mutations of its bundled starter addon without imports from the checkout.

#### Scenario: Missing module
- **WHEN** the mutation command cannot import its implementation or lists no applicable change
- **THEN** toolkit validation fails

### Requirement: Disclose finished disagreements during continuation

Handoffs SHALL identify conflicting current finished results before requesting more testing and preserve open progress.

#### Scenario: Conflict shares a category with an open step
- **WHEN** finished results disagree on a card in the same category or a required provider category
- **THEN** the guide holds affected work and identifies the disagreement while independent pending work can continue

### Requirement: Attribute declared fallback checks

The verifier SHALL recognize an expected missing global only for a declared client and scenario when client or dependency evidence supports its absence and an addon read precedes a required fallback check. Raw nil reads SHALL remain visible.

#### Scenario: Fallback verified

- **WHEN** the matching client lacks the known global, the addon reads it and the required fallback assertion passes
- **THEN** that read can support the scenario and the matching plan's offline block
- **AND** an unrelated unexplained read still limits confidence

#### Scenario: Evidence missing

- **WHEN** a declaration is unknown, the provider is installed, the client supplies the global or the fallback is untested
- **THEN** the declaration cannot raise confidence or validate a control

#### Scenario: Older manifests

- **WHEN** the scenario contains only a list or checks and events
- **THEN** existing validation and attribution are unchanged

### Requirement: Share one report
`ct check --report FILE` SHALL write one page with the offline, browser and game results for each client. It SHALL NOT change the exit code of the check or name a character.

#### Scenario: Matching run
- **WHEN** the evidence folder holds a run of the same plan digest and addon version
- **THEN** the page shows its passed cards and build in the game row

#### Scenario: Other run
- **WHEN** only runs of another plan or addon version exist
- **THEN** the game row says that no matching run exists

#### Scenario: Failed check
- **WHEN** a stage of the check fails
- **THEN** the page names the stage and does not use results of an earlier check

### Requirement: Name the next command
Commands on the path from a first test to a collected run SHALL print one next command on standard error. Machine formats SHALL print none.

#### Scenario: Tests pass
- **WHEN** `ct test ADDON` passes in text format
- **THEN** standard error ends with `Next: ct check ADDON` and standard output does not change
