# run-evidence Specification

## Purpose
How runs, attempts, verdicts and evidence are recorded, kept across reload, and collected outside the game.

## Requirements

### Requirement: Runs are recorded with identity
Each run SHALL record run ID, revision, plan digest, client, client build, character, and per-step attempts with verdict (pass, fail, skip, unverified, plus pending and inapplicable steps), timestamps, assertion outcomes, claimed verdict, and notes. Every change SHALL bump the revision.

#### Scenario: Retry
- **WHEN** a step fails and is retried
- **THEN** a new attempt is recorded and the earlier attempt is kept

### Requirement: A pass needs its evidence
A claimed pass SHALL record as pass only if every required (non-diagnostic) assertion passes. Contradicting evidence SHALL record fail. Missing, unreadable, ambiguous, or rolled-over evidence SHALL record unverified and keep the step open. Diagnostic assertions SHALL be recorded without gating. Evidence SHALL be labelled matched only when at least one required assertion exists and all required assertions passed; a step whose assertions are all diagnostic SHALL be labelled diagnostic-only. A log assertion SHALL read only lines added after the attempt opened unless its scope is session. The attempt boundary SHALL be found by position in the log; if it cannot be located unambiguously the result is unverified. An absent assertion SHALL pass only when the window holds at least one new line.

#### Scenario: Missing log line
- **WHEN** the player claims pass and the required line is absent
- **THEN** the attempt records unverified with the claim retained

#### Scenario: Stale line
- **WHEN** the expected line exists only from before the attempt opened
- **THEN** the assertion is unverified

#### Scenario: Absence
- **WHEN** an assertion requires a line to be absent and it appears
- **THEN** the attempt records fail

#### Scenario: Absence with debug off
- **WHEN** no new log lines arrived during the attempt
- **THEN** an absent assertion is unverified, not pass

#### Scenario: Diagnostic only
- **WHEN** a step's assertions are all diagnostic and the player passes it
- **THEN** the attempt records pass with evidence diagnostic-only

#### Scenario: Repeated startup block
- **WHEN** the same startup lines appear in every session of the log and the player reloads mid-step
- **THEN** only lines after the snapshot position count as new

### Requirement: Results survive reload
The runner SHALL keep the run in SavedVariables (`CheckThatDB.global.runs`), open an attempt before the player acts, keep that attempt (with its log snapshot) across `/reload`, resume the current step after login, and offer an immediate export string. Results SHALL be labelled "saved on reload" until the game flushes them. The runner's own log SHALL be readable as an evidence source at `CheckThatDB.global.log.entries`.

#### Scenario: Reload mid-step
- **WHEN** a step has `reload: after_action` and the player reloads
- **THEN** the same attempt is current after login and verifies against the log lines written during load

### Requirement: Reviewer-only evidence is preserved
Where a plan names reviewer-only evidence, exports SHALL retain the exact reviewer instruction and the recorded outcome.

#### Scenario: Reviewer step
- **WHEN** a step has `reviewer` text
- **THEN** the report lists it with the step

### Requirement: External scripts collect evidence centrally
Provided scripts SHALL copy CT and tested-addon SavedVariables from a WTF or saved-copy directory into one central directory, deduplicating by content hash and by run ID plus revision, convert SavedVariables and results strings to JSON, and write a readable report of every non-passing step. Scripts SHALL NOT modify game files.

#### Scenario: Duplicate collection
- **WHEN** the script runs twice with no new reload
- **THEN** the central directory has one copy per file and one file per run revision

### Requirement: Runs are bound to their plan and character
A run SHALL resolve its steps from the exact plan version (digest) it started with, even after a newer import. The active run SHALL be tracked per character and realm; another character SHALL not resume or read evidence for it.

#### Scenario: Reimport during a run
- **WHEN** a plan with changed step IDs is imported while a run is active
- **THEN** the active run keeps using the plan it started with

#### Scenario: Character switch
- **WHEN** another character logs in
- **THEN** it has no active run from the first character

### Requirement: Undo follows commit order
Undo SHALL revert the most recent verdict in the order verdicts were committed and drop any retry attempt opened after it.

#### Scenario: Undo after fail
- **WHEN** a step fails, a retry opens, and the player presses Undo
- **THEN** the failed verdict and the open retry are removed and earlier steps are untouched

### Requirement: Screenshots are collected by time window
A step MAY ask for a screenshot taken by the player with the game's own key. The collector SHALL copy screenshot files whose modification time falls inside an attempt's window into that run's folder, and the report SHALL list them under the step. The runner SHALL NOT capture screenshots itself. The collector SHALL also count the screenshot files that fall inside no window but within one hour of an attempt, and SHALL say so in its summary on every collect, also when the matched files were copied earlier. With `--verbose` it SHALL name each such file with the nearest attempt and the gap in seconds. With `--all-shots` it SHALL copy them to `unassigned-shots/` in the folder of the nearest run, and no step SHALL list them.

#### Scenario: Screenshot in window
- **WHEN** a screenshot file was written during a step's attempt
- **THEN** collect copies it under the run and the report names it for that step

#### Scenario: Screenshot outside every window
- **WHEN** a screenshot file was written 13 minutes after the last attempt closed
- **THEN** collect copies nothing for it and its summary says one screenshot matched no attempt

#### Scenario: Old screenshots stay out
- **WHEN** the screenshot folder holds files from days before any run
- **THEN** the summary does not count them

#### Scenario: Second collect
- **WHEN** collect runs twice and a screenshot in a window was copied by the first
- **THEN** the second summary counts it as matched, not as unmatched

#### Scenario: Verbose names the gap
- **WHEN** the same collect runs with `--verbose`
- **THEN** the output names the file, the nearest attempt and the gap in seconds

#### Scenario: Keep unmatched files
- **WHEN** the same collect runs with `--all-shots`
- **THEN** the file is copied under `unassigned-shots/` and no step lists it

### Requirement: Partial verdict
A step MAY be recorded as partial, meaning it mostly works. A partial claim SHALL be gated by required evidence exactly like a pass: matched evidence records partial, contradicting evidence records fail, missing evidence records unverified. A partial step SHALL advance the run like a pass, SHALL be counted separately, and SHALL be listed in the report with its note.

#### Scenario: Partial with evidence
- **WHEN** the player records partial with a note and the required evidence matched
- **THEN** the attempt records partial with the note and the run moves to the next step

#### Scenario: Partial without evidence
- **WHEN** the player records partial and required evidence is missing
- **THEN** the attempt records unverified and the step stays open

### Requirement: Fail moves on
A fail result SHALL move the run to the next pending step, like pass, partial and skip. Only an unverified result SHALL keep the step open. Undo SHALL reopen a failed step.

#### Scenario: Fail on the last step
- **WHEN** the tester records fail on the last pending step
- **THEN** the run is complete and shows the results

### Requirement: Missing evidence is explained in the log
When a result is recorded with a missing or contradicting required check, the log line SHALL end with the reason.

