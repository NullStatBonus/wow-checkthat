# seeded-regressions Specification

## Purpose
Measure which controlled addon defects the offline runner detects.

## Requirements

### Requirement: Attribute each defect to the expected check
The runner SHALL require passing controls and a specific assertion failure for each defect on each client.
#### Scenario: Wrong diagnostic
- **WHEN** the mutant crashes or another check fails
- **THEN** the report fails and does not count detection
#### Scenario: Repeatability
- **WHEN** worker count changes
- **THEN** case verdicts remain identical

### Requirement: Keep executions explicit
The runner SHALL isolate seeded edits and report gaps and skipped comparisons.
#### Scenario: No local inputs
- **WHEN** no optional source or trusted addon is specified
- **THEN** the corpus runs offline using repository fixtures and reports skipped source comparisons

#### Scenario: Interaction totals
- **WHEN** a test uses the pointer, keyboard, wheel or drag helpers
- **THEN** each requested input contributes once, including across reload, and an automatic leave during hover adds no extra input

### Requirement: Bound parallel seeded runs
The verifier SHALL isolate each seeded edit in its own copy, bound the total number of simultaneous client processes by the worker limit, and assign results to the requested client in a stable order.

#### Scenario: Overlapping mutations
- **WHEN** three workers execute cases on both clients
- **THEN** each process sees only the intended fault and the output retains the serial case order

#### Scenario: Misdirected result
- **WHEN** the expected failure is reported for a different client
- **THEN** the intended client has no detection for that case

### Requirement: Detect missing and stale background reports
The seeded suite SHALL pair working and defective addon callbacks on both clients. Each control SHALL require the expected event sequence and evidence before a defect can earn detection credit.

#### Scenario: Hidden view
- **WHEN** an injected bag update schedules a delayed report while the view is hidden
- **THEN** the control records nothing early and reports once the timer fires
- **AND** suppressing the callback for a hidden view fails the expected check

#### Scenario: Replaced run
- **WHEN** a run is replaced with the same ID before an earlier timer fires
- **THEN** the old callback records nothing and a new bag update reports successfully
- **AND** a guard that checks only the ID fails the stale report check

#### Scenario: Resumed run
- **WHEN** an addon loads before a run starts and loads again after a simulated reload
- **THEN** the control reports the restored value only in the resumed run
- **AND** omitting the restored fact fails its named assertion

### Requirement: Verify control quality and assertion origin
The runner SHALL require HIGH confidence for clean controls and an uncaught failure of the expected equality check for each seeded fault on each client.

#### Scenario: Exception imitates a failed check
- **WHEN** addon code throws the expected diagnostic without failing the named equality check
- **THEN** the runner rejects the detection

#### Scenario: Interaction and background faults
- **WHEN** an overlay intercepts pointer focus or an item request fails
- **THEN** controls check the resulting hint and request state and detect the corresponding defects

#### Scenario: Duplicate evidence
- **WHEN** a background, replacement or restored run receives the same report twice
- **THEN** the clean control fails

### Requirement: Detect premature menu cleanup and incorrect viewport restoration
The defect suite SHALL verify the callback and scroll state on both clients and require each broken case to fail its intended assertion.

#### Scenario: Dropdown opened
- **WHEN** the addon binds its close callback to OnShow
- **THEN** the premature callback fails the assertion before the list closes

#### Scenario: Correct selection with an incorrect offset
- **WHEN** the addon saves row 12 but restores the view one row too high
- **THEN** the saved selection still passes and the restored offset fails at 168 instead of 192

### Requirement: Preserve evidence across isolated defect workers
Seeded defect workers SHALL use the same build and static observations as clean controls. Workers SHALL fail if their assigned snapshot is missing or belongs to another client or build.

#### Scenario: Shared input for independent workers
- **WHEN** multiple defects run for one client
- **THEN** each fresh Lua process reads the same temporary client snapshot
- **AND** a wrong-client snapshot cannot supply a passing result

### Requirement: Verify reused row actions and cached tooltip content
The paired suite SHALL require both clients to detect a stale row click target and replacement of existing tooltip content.

#### Scenario: Click after reusing a row
- **WHEN** the label changes from 17 to 31 but the click callback retains 17
- **THEN** the initial click and updated label pass and the second click fails with the stale item ID

#### Scenario: Tooltip annotation replaces stock lines
- **WHEN** the addon sets the title instead of appending its annotation
- **THEN** the item title is present before the annotation and the expected line count increase fails

### Requirement: Detect stale choices across deferred work

The paired suite SHALL isolate each defect by exact case name and detect superseded requests on both clients.

#### Scenario: An earlier item request fails
- **WHEN** the addon requests another item before receiving the first failure
- **THEN** both simulated replies reach the clean addon and the replacement item becomes ready
- **AND** accepting the first reply for the second item fails the status assertion

#### Scenario: A protected button receives two changes during combat
- **WHEN** the addon selects a pet and then a target before combat ends
- **THEN** the protected button retains its original unit until combat ends and applies only the target
- **AND** retaining the first request fails the unit assertion

### Requirement: Delayed row updates and report bursts
The seeded suite SHALL detect stale delayed writes to recycled rows and duplicate reports for a single pending update on both clients.

