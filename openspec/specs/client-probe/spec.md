# client-probe Specification

## Purpose
Collect bounded client evidence for offline comparisons and preserve prior measurements when collection fails.

## Requirements

### Requirement: Gap manifest
`tools/ctprobe/gaps.json` SHALL list every fact the fake client or `docs/contracts.md` treats as chosen, guessed or unmeasured, with an id, a category (A, B, C, D, R or X), its clients, and a source or, for R and X, a reason. R SHALL identify an issue and have no reader or session step. A B or C gap SHALL name its session step. The tests SHALL fail when a line or fake-client comment says a fact is chosen, guessed or unmeasured and names no gap.

#### Scenario: A new guess without a gap
- **WHEN** a contributor writes "the default is chosen" in `docs/contracts.md` with no `(gap <id>)`
- **THEN** `tools/test_ctprobe_gaps.py` fails and names the line

#### Scenario: An A gap with no reader
- **WHEN** the manifest has an A gap for Era with a probe source and no reader writes it
- **THEN** the dry run in `tests/test_ctprobe_gaps.lua` fails and names the gap

#### Scenario: Targeted evidence is missing
- **WHEN** an R entry describes a pending observation
- **THEN** the automatic collection list and completion totals remain unchanged

### Requirement: Gap readers
CTProbe SHALL write each gap reading as `CTProbeDB.gaps[build][character][id]`, where the character is `CLASS-Race-level`. Each reading SHALL be a value or `{ err = text }`. A reader SHALL keep no character, realm, guild, friend or other player name, chat text, mail, money, loadout, or a name the player typed; SHALL mask GUIDs and cast ids; and SHALL call no function that acts, spends, changes the configuration or reads a loadout.

#### Scenario: Private names planted
- **WHEN** the dry run makes the unit, realm, guild and BattleTag names invented strings and runs every reader on both clients at offline level 9
- **THEN** no saved string holds one of them, no GUID is unmasked, and no stubbed acting function was called

#### Scenario: A reading that measured nothing
- **WHEN** a reader writes only `{ missing = true }`, `{ loaded = false }` or an error in the dry run
- **THEN** `tools/test_ctprobe_gaps.py` fails and names the gap

### Requirement: Readiness report
`/ctp gaps` and the end of `/ctp collect` SHALL print how many of this client's gaps are collected, the gaps still waiting for each session step, the gaps the self-test plan covers, and the gaps the run skipped after a crash. `ct.py gaps --check` SHALL print the same from the saved variables.

#### Scenario: A fresh character is still needed
- **WHEN** only a level 60 character has run the probe
- **THEN** the report lists the C gaps under the fresh-character step

### Requirement: Crash-tolerant parts
The gap readers SHALL run in parts on both clients, and on Forever the values and shapes stages SHALL read every name of their lists in parts. After `/ctp collect crashed`, the part that starts at the saved stage SHALL be split in two, building the list when none was saved; a part of one name, or a stage that is not a list, SHALL be skipped and named in the report.

#### Scenario: One function crashes the game
- **WHEN** the game crashes during a values part and the tester types `/ctp collect crashed` after each restart
- **THEN** the run narrows the part to the one function, skips it, and goes on with the other parts

#### Scenario: The first part crashes
- **WHEN** the game crashes in the first gaps part, before any list was saved, and the tester types `/ctp collect crashed`
- **THEN** the probe builds the list and runs its first part again in two halves

### Requirement: Gap importer
`ct.py gaps --src <CTProbe.lua>` SHALL accept only matching A, B and C keys, drop private fields except game text names in S3 and U12, mask IDs and merge without deleting earlier readings. It SHALL unpack C1 rows, C2 chunks and W13 frames before validation and count W13 only when complete. Format 2 SHALL store each new reading’s build, retain format 1 bundle attribution and exclude stale readings from current readiness.

#### Scenario: A stray key
- **WHEN** the saved variables hold a gap id the manifest does not list
- **THEN** `ct.py gaps` exits with an error that names the id

#### Scenario: Talent names are game text
- **WHEN** an S3 reading holds talent names and an I7 reading holds a bank tab name
- **THEN** the merged S3 reading keeps the talent names and the I7 reading has no name

#### Scenario: Merge readings from multiple builds
- **WHEN** a newer build contains a partial set of readings
- **THEN** older measurements remain available with their original attribution and cannot establish current build alignment