#### Scenario: Unverified
- **WHEN** a pass is recorded without the awaited line
- **THEN** the log reads "step <id> unverified evidence unverified: <reason>"

### Requirement: An auto step records its own pass
While an auto step has an open attempt, the runner SHALL re-read the required assertions at least twice a second, whether or not the card is shown. When every required assertion is met, the runner SHALL record the pass by the same evidence gate as a player's pass, with the claim labelled `auto`, and SHALL move to the next pending step. Reading and recording SHALL send no input and SHALL start no game action.

#### Scenario: Hidden card
- **WHEN** the awaited log line appears while an auto step is open and the card is hidden
- **THEN** the step records pass with evidence matched and claim auto, and the next step is current

#### Scenario: Card closed before the auto step
- **WHEN** the player closes the card on a manual step, records it with `/ct pass`, and the next step is an auto step whose awaited line then appears
- **THEN** the step records pass with claim auto while the card stays closed

#### Scenario: Line appears
- **WHEN** the awaited log line appears while an auto step is open
- **THEN** the step records pass with evidence matched and claim auto, without a button press

#### Scenario: Not all met
- **WHEN** one of two required assertions is met and the other is waiting
- **THEN** the step stays open and records nothing

#### Scenario: Player clicks first
- **WHEN** the player records fail on an auto step before its checks are met
- **THEN** the step records the player's result and the runner does not record another

#### Scenario: Undo
- **WHEN** the player undoes an automatic pass or any later result of the step
- **THEN** the step reopens and the runner can settle it again

#### Scenario: Reload requested
- **WHEN** an auto step asks for a reload after the action and its checks are met before the reload happened
- **THEN** the runner waits for the reload, and the timeout still settles the step

#### Scenario: Check changes between reads
- **WHEN** a check reads met on the card refresh but not when the runner records the result
- **THEN** the runner records nothing and tries again on the next refresh

### Requirement: An auto step settles at its timeout
When an auto step has a timeout and that many seconds have passed since its attempt opened with the checks not all met, the runner SHALL settle the step once, as an automatic pass claim through the evidence gate. A contradicted required assertion SHALL record fail. Missing, unreadable or rolled-over evidence SHALL record unverified and keep the step open. The step SHALL NOT fail only because a check read bad earlier and recovered before the timeout.

#### Scenario: Contradicting evidence at timeout
- **WHEN** the timeout passes and a required state check still reads wrong
- **THEN** the step records fail with evidence contradicts and claim auto

#### Scenario: Missing evidence at timeout
- **WHEN** the timeout passes and the awaited line never appeared
- **THEN** the step records unverified and stays open

#### Scenario: Recovery before timeout
- **WHEN** a required check reads bad and then reads met before the timeout
- **THEN** the step records pass

#### Scenario: Reload keeps the clock
- **WHEN** the player reloads the interface while an auto step is open
- **THEN** the timeout still counts from the time the attempt opened

### Requirement: An automatic result is settled once and labelled
The runner SHALL settle an auto attempt at most once. After an automatic unverified result the card opens the retry attempt as it does for any unverified step, but the runner SHALL NOT settle that attempt or any later one until the player acts. The attempt, the debug log line, the results string and the report SHALL show that the runner settled it, also while a retry is open.

#### Scenario: No loop of automatic results
- **WHEN** an auto step records unverified at its timeout and the retry attempt is open
- **THEN** the runner records no further automatic result until the player acts

#### Scenario: Reviewer can tell
- **WHEN** a reviewer reads the report for an automatic result, including while a retry attempt is open
- **THEN** the report labels the result as recorded by CheckThat, not by the player

### Requirement: Ended runs stay recorded
Ending a run SHALL set an optional run-level `endedAt` time and bump the revision once. The end SHALL keep every step record, attempt and note. Exports, the saved run and the debug report SHALL mark the run ended, even when every recorded verdict is pass. An ended run SHALL accept no verdict, Undo, auto-settle or reload resume. A saved run without `endedAt` SHALL read as not ended.

#### Scenario: Ended run exported
- **WHEN** a player ends a run with 3 of 8 steps resolved and exports it
- **THEN** the export holds the 3 verdicts, the 5 steps as they were, and the ended time

#### Scenario: Reload after end
- **WHEN** the player reloads after ending a run
- **THEN** the run is still ended and no step resumes

### Requirement: Attempts snapshot only the logs a step checks
When a step opens an attempt, CheckThat SHALL record a position in each log source that an attempt-scoped log or log-sequence assertion of that step names, and in no other log. A position SHALL hold the log length and its last 12 lines. A log source that a step does not check MUST NOT be recorded for that step.

#### Scenario: Unchecked log is not recorded
- **WHEN** a plan declares logs "debug" and "other" and a step checks only "debug"
- **THEN** the attempt of that step holds a position for "debug" and none for "other"

#### Scenario: Session-scope assertion needs no position
- **WHEN** a step's only log assertion has session scope
- **THEN** the attempt records no log position

### Requirement: A log without a position is never all new
When an attempt-scoped assertion names a log source that has no position in the attempt, the check SHALL give "unverified" and MUST NOT count the whole log as new lines.

#### Scenario: Missing position
- **WHEN** an attempt lacks a position for the asserted source and the log holds a matching line
- **THEN** the check does not pass and the note says the log position is missing

### Requirement: An absence is not shown after the log rolled
When the boundary of an attempt was found by search and the saved tail is not distinctive (fewer than half of its lines differ), a check that a line is absent SHALL be unverified when the new lines hold no such line, and SHALL fail when one does. When the tail is distinctive, the boundary SHALL count as exact and an absence check SHALL be judged on the new lines. Checks for a present line SHALL be judged as before.

#### Scenario: Rolled log
- **WHEN** a ring log rolled over so far that lines near the boundary may be missing
- **THEN** an absence check does not pass

#### Scenario: Flooded tail
- **WHEN** a ring log rolled and the saved tail is one repeated line
- **THEN** an absence check does not pass

#### Scenario: Full ring with a distinctive tail
- **WHEN** a full ring log pushed old lines out and the saved tail is found once
- **THEN** an absence check passes when no new line matches, and fails when one does

### Requirement: Older full snapshots stay usable
A run saved with full-array snapshots SHALL keep checking correctly after an update.

#### Scenario: Old run after update
- **WHEN** an open attempt holds a full-array snapshot
- **THEN** its new lines are found as before

### Requirement: Unused plan copies are pruned
CheckThat SHALL delete a stored plan copy that no stored run, no loaded plan and no recent-list entry names. Pruning SHALL run when a plan is imported, a plan is cleared or a run is deleted.

#### Scenario: Orphan after Clear plan
- **WHEN** a plan was imported twice with different content and only one revision has a run
- **THEN** the other revision is deleted at the next import or clear

#### Scenario: Run keeps its plan
- **WHEN** a stored run names a plan copy
- **THEN** that copy stays, even when it is not loaded