#### Scenario: Rebound icon
- **WHEN** an earlier icon callback replaces the icon of a newly bound row
- **THEN** the detector requires the late row icon check to fail with the old file ID

#### Scenario: Hidden event burst
- **WHEN** two bag updates schedule two reports for one pending update
- **THEN** the detector requires the single burst report check to observe two reports instead of one

### Requirement: Restore settings after temporary test mode

The seeded suite SHALL detect lost settings when a run resumes or another addon takes over on either client.

#### Scenario: Resume with a saved false value
- **WHEN** a run enables preview, reloads and ends
- **THEN** preview returns to false and the backup is cleared
- **AND** treating false as an absent backup fails the restoration check

#### Scenario: Replace with an unrelated run
- **WHEN** a different addon starts a run during preview
- **THEN** the old addon restores its setting and clears the backup
- **AND** restoring only on a normal end fails the replacement check

### Requirement: Recheck clean controls across verification tools

The seeded runner, author report and packaged pilot SHALL check clean scenario names, counts and recorded limitations before accepting a HIGH rating for the seeded controls.

#### Scenario: Missing clean scenario with a successful defect list
- **WHEN** a client reports every defect detected but omits a clean scenario
- **THEN** its offline verdict and the combined seeded result fail

#### Scenario: Contradictory runtime evidence
- **WHEN** a HIGH control summary reports handled errors, failed tests, mock answers or guessed keys
- **THEN** the controls cannot support verification

### Requirement: Catch stale values in delayed background reports

The seeded controls SHALL check the reported balance after settlement on each client while the reporting frame is hidden.

#### Scenario: Balance changes between scheduling and delivery
- **WHEN** an injected bag update queues a report before a simulated purchase settles and the timer fires after settlement
- **THEN** the clean case emits one report at the settled balance and the defect fails the named balance assertion with the prior value

### Requirement: Detect stale edit box searches

The paired suite SHALL check delayed search results and Enter submission for Era and Forever using separate defects.

#### Scenario: Earlier search finishes last

- **WHEN** a second character extends a query and the first search returns last
- **THEN** the clean control keeps the newer result and the unguarded callback fails the latest result check

#### Scenario: Enter while a search is pending

- **WHEN** the user extends a query and submits before the new result arrives
- **THEN** the clean control submits the current text and releases focus
- **AND** submitting the previous result fails the submitted query check

### Requirement: Exercise character updates in an addon
Each client SHALL pass the four character controls with simulator-generated events and detect each isolated regression at the expected label assertion.

#### Scenario: Equipment slot becomes empty
- **WHEN** an item is equipped, an unrelated slot changes and the first item is removed
- **THEN** the original slot label stays accurate and retaining its prior item fails the final check

#### Scenario: Primary profession has a sparse skill index
- **WHEN** the primary profession refers to skill index six
- **THEN** reading skill index one fails the profession check and the clean label clears when the profession is removed

#### Scenario: Talent points are pending
- **WHEN** two points are spent and one is pending
- **THEN** displaying the pending amount fails the committed points check and applying the point updates the clean label

#### Scenario: Target aura update follows the player update
- **WHEN** different buffs apply to player and target
- **THEN** the player label ignores the target update and clears after expiration
- **AND** removing the unit filter fails the player buff check

### Requirement: Detect incomplete collection scans
The seeded gate SHALL require both clients to detect truncated bag scans and aura walks through named addon label checks.

#### Scenario: Empty slot before the final stack
- **WHEN** stacks of two and five matching items occupy slots one and four with slot two empty
- **THEN** stopping at the empty slot shows two instead of seven
- **AND** the clean label clears to zero on the next simulated bag update

#### Scenario: Buff on a later page
- **WHEN** the requested buff appears on the second filtered page
- **THEN** reading only the first page fails the buff name check
- **AND** the clean label clears when a second simulated aura update removes the buff

### Requirement: Check both sides of each seeded comparison
The runner SHALL reject detection credit when the clean scenario or the matching failure depends on unsupported answers or measurements that fail the current measurement gate.

#### Scenario: Clean scenario relies on a nearest measurement
- **WHEN** the working copy passes with HIGH confidence but a scenario uses a nearest answer
- **THEN** the corresponding defect has an invalid control on that client

#### Scenario: Expected failure from a defaulted call
- **WHEN** a faulty copy fails the intended assertion with the expected values but uses a typed default
- **THEN** the runner reports unsupported evidence and counts the defect as missed

#### Scenario: Current measurements only
- **WHEN** the control and faulty copy use only current exact or derived measurements with complete counts and no redactions
- **THEN** those measurements permit credit for the intended failure

### Requirement: Reuse a passing toolkit self-test
Plan checks and addon verification SHALL reuse a passing seeded report only for the same toolkit files, LuaJIT, platform, source selection and source pins. The `seeded` command SHALL always run fresh.

#### Scenario: Unchanged toolkit
- **WHEN** a second check runs with the same inputs
- **THEN** it reuses the passing report and says so on standard error

#### Scenario: Changed input
- **WHEN** a toolkit file, LuaJIT or a source pin changes, or `CT_FRESH_CONTROLS=1` is set
- **THEN** the controls run again

#### Scenario: Unusable cache
- **WHEN** an entry is unreadable, malformed, incomplete or failing, or the cache is not writable
- **THEN** the controls run and the command result does not depend on the cache