### Requirement: Passive inventory dispatch guard

The development inventory SHALL limit dispatch to its reviewed catalog and retain the query name and index in the caller while each query executes.

#### Scenario: Extra call

- **WHEN** the inventory attempts a call outside either completed reference catalog
- **THEN** the offline dispatch check fails even if the result would be discarded

#### Scenario: Diagnostic context

- **WHEN** a native query is invoked
- **THEN** the Lua caller has the current query name and one-based index available for diagnostics

### Requirement: Migrate all stored gap readings
The gap importer SHALL preserve each client's original build on the stored readings when migrating a bundle.

#### Scenario: Single-client import
- **WHEN** only Era readings arrive for a legacy bundle containing both clients
- **THEN** existing Forever readings retain their original Forever build as their source

### Requirement: Separate channel choice and immediate repeats
The C8 reader SHALL retain its existing mixed-channel calls and capture delayed pairs using the same kit, first without a channel argument and then with SFX. It SHALL preserve false results and distinguish zero returns.

#### Scenario: Combat begins during the delay
- **WHEN** the next pair would run in combat
- **THEN** the reader skips remaining playback and marks the controls interrupted

#### Scenario: No previous controls
- **WHEN** the offline replay reads an earlier C8 capture
- **THEN** it checks the original fields and retains the known mismatch without calibration credit

### Requirement: Publish complete measurement parts
CTProbe SHALL preserve saved values, shapes and build metadata until the corresponding part completes.

#### Scenario: Interrupted measurement
- **WHEN** the UI reloads during a values or shapes part
- **THEN** no queued function from that part appears newly complete

#### Scenario: Completion
- **WHEN** a merge part finishes
- **THEN** the next stage sees all results of that part and earlier unrelated results

### Requirement: Reuse complete game rule readings
CTProbe SHALL use the gap manifest for manual reads and share complete Forever M4 functions with the values collector without additional queries or replacement of existing measurements.

#### Scenario: Valid M4 reading
- **WHEN** every rule for a missing function returns one value of the expected type
- **THEN** the existing values importer can read that function for the same build, including false results

#### Scenario: Ambiguous measurement
- **WHEN** a rule fails or returns extra values
- **THEN** M4 keeps its gap reading and leaves that function out of the values collection

#### Scenario: Off-track reader
- **WHEN** a manual request names a reader outside the current client's manifest
- **THEN** CTProbe rejects it before scheduling any query

### Requirement: Preserve finished item field readings

The importer SHALL accept only finished, nonempty item field scans with valid numeric item rows. A pending scan SHALL leave earlier measurements attributed to their original build.

#### Scenario: Interrupted scan on a newer client
- **WHEN** a saved file contains a partial or empty item scan after a completed scan
- **THEN** the importer keeps the previous item rows and their source build
- **AND** the newer build receives no item readiness credit

#### Scenario: Corrupt packed field
- **WHEN** an item row contains an invalid field or nonnumeric value
- **THEN** the importer rejects the row before writing and verification withholds calibration credit

### Requirement: Resume frame scans by name

W13 SHALL resume by the names already observed for the current build and character key. A partial import SHALL preserve an earlier finished scan and its source build for that key.

#### Scenario: The UI changes across reloads
- **WHEN** a frame disappears and new frame names sort before the previous position
- **THEN** the next part reads the new names and omits the vanished frame from the finished map

#### Scenario: The frame list cannot be read
- **WHEN** enumeration fails
- **THEN** the probe keeps previous readings and reports no success

### Requirement: Focused item scan progress
The probe SHALL report checked and total items every fifteen seconds while actively scanning, on combat pause and resume, on manual pause and when the player requests status. Pending answers SHALL be excluded from the checked count.

#### Scenario: Item still pending
- **WHEN** seven of eight attempted items have returned and the player asks for status
- **THEN** the probe reports seven checked and the waiting item without issuing another read

### Requirement: Focused Forever character readiness
On Forever 71346 and 71427 both readiness reports SHALL group missing step 12 readings by focused command. Current U1 stats, S3 specializations and S4 tree IDs SHALL count as collected on the main character.

#### Scenario: Main and starter profiles coexist
- **WHEN** the main character supplies U1, S3 and S4 and a level 1 character supplies the remaining step 12 readings on the same build
- **THEN** neither report requests a fresh character