### Requirement: Old runs are pruned to a limit
CheckThat SHALL keep at most the configured number of runs, newest first, and MUST NOT delete the current run of any character.

#### Scenario: Limit reached
- **WHEN** a new run starts and the limit is exceeded
- **THEN** the oldest non-current run is deleted and its plan copy follows the pruning rule

### Requirement: The report lists every step
The central report (`ct.py report`) SHALL print, for each run, a `result:` line (ok, UNVERIFIED or FAIL with counts) and a table with one row per step in plan order: step id, verdict, evidence state, attempt count and note. Detail lines for attempts and evidence SHALL stay for steps that did not pass. A step that passed after a failed or unverified attempt SHALL list those attempts too.

#### Scenario: Passing step with evidence
- **WHEN** a run holds a step that passed through a log assertion
- **THEN** the table has a row for it with verdict pass, evidence state met and its attempt count

#### Scenario: Passing step without evidence
- **WHEN** a step passed on the player's click alone
- **THEN** the row shows evidence state none and the step has no detail lines

#### Scenario: Failing step keeps its detail
- **WHEN** a step failed
- **THEN** the table has a row and the attempt and evidence detail lines follow as before

#### Scenario: Unverified evidence
- **WHEN** a step has an assertion outcome that is unverified or has no result
- **THEN** its row shows evidence state missing

#### Scenario: A pass after a rerun
- **WHEN** a step failed once and passed on its second attempt
- **THEN** the report lists the failed attempt under the step

### Requirement: Fact assertions are judged on parsed values
A fact assertion SHALL read the facts of the named addon and key that arrived since the attempt opened. A value SHALL be a boolean for `true` and `false`, a number when it reads as one, else text. With no matching fact the result SHALL be unverified. With facts that break the operator the result SHALL be fail. `which: last` judges the newest fact, `any` passes when one matches, and `all` passes when every one matches.

#### Scenario: Value out of range
- **WHEN** a step needs `between [1, 5]` and the fact `level=9` arrives
- **THEN** the assertion fails and the step cannot pass

#### Scenario: Fact never arrives
- **WHEN** no fact with the key arrives
- **THEN** the assertion is unverified, not failed

#### Scenario: Number as text
- **WHEN** the fact reads `name=abc` and the assertion is `type number`
- **THEN** the assertion fails

#### Scenario: Approximate value
- **WHEN** a step needs `approx 0.5` with tolerance 0.01 and the fact reads 0.504
- **THEN** the assertion passes

### Requirement: Counts judge how many lines matched
With `count`, the result SHALL pass when the number of matching new lines fits. More than the maximum SHALL fail. Fewer than the minimum SHALL be unverified, as the line can still arrive. A count that allows zero SHALL need a readable log whose boundary is known, like an absence check.

#### Scenario: Too many, shown at once
- **WHEN** a step needs exactly two reports and a third arrives
- **THEN** the card shows the check as failed at once, not only when the result is recorded

#### Scenario: Called twice
- **WHEN** a step needs `exactly 2` and two matching lines arrive
- **THEN** the assertion passes

#### Scenario: Called three times
- **WHEN** a step needs `exactly 2` and three matching lines arrive
- **THEN** the assertion fails

#### Scenario: Called once
- **WHEN** a step needs `min 2` and one line has arrived
- **THEN** the assertion is unverified

### Requirement: Silence on a quiet source is a result
On a quiet source, an absence check or a count that allows zero SHALL pass when the log is readable, its boundary is known and no matching line arrived. An unreadable source SHALL stay unverified with the reason shown.

#### Scenario: No Lua errors
- **WHEN** a step needs no line on the quiet error source and none arrived
- **THEN** the assertion passes

#### Scenario: Source unreadable
- **WHEN** the plan's quiet source cannot be read
- **THEN** the assertion is unverified and says the source cannot be read

#### Scenario: Error expected
- **WHEN** a step needs one line matching a pattern on the error source and it arrived
- **THEN** the assertion passes

### Requirement: Lua errors are recorded while a run is open
While a run is open, CheckThat SHALL record each Lua error as one line in a bounded list in its saved variables, with the message cut to 200 characters, a rate limit like facts, and a debug log line. It SHALL pass every error on to the handler that was set before it and SHALL NOT raise errors itself. Plans read the list as a quiet log source. No error SHALL be recorded when no run is open.

#### Scenario: Error during a step
- **WHEN** an addon raises a Lua error while a run is open
- **THEN** a line with its message is added, the earlier handler still receives the error, and a step that needs no error line fails

#### Scenario: No run
- **WHEN** an error occurs with no run open
- **THEN** nothing is recorded

#### Scenario: Flood
- **WHEN** an addon raises hundreds of errors in one second
- **THEN** only the rate limit's worth are kept and one debug line says the rest were dropped

#### Scenario: Handler replaced
- **WHEN** another addon replaced the error handler after CheckThat set its own
- **THEN** CheckThat sets its handler again when a run starts or a category is triggered

#### Scenario: Handler slot held by BugGrabber
- **WHEN** BugGrabber holds the handler slot and makes setting a handler do nothing
- **THEN** the debug report shows the handler as blocked, and CheckThat records a line for each rise of a BugGrabber error counter, also for an error that was already in its list

#### Scenario: Error before the step
- **WHEN** an error counted by BugGrabber happened before a step opened
- **THEN** it does not count against that step

#### Scenario: Nothing is recording
- **WHEN** no handler is set, BugGrabber is not loaded, and the tester records a result on a step that needs no Lua error
- **THEN** CheckThat records a line that says it cannot see errors, and the step does not pass on silence

#### Scenario: Earlier handler raises
- **WHEN** the handler set before CheckThat's raises an error
- **THEN** CheckThat records the error, says so in the debug log, and raises nothing in the game's handler

### Requirement: Recorded errors name their addon and keep a stack
Each recorded Lua error line SHALL read `<time>.<counter> [<addon>] <message>`, where the addon is the name in `AddOns\<Name>\` in the message, `?` when there is none, and `CheckThat` for lines CheckThat adds. The first error of each step SHALL keep its call stack on one line in a second saved list, cut to 600 characters, never with locals. When another addon takes the error handler during a run, CheckThat SHALL set its own again, at most once a second.

#### Scenario: Two addons
- **WHEN** errors from two addons are recorded
- **THEN** each line carries its own addon name and a check can match one of them

#### Scenario: One stack for a step
- **WHEN** a step records two errors
- **THEN** one stack is kept, and the next step keeps one again

#### Scenario: A taken handler
- **WHEN** another addon replaces the handler during a run
- **THEN** CheckThat sets its own again within a second, and a flood of replacements logs only a few lines

### Requirement: A failed attempt keeps the log lines that arrived
When an attempt records fail or unverified, it SHALL keep, for each log its step checks (not `session` scope), the first 20 new lines, each cut to 200 characters, as `excerpt`. A pass SHALL keep none. A log that cannot be read, or whose start is lost, SHALL add none. A run SHALL keep at most about 60 000 bytes of excerpt lines and check hit text together: when it holds more, the attempts that finished earliest lose their excerpt and hit text first. The results string SHALL stay version 1. The report SHALL print the lines under the attempt.

#### Scenario: A failure
- **WHEN** a step fails after 30 new log lines
- **THEN** its attempt holds the first 20, each at most 200 characters, and the report prints them

#### Scenario: A pass
- **WHEN** a step passes
- **THEN** its attempt holds no excerpt

#### Scenario: Over the budget
- **WHEN** the excerpts and hits of a run exceed the budget
- **THEN** the oldest attempts lose theirs and the newest keep them

### Requirement: One error stack for each attempt
CheckThat SHALL ask for an error stack only when a step opens a new attempt, not when the card refreshes an attempt that is already open. A verdict from a slash command that opens an attempt SHALL ask for a stack in the same way as the card.

#### Scenario: Card refresh
- **WHEN** the card refreshes a step whose attempt is open
- **THEN** no second stack is requested

#### Scenario: Slash verdict
- **WHEN** a verdict from a slash command opens a new attempt
- **THEN** that attempt is armed for a stack

### Requirement: The report shows error stacks
`collect` SHALL keep the saved error lines and call stacks. The report SHALL print, under a failed or unverified attempt, each error whose `<time>.<counter>` key falls in the attempt's open time, with its stack, and SHALL say when the time also fits another attempt. Json and junit reports SHALL leave stacks out unless asked.

#### Scenario: A stack in the window
- **WHEN** an error with a stack was raised while a failed attempt was open
- **THEN** the report prints the error and its stack under that attempt

#### Scenario: Stacks stay private by default
- **WHEN** a json or junit report is made without `--stacks`
- **THEN** it holds no stack text

### Requirement: The report has machine-readable formats
`ct.py report` SHALL support `--format json` and `--format junit`, and `--strict`. One rule SHALL classify each step for every format: a pass or partial claim with a failed required outcome is a fail, one with a required outcome without a result is unverified. Fail and unverified are failures in JUnit; pending, skip, deselected and inapplicable are skipped with a reason; partial passes. `--strict` SHALL exit 1 when any step failed or is unverified, or no run exists.

#### Scenario: CI gate
- **WHEN** `report --format junit --strict` runs over a run with a failed step
- **THEN** the XML holds a failure for that step and the exit code is 1

### Requirement: Status checks the evidence folder
`ct.py status` SHALL print one row for each run at its newest readable revision (steps done over steps that apply, fail, unverified and open counts, age, estimated export size), and SHALL name every unreadable revision, every conflict or decode failure `collect` logged, and any run over 80% of the 2 MB export limit. It SHALL exit 1 when it names a problem or finds no run, and SHALL NOT judge test results.

#### Scenario: A damaged revision
- **WHEN** the newest revision file of a run is not valid JSON
- **THEN** status names it, still shows the newest readable revision and exits 1

#### Scenario: A clean folder
- **WHEN** every revision is readable and nothing conflicts
- **THEN** status says there are no problems and exits 0

### Requirement: Open-attempt snapshots are not a conflict
`collect` and `import-results` SHALL compare two stored copies of one run revision as an export would hold them. Copies that differ only by open-attempt snapshots SHALL NOT conflict.

#### Scenario: Collected, then imported
- **WHEN** a revision is collected from saved variables and the same revision is imported from `/ct export`
- **THEN** the second store reports the same revision, not a conflict

### Requirement: The report can be narrowed and one step shown
`ct.py report --failed-only` SHALL keep only the runs and steps that failed or are unverified, by the same rule as `--strict`, and say when there are none. `ct.py show <run>` SHALL print one run as the report does, and `ct.py show <run> <step>` SHALL print that step with every attempt, log excerpt and error stack. A run name SHALL be an exact id or part of an id that names one run. An unknown or unclear run or step SHALL exit 2 and list the choices.

#### Scenario: One step with its history
- **WHEN** `show R-1 a` runs for a step that failed once and then passed
- **THEN** both attempts print and no other step does

#### Scenario: An unclear name
- **WHEN** `show` names a step the run does not have
- **THEN** it exits 2 and lists the run's steps

### Requirement: Status can be watched
`ct.py status --watch` SHALL print the status again every `--interval` seconds until interrupted, and SHALL return the exit code of the last status. It SHALL NOT combine with `--json`.

#### Scenario: Two rounds
- **WHEN** the watch runs two rounds over a healthy folder
- **THEN** it prints twice and returns 0

### Requirement: A read-only viewer browses the evidence
`ct.py browse` (and `tools/ct_tui.py`) SHALL open a read-only terminal viewer with a runs screen (failures first, then unverified, newest first), a steps screen in plan order that can be narrowed by result and category, and a step screen that shows the classified result and the player's verdict first, then one attempt with its note, checks, log lines and error stacks. It SHALL show evidence as plain text.

#### Scenario: Failing runs first
- **WHEN** the viewer opens over a failing run, an unverified run and a passing run
- **THEN** the runs screen lists them in that order

### Requirement: The viewer follows the evidence folder
The viewer SHALL reload when the evidence folder changes, SHALL keep the selected item by id, and SHALL keep the newest readable revision of a run that is being written.

#### Scenario: A reload keeps the selection
- **WHEN** the evidence changes so the selected run moves to another row
- **THEN** the cursor stays on that run

### Requirement: The viewer needs a terminal and says so
Without a terminal or without Textual, the viewer SHALL exit 2 and print the equivalent commands or the install command. It SHALL check for a terminal before it imports Textual.

#### Scenario: No terminal
- **WHEN** the viewer starts with its output redirected
- **THEN** it prints the `status`, `report --failed-only` and `show` commands and exits 2

### Requirement: The viewer exports after it shows what it will write
The viewer SHALL show the scope, format, file and whether stacks are included before it writes a report, and SHALL leave stacks out of a JSON or JUnit export unless the user adds them.

#### Scenario: Stacks are opt-in
- **WHEN** the export dialog is set to JSON and the user has not asked for stacks
- **THEN** it says the stacks are left out and the file holds none

### Requirement: The viewer's runs and steps screens show state in words and marks
The viewer SHALL show each run's and step's state as a word and a mark (color only helps), SHALL count each run once with fail before unverified and call the rest "no flags", and SHALL show steps done over steps that apply. Below 76 columns the screens SHALL show only the result, the id and (for runs) the done fraction; from 76 columns they SHALL add the other columns. A category chip SHALL follow the evidence-based result of its steps. A filter with no match SHALL say so.

#### Scenario: A narrow terminal
- **WHEN** the terminal is 40 columns wide
- **THEN** the runs table has the result, run and done columns, and a resize to 100 columns brings back plan, revision, counts and age

#### Scenario: An overturned pass
- **WHEN** a step's pass is contradicted by its required evidence
- **THEN** its category chip is red, not green

### Requirement: A check that did not pass records what it looked at
Each check outcome that is not a pass SHALL record, from the same lines the check judged, its `kind`, `scope`, `source`, `label`, a `rule` in words, `window` (lines looked at), `matched`, and up to 3 `hits` of `{n, line}` where `n` is the 1-based position inside the window and `line` is cut to 200 characters. This SHALL hold also for a failing diagnostic in a passing attempt. A passing outcome SHALL record none of these. Every key SHALL be optional and the results string SHALL stay version 1.

#### Scenario: A forbidden line
- **WHEN** an absent check fails because two new lines match
- **THEN** its outcome says `a forbidden line appeared`, has `matched` 2 and a hit for each line with its position

#### Scenario: A count over its bound
- **WHEN** a count allows one match and three lines match
- **THEN** the first hit is the second matching line

#### Scenario: A sequence that stopped
- **WHEN** a sequence of three lines finds two
- **THEN** the outcome has `matched` 2, `stoppedAt` 3 and a hit for item 2

#### Scenario: No match
- **WHEN** a check finds no matching line
- **THEN** it records `matched` 0 and no hits

### Requirement: Sequence, fact and state checks add their own detail
A sequence SHALL record `item` on its hit and `stoppedAt`. A fact hit SHALL record its `value`. A state check SHALL record `observed`.

#### Scenario: A fact
- **WHEN** a fact check fails on its last fact
- **THEN** the hit is that fact's line, with its position and value

### Requirement: Hit text that is dropped for size is marked
When a run is over its byte budget, an attempt that loses its hit text or observed value SHALL keep each check's `rule`, `shape`, `matched`, `window` and reason and SHALL mark the check `trimmed`. The budget SHALL hold for every attempt that kept such text, a passing one too.

#### Scenario: Trimmed
- **WHEN** the budget forces the oldest attempt to drop its hits
- **THEN** its failed checks keep their rule and counts, have no hits and are marked trimmed

### Requirement: Tools can read the check detail
`schema/run-results.schema.json` SHALL describe the run record with these keys. `ct.py` SHALL treat a revision with malformed hits or counts as unreadable. The Markdown report SHALL print each check that did not pass with its rule, counts and hit lines, and mark the hit lines in the excerpt.

#### Scenario: A run the addon wrote
- **WHEN** a run saved by the addon with a failed check is validated
- **THEN** it passes the schema and the report names the rule and the lines

### Requirement: Machine reports keep log text opt-in
JSON and JUnit reports SHALL include the rule's `shape` (the rule with the plan's literals left out), counts and hit positions, and SHALL include line text, values and the full rule only when asked. JUnit SHALL take a failure's checks from the attempt its result comes from.

#### Scenario: Line text is opt-in
- **WHEN** a JSON report is made without `--lines`
- **THEN** it has hit positions and no line text

### Requirement: A saved run says which format and which CheckThat wrote it
A run SHALL carry `ct` (the major version), `formatRev` (the newest revision that wrote it, never lowered by a writer) and `writerVersion` (the CheckThat version that last changed it, omitted when unknown). A finished attempt SHALL carry `formatRev`. A run saved before has none of these and a reader SHALL treat their absence as unknown. The results string SHALL stay version 1.

#### Scenario: A new run
- **WHEN** a run starts and an attempt finishes
- **THEN** the run holds `ct`, `formatRev` and `writerVersion`, and the attempt holds `formatRev`

#### Scenario: An older writer
- **WHEN** a run with a higher `formatRev` is changed by this version
- **THEN** its `formatRev` stays at the higher value

### Requirement: An attempt says which CheckThat wrote it
An attempt SHALL carry `writerVersion`, the CheckThat version when it opened, omitted when unknown. A verdict recorded by another version, or on an attempt without `writerVersion` by a known one, SHALL add `finishedWriter`, with the text `unknown` when only the version at the verdict is unknown. A reader SHALL NOT infer a version for an attempt that has none, and a later save of the run SHALL NOT change the attempt's versions.

#### Scenario: One version
- **WHEN** one version opens an attempt and records its result
- **THEN** the attempt holds `writerVersion` and no `finishedWriter`

#### Scenario: An update while the step is open
- **WHEN** a newer version records the result of an open attempt
- **THEN** the attempt keeps `writerVersion` and holds the newer version in `finishedWriter`

#### Scenario: A later save
- **WHEN** a newer version only changes the run after the result
- **THEN** the attempt keeps the versions it had

### Requirement: A run records weak Lua error coverage
CheckThat SHALL report coverage as `confirmed` (its handler holds the slot, BugGrabber's list is readable, or the observed error frame has received a message from the current handler in this session), `unconfirmed` (the frame is observed and nothing has arrived) or `blocked` (nothing records errors). A finished attempt SHALL carry `errorCoverage` when the weaker of the coverage at its opening and at its verdict is not `confirmed`. Coverage SHALL NOT change a verdict. The player command `/ct checkerrors` SHALL send one marked message through the current handler and say whether it arrived. CheckThat SHALL NOT record the marker as an error and SHALL NOT send it without the command.

#### Scenario: A handler that swallows errors
- **WHEN** a handler installed before CheckThat drops errors and the player types `/ct checkerrors`
- **THEN** CheckThat says that it did not receive the test error and coverage stays `unconfirmed`

#### Scenario: The marker is not evidence
- **WHEN** the marker reaches CheckThat or BugGrabber's list
- **THEN** the error list holds no line for it

### Requirement: A run of a newer major format is kept aside untouched
When the addon loads, a run whose `ct` is higher than the major it knows, or is present and not a whole number, SHALL be moved, as the same table, out of the runs the addon uses, SHALL NOT be counted, shown, resumed, pruned or changed, and its plan SHALL be kept (when the run names none, the plans stored at that moment). The addon SHALL tell the player how many such runs there are.

#### Scenario: Kept aside
- **WHEN** the saved variables hold a run with a higher `ct` and the runs are pruned
- **THEN** that run is unchanged and takes no place in the limit

### Requirement: A run set aside keeps its id and comes back safely
A new run SHALL NOT take the id of a run set aside. A run set aside SHALL move back when the addon reads its major, and never over a readable run with the same id.

#### Scenario: A namesake
- **WHEN** a readable run appears with the id of a run set aside and the addon then reads that run's major
- **THEN** both runs stay where they are

### Requirement: The tools refuse a newer major before they read it
`ct.py` SHALL refuse a run whose `ct` is higher than it reads, or present and not a whole number, before it checks any other key, SHALL name the file and the number, and SHALL accept a higher `formatRev`. `collect` and `import-results` SHALL refuse such a run.

#### Scenario: A newer revision of a run
- **WHEN** the newest revision file of a run is in a newer major format and an older one is readable
- **THEN** `status` names the file and the reason, `report` warns, and `report --strict` exits 1

### Requirement: A refusal is kept until the run is stored
`collect` SHALL store nothing of a refused run and SHALL keep the refusal until a revision at least as new is stored. `report` SHALL warn when it shows an older revision, or none, because a newer one could not be read, and `report --strict` SHALL fail.

#### Scenario: A refusal outlives the collect
- **WHEN** `collect` refused a run and an older revision of it is stored
- **THEN** `report --strict` exits 1 until a revision at least as new as the refused one is stored

### Requirement: The format page matches the code
`docs/results-format.md` SHALL state the current `ct` and `formatRev` and list a row for the current revision, and a test SHALL fail when it does not agree with `Run.MAJOR`, `Run.FORMAT_REV` and the major `ct.py` reads.

#### Scenario: A revision without a row
- **WHEN** `Run.FORMAT_REV` is raised and the page is not updated
- **THEN** the tools tests fail

### Requirement: The report matches stacks to each attempt
`report --stacks` in the json and junit formats SHALL attach the stacks to the attempt whose open time holds them, also for an attempt that failed and was followed by a pass. A recovered failure's stacks SHALL appear in the junit `system-out` of its step. The "time also fits another attempt" label SHALL stay.

#### Scenario: Fail then pass
- **WHEN** a step failed with an error stack, was retried and passed
- **THEN** the json report holds the stack on the failed attempt and the junit step lists it in system-out

### Requirement: A reopened step shows no old evidence
After Undo or a rerun reopens a step that had a result, the step SHALL carry `reopened` in its saved record until an attempt finishes or the step leaves the run. The report table, json and junit reports SHALL show a pending step that is flagged, or that holds a finished attempt, as "awaiting retry" with evidence `none`, not the earlier attempt's note and evidence. This holds also when Undo removed the step's only attempt. A step that is not pending SHALL ignore the flag. A run saved before the marker existed SHALL still show "awaiting retry" for a pending step that holds a finished attempt.

#### Scenario: Rerun
- **WHEN** a step with a failed attempt with bad evidence is reopened
- **THEN** the table shows awaiting retry and evidence none, and the earlier attempt stays in the export

#### Scenario: Undo of the only attempt
- **WHEN** the tester undoes the only verdict of a step
- **THEN** the step holds no finished attempt, its record says `reopened`, and the table shows awaiting retry

#### Scenario: Untouched steps in a rerun
- **WHEN** a category rerun reopens two steps and a third step never had a result
- **THEN** only the two are flagged and the third reads as before

#### Scenario: Removed from the run
- **WHEN** a reopened step's category is removed from the run
- **THEN** the flag is gone and the step is not shown as awaiting retry

#### Scenario: Retry finishes
- **WHEN** a reopened step gets a new verdict
- **THEN** the marker is gone and the table shows the new verdict

#### Scenario: Machine reports
- **WHEN** the json or junit report covers a reopened step
- **THEN** it gives the same "awaiting retry" reason as the table

#### Scenario: Run from 0.16.0
- **WHEN** the tools read a run with no `reopened` key and a pending step with a finished attempt
- **THEN** the table shows awaiting retry as before

### Requirement: Collection reads saved variables without luajit and follows the plan
The collector SHALL decode saved-variables files with a pure-Python reader that gives the same JSON as `tools/sv2json.lua`. Given a plan, it SHALL collect the saved-variables files that define the plan's `logs.*.global` names, the plan's addon file and CheckThat's own file; without a plan it SHALL collect the default addon list. It SHALL print each source file's path, modified time and age, and SHALL warn about a plan global that no file defines. It SHALL accept a screenshot time slack in seconds (default 2). The reader and `tools/sv2json.lua` SHALL normalize a table's children before they decide it is an array (an array only when the surviving keys are exactly 1..N), SHALL resolve two keys with the same text by one rule (a string key beats a number key, a number key beats a boolean key, the greater number wins), and SHALL load only text chunks. The reader SHALL accept a backslash before CR, LF, CR-LF or LF-CR in a string as one newline.

#### Scenario: A plan for another addon
- **WHEN** a plan's log names a global that only a made-up addon's file defines
- **THEN** `collect --plan` copies that file and no unrelated addon's file

#### Scenario: A global nobody defines
- **WHEN** a plan names a global that no collected file defines
- **THEN** `collect` warns and names the global

#### Scenario: Reader and luajit agree
- **WHEN** both read the same fixture
- **THEN** the JSON text is identical

#### Scenario: Slack
- **WHEN** a screenshot lies 1 second outside an attempt and the slack is 0
- **THEN** it counts as matching no attempt

#### Scenario: A dropped first child
- **WHEN** a table's first child is deeper than the depth limit and its second child survives
- **THEN** both readers write an object with the key `"2"`, not an error

#### Scenario: One key text twice
- **WHEN** a table has `[1]="a"` and `["1"]="b"`
- **THEN** both readers write `{"1":"b"}`

#### Scenario: Backslash before CR-LF
- **WHEN** a string has a backslash, then CR-LF
- **THEN** both readers read one newline

#### Scenario: Bytecode
- **WHEN** a saved-variables file holds a bytecode chunk
- **THEN** `tools/sv2json.lua` and `tools/replay_sv.lua` fail with "wrong mode" and read nothing

### Requirement: A run records the version of the addon under test
When a run starts, it SHALL carry `targetVersion`, the TOC `Version` of the plan's addon, read through a guarded adapter call. The key SHALL be omitted when the addon has no version or the client cannot say, and SHALL NOT be the text "unknown". `Run.FORMAT_REV` SHALL be 3 or higher, the schema and `docs/results-format.md` SHALL list the key, and a reader SHALL treat its absence as unknown.

#### Scenario: A version the game knows
- **WHEN** a run starts for a plan whose addon has a TOC version
- **THEN** the run holds that version as `targetVersion`

#### Scenario: A version the game cannot give
- **WHEN** the client has no metadata call, the call fails, or the version is empty
- **THEN** the run has no `targetVersion` key

### Requirement: A repeated tail gives an inexact boundary
When the saved tail of an attempt appears more than once in a log and not at the saved position, the boundary SHALL be the last match and SHALL NOT be exact. A check that a line is present SHALL be judged on the new lines. An absence or count check SHALL be unverified.

#### Scenario: Repeated run
- **WHEN** a full ring log holds the saved tail twice
- **THEN** the new lines after the last match are used and an absence check does not pass

### Requirement: Undo and stale macro presses leave evidence
Undo SHALL log `undo <step id>: reopened`. A stale macro press SHALL add one to `macroStale` on the step record the card showed, and the report and diff SHALL show the count.

#### Scenario: Undo
- **WHEN** the player undoes a step
- **THEN** the debug log has `undo <step id>: reopened`

#### Scenario: Stale press
- **WHEN** the CT macro runs while the card shows another step
- **THEN** that step record has `macroStale` raised by one

### Requirement: A run-scoped check reads the lines since the run started
When a run starts, the runner SHALL save the position of each log source that a `run`-scoped assertion of the plan names, in the same shape as an attempt's positions. A `run`-scoped assertion SHALL read the lines after that position, across `/reload`, with the same rules for an inexact boundary and a rolled log as an attempt-scoped one. A run without a saved position for the source SHALL leave the assertion unverified. Adding the positions SHALL raise `Run.FORMAT_REV`.

#### Scenario: Error in an earlier step
- **WHEN** a Lua error happens during step 3 and the last step checks with `scope: run` that no error was recorded
- **THEN** the last step fails and names the error

#### Scenario: Error from an earlier run
- **WHEN** the saved error list holds an error from a run that ended yesterday and the new run raises none
- **THEN** the `run`-scoped check passes

#### Scenario: Reload during the run
- **WHEN** the player reloads between step 2 and the last step
- **THEN** the `run`-scoped check still reads from the position saved when the run started

#### Scenario: Run saved before the change
- **WHEN** a run without start positions reaches a `run`-scoped check
- **THEN** the check is unverified with the reason that the run has no start position

### Requirement: Run positions and run-scoped detail stay readable by older tools
A run-scoped check that does not pass SHALL save `since: "run"` and no `scope`, because `scope` is a closed list older readers check. The run's positions SHALL stay in the saved variables only: the export and a finished run leave them out.

#### Scenario: Failed run-scoped check
- **WHEN** a run-scoped absence check fails
- **THEN** its outcome holds `since: "run"` and no `scope`

#### Scenario: Export
- **WHEN** the player exports an open run with start positions
- **THEN** the results string holds no `snapshots` on the run

### Requirement: Action ticks are saved on the attempt
When a step lists its actions, the runner SHALL save on the open attempt which actions the player ticked and when, as `ticks`, keyed by action position. Ticks SHALL survive `/reload`, SHALL stay with the attempt when it gets its verdict, and SHALL NOT change the verdict or the evidence. A new attempt SHALL start with no ticks. `ct report` and `ct show` SHALL show the actions left unticked on a failed, partial or unverified attempt.

#### Scenario: Fail with an action unticked
- **WHEN** the player ticks two of three actions and presses Fail
- **THEN** the attempt records fail, its ticks name the two actions, and the report lists the third as not ticked

#### Scenario: Reload keeps ticks
- **WHEN** the player ticks one action and reloads
- **THEN** the same attempt opens with that action ticked

### Requirement: An async step is judged when the run starts
When a run starts or a step is rerun, the runner SHALL judge each applicable `async` step's required assertions once against the logs as they stand then, with the whole retained log as the window, before any step opens. If all pass, it SHALL record an attempt with verdict pass, claim `auto` and `at: "start"`. Otherwise it SHALL record nothing and the step behaves as an auto step when its turn comes. Judging SHALL open no attempt for the current step, call no entry and start no timer.

#### Scenario: Version reported at login
- **WHEN** the addon reported its `version` fact before the run started
- **THEN** the async version step is passed at start and the card shows the next step

#### Scenario: Evidence not there yet
- **WHEN** an async step's line has not been written at run start
- **THEN** the step stays pending and settles as an auto step on its turn

### Requirement: A requirement can make a step inapplicable
When a step opens, the runner SHALL check its requirements. If a requirement with `unmet: inapplicable` does not hold, the step SHALL be recorded inapplicable with the requirement's text as the reason, the card SHALL move on, and progress SHALL not count it. Unknown class or profession data (no class, no skill lines yet, a collapsed skill header) SHALL leave the step applicable.

#### Scenario: Hunter runs a Mage step
- **WHEN** a Hunter reaches a step that requires `class: [MAGE]` with `unmet: inapplicable`
- **THEN** the step is inapplicable with the requirement's text, and the auto timer never starts

### Requirement: A step that does not apply stays in the run
A step recorded inapplicable by a requirement SHALL keep its place in the run when categories are added or removed. A rerun of its category SHALL check it again, and a step that gets a result SHALL keep no reason.

#### Scenario: Category added
- **WHEN** the tester adds a category after a step was marked inapplicable
- **THEN** the step is still in the run and a rerun of its category reopens it

### Requirement: Async steps keep their whole-log window
A category added during the run SHALL have its async steps judged as at run start. A later attempt of an async step, after Undo or Redo, SHALL read the whole retained log too. A pass at start SHALL NOT hide the plan's preamble or a section's intro.

#### Scenario: Undo of a pass at start
- **WHEN** the tester undoes an async step that passed at start
- **THEN** its next attempt reads the whole log and can pass again

#### Scenario: Preamble after a pass at start
- **WHEN** the only result so far is an async pass at start
- **THEN** the first step the card shows still shows the plan's preamble

### Requirement: Patterns run with a step budget
`Evidence` SHALL run a plan pattern (a log `pattern`, a sequence item `pattern` or a `matches` value) on the whole line, in one of three ways that all give the answer of `string.find`: a plain search for a pattern with no special character; `string.find` itself for a pattern with at most one `*`, `+` or `-` (a leading `.*` or `.-` not counted, and dropped by trying only the first position), at most three `?` and no back reference, on a line of at most 2000 characters, when its estimated work is at most 4,000,000; and otherwise `Pattern.Match`, a plain-Lua port of the Lua 5.1 matcher that counts its steps (an item call, a character test, a set item read) and gives up at `Pattern.BUDGET` (40000 steps, 2 to 7 ms). A pattern that `Plan.PatternProblem` refuses SHALL NOT be run: the result is `unverified` with the reason and "it was not run", for presence, absence and count checks alike.

A line over the budget counts as unchecked: neither a match nor a miss. A check that needs that line (an absence, a count with an upper bound, a positive match with no other matching line, a sequence, a fact or state `matches`) SHALL be `unverified` with "a log line took too long to check with this pattern", never pass and never fail. A match on another line still passes, and more real matches than a count allows still fail. For a fact, `which: any` passes when one value matched, and `which: all` fails when one value broke the operator, whatever another value did.

One card refresh (`Evidence.Preview`) SHALL spend at most `Pattern.PASS_ALLOWANCE` (150000 steps, about 11 to 18 ms) on lines whose answer is not kept. A native call is charged its estimated work divided by 100, plus 4 and a sixteenth of the line length. When it is spent, a line not seen before is pending: not run, not kept, and the check is `unverified` with "still checking the log (the card tries again)"; the next refresh goes on. Judging that records a result (`Evidence.Check`, used by a verdict, an automatic pass and a timeout) SHALL have no allowance, so a saved result is never unverified for "still checking the log"; the budget for one line still applies. The answer for a pattern and a line, also "could not be checked", SHALL be kept in two generations of 20000 pairs; a hit in the older one moves to the newer one, and at the start of a refresh a full newer generation replaces the older one.

#### Scenario: A stored plan with an unreadable pattern
- **WHEN** a stored plan has `pattern: "(unclosed"` with `absent: true`
- **THEN** the check is unverified, never pass, and the matcher never sees the pattern

#### Scenario: A forbidden line past character 1000
- **WHEN** a line is 1100 characters and ends with " ERROR boom", and a check says `pattern: "ERROR"`, `absent: true`
- **THEN** the check fails, as it did before

#### Scenario: An adversarial line
- **WHEN** `a.-a.-a.-a.-Z` or two sets of 70 characters followed by `x` is checked against a line of `a`
- **THEN** the line is not matched, the check is unverified, and the work is bounded

#### Scenario: Ordinary long lines
- **WHEN** a pattern such as `.*failed`, `.*%d+`, `(%S+)%s+(.+)` or `%w+%s*=%s*%d+` is checked against ordinary log text of 150 to 2000 characters
- **THEN** it finds what `string.find` finds and is never left unchecked

#### Scenario: A long log
- **WHEN** a check reads more lines than one refresh may spend its allowance on
- **THEN** the first refresh shows it unverified with "still checking the log", a later refresh settles with the right verdict, and a refresh after that runs nothing

#### Scenario: A recorded result
- **WHEN** the player presses Pass on a step whose session-scope check reads 2001 lines with a pattern that needs the port
- **THEN** the saved attempt holds the real verdict and no outcome says "still checking the log"

### Requirement: Blocked actions are recorded while a run is open
While a run is open the addon SHALL record each `ADDON_ACTION_BLOCKED`, `ADDON_ACTION_FORBIDDEN`, `MACRO_ACTION_BLOCKED` and `MACRO_ACTION_FORBIDDEN` event as one line `<time>.<counter> [<addon>] <EVENT> <function>` in `global.blocked`, from its own event listener, keeping at most 50 lines and 10 a second. A plan SHALL be able to read the list as a quiet `strings` source.

#### Scenario: A blocked action during a run
- **WHEN** the game fires `ADDON_ACTION_BLOCKED` with `KeepThat` and `CastSpellByName()` while a run is open
- **THEN** `global.blocked` gains a line with `[KeepThat] ADDON_ACTION_BLOCKED CastSpellByName()`

#### Scenario: No run open
- **WHEN** the event fires with no run open
- **THEN** nothing is recorded

### Requirement: The error list does not depend on BugGrabber
The addon SHALL NOT record BugGrabber's copy of a blocked or forbidden action in `global.errors`, so a check of the error list gives the same result with and without BugGrabber.

#### Scenario: BugGrabber holds a blocked action
- **WHEN** BugGrabber's list gains `[ADDON_ACTION_BLOCKED] AddOn 'KeepThat' tried to call ...` and a Lua error
- **THEN** `global.errors` gains the Lua error only

### Requirement: A timed log finds where the step opened
For a log of `{ t, msg }` entries in which every entry has a number `t`, a saved log position SHALL keep the times of its tail lines. A tail line SHALL match only a line with the same text and time. When the saved tail spans more than one time and it is found at one place, that place SHALL be exact, also when the log is full and its lines repeat. When it is found at more than one place, the place SHALL NOT be exact. A position without times, a tail at a single time, and a log without times SHALL use the rules without times.

#### Scenario: Repeated block in a full log
- **WHEN** a full 300-line log of timed entries repeats the same block, the step opened after one copy, and nothing it must not log arrived
- **THEN** the absence check passes

#### Scenario: Position saved by an older CheckThat
- **WHEN** a position has no times and its tail appears more than once
- **THEN** the absence check stays unverified

#### Scenario: Clock ran back
- **WHEN** the saved lines appear twice with the same times
- **THEN** the place is not exact

### Requirement: The export window names what identifies the tester
The window that shows a results string SHALL say that the results include the character and realm name. The debug report window SHALL show only the copy hint.

#### Scenario: Export results
- **WHEN** the player exports a run
- **THEN** the line under the string says "The results include your character and realm name." before the copy hint

### Requirement: Plan command checks are explained in the log
At run start CheckThat SHALL log, for each plan command it checks with the game, which `SLASH_` global it found and who owns it, or why it found no owner.

#### Scenario: A command the addon registered
- **WHEN** CTProbe registered `/ctp` and a run of its plan starts
- **THEN** the log has `plan command /ctp: SLASH_CTPROBE1 by CTProbe`

### Requirement: Passive client error observation
When the client provides the error frame display method and secure hooks, CheckThat SHALL observe errors without replacing the global handler.
#### Scenario: Resume and reopen
- **WHEN** a run resumes and another starts
- **THEN** the same observer records one line per error during runs and ignores warnings, locals and idle calls
#### Scenario: Observer unavailable
- **WHEN** registration fails or the observed handler changes
- **THEN** silence cannot establish a clean result without another error source
#### Scenario: Interrupted capture during a filtered check
- **WHEN** repeated background checks sample the same loss of coverage
- **THEN** the step keeps one notice and a filter excluding that notice cannot establish absence during the interruption

### Requirement: Background checks during play
CheckThat SHALL continue watching armed checks while a manual card is hidden and the game UI is visible.
#### Scenario: Hidden card
- **WHEN** evidence arrives after the player hides a manual card
- **THEN** the armed background check passes without moving focus or reopening the card
#### Scenario: Later selection
- **WHEN** the player adds a category with background checks
- **THEN** its checks start watching from selection
#### Scenario: Restored row
- **WHEN** the RowCheck run reloads
- **THEN** a background check observes saved selection and a fresh position is measured when the visual step opens

### Requirement: Observe background prerequisites during play
The runner SHALL retry pending background prerequisites while the card is hidden and the game UI is visible. Undo of a background result SHALL preserve foreground focus.

#### Scenario: Late dependency
- **WHEN** a selected background step first becomes eligible after the run starts
- **THEN** the attempt begins at that poll and run-scoped evidence retains its original boundary

#### Scenario: Blocked absence
- **WHEN** a background absence check stays blocked until the run ends
- **THEN** it ends unverified without an attempt

#### Scenario: Character restriction
- **WHEN** a background check has an unmet character exclusion
- **THEN** it becomes inapplicable without moving the foreground step

#### Scenario: Background undo
- **WHEN** the player undoes an automatic background result
- **THEN** the watcher starts a new eligible attempt and keeps the manual card current

### Requirement: Attribute verdicts across client updates
A completed attempt SHALL keep its opening build and record an optional finishedBuild when the client build at the verdict differs. Drift and numeric fact extraction SHALL require both recorded endpoints to match the reference build.

#### Scenario: Open step crosses a patch
- **WHEN** a verdict is recorded on a different client build from the attempt start
- **THEN** reports show both builds and neither build alone receives verification credit

#### Scenario: Completed steps before a patch
- **WHEN** the player ends the run after a client update
- **THEN** all previously completed attempts keep their original build evidence

#### Scenario: Legacy attempt
- **WHEN** the finish build is absent
- **THEN** readers keep the existing attempt build comparison with the run build as fallback