#### Scenario: Main character only
- **WHEN** a main character above level 1 supplies all step 12 observations
- **THEN** only starter and binding commands remain pending for that step

### Requirement: Direct selection reads remain available for calibration
The U6 reader SHALL distinguish an explicit watch startup from an offline direct call.

#### Scenario: Direct read after startup
- **WHEN** a calibration calls the reader without an event on an unsaved eligible target
- **THEN** the reader returns the scene and observed fields without storing a target change

### Requirement: Read the static talent flag independently of eligibility
The trait collector SHALL read the exceptional flag from the position defined by the returned talent layout and omit player ranks.

#### Scenario: Twelve-result talent layout
- **WHEN** talent result seven is true and result ten is false
- **THEN** the harvested exceptional flag is false

#### Scenario: Older talent layout
- **WHEN** the legacy layout supplies the exceptional flag at position seven
- **THEN** the harvest keeps the flag from position seven

### Requirement: Passive event signature sampling
The development probe SHALL collect only counts of ordered argument types for the selected events after explicit opt-in. The comparison SHALL use the matching census build and exclude injected callbacks.

#### Scenario: Callback with a secret and a trailing nil
- **WHEN** a watched event carries a secret followed by nil
- **THEN** the signature counts both positions without storing the secret value

#### Scenario: Session ends
- **WHEN** the listener stops or the UI reloads
- **THEN** saved counts remain available and new events require fresh opt-in

#### Scenario: No corresponding simulator transition
- **WHEN** a captured event appears only through an injected notification
- **THEN** the comparison flags missing independent simulation and grants no credit

### Requirement: Isolate passive listening windows

CTProbe SHALL retain the latest opt-in window per build independently of cumulative event counts. The window SHALL report registration results, signature counts, counts of related stock events and sample drops. It SHALL omit argument values and player information.

#### Scenario: A second run is quiet
- **WHEN** a player stops and restarts the listener and only a related stock event occurs
- **THEN** the session report shows that count and no fresh target sample, even if the cumulative report has a prior match

#### Scenario: Registration fails
- **WHEN** the client rejects a listener while accepting others
- **THEN** the session report distinguishes that rejection from an accepted listener with no recorded calls

#### Scenario: Incomplete or incompatible evidence
- **WHEN** a window has only related events, dropped samples or rejected registrations
- **THEN** the session comparison cannot pass and never credits a native trigger

#### Scenario: No matching window
- **WHEN** a player supplies only cumulative data or another build's session
- **THEN** the session comparison rejects the input without substituting older results

### Requirement: Observe gameplay workflows on request

CTProbe SHALL collect bounded gameplay observations only after explicit opt-in. It SHALL identify the client build, retain evidence separately from calibration, share the passive event listener and stop at reload. It SHALL NOT request services, automate input or store identifying arguments. The reader SHALL distinguish direct team results from independent display observations, unsupported data and other builds.

#### Scenario: No gameplay opportunity

- **WHEN** the player starts collection out of combat outside an instance and reloads without entering a match
- **THEN** an idle reading may exist but no final result is inferred and the listener remains off after loading

#### Scenario: Unequal display and legacy score

- **WHEN** Arathi widgets show different totals while a legacy query returns zeroes
- **THEN** the report preserves the conflicting readings together without changing simulator confidence

#### Scenario: Natural callback

- **WHEN** an eligible reward or trade event occurs
- **THEN** the probe retains only bounded counts and signatures with protected fields masked, without saving names, item links or amounts

#### Scenario: Unavailable sample

- **WHEN** a reader is unavailable, encounters combat or receives opaque input
- **THEN** collection cannot infer a successful result or expose a protected value

#### Scenario: Mismatched build

- **WHEN** the requested build has no matching observations
- **THEN** comparison cannot substitute a different build or the passive event totals

### Requirement: Distinguish ordinary quest choice results by client

The level 9 simulator and evidence comparison SHALL apply the observed five-result shape to ordinary Classic Era quest choices. The comparison SHALL preserve missing signatures and withhold native verification for shape alone.

#### Scenario: Ordinary choice on Era
- **WHEN** a quest offers a populated item choice
- **THEN** the Era getter returns name, texture, count, quality and usability in that order and no item ID

#### Scenario: A different source of item information
- **WHEN** the same item is read from the quest log, as a required or fixed reward, or on Forever
- **THEN** the Era choice observation does not change that result
