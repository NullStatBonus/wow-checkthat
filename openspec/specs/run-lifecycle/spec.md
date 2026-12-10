# run-lifecycle Specification

## Purpose
Let an addon learn when a run of its plan starts or stops being the open run, and read which run is open, so it can set up and restore its own test state.

## Requirements

### Requirement: Register for run events
CheckThat SHALL expose `CheckThat.OnRun(addonName, fn)`. It SHALL return true when it stores `fn` and false otherwise. It SHALL refuse an invalid addon name and a value that is not a function. It SHALL never raise an error to its caller. A second registration for the same addon SHALL replace the first. `CheckThat.API_VERSION` SHALL be 3.

#### Scenario: Valid registration
- **WHEN** an addon calls `CheckThat.OnRun("KeepThat", fn)`
- **THEN** the call returns true

#### Scenario: Bad arguments
- **WHEN** the name is invalid or `fn` is not a function
- **THEN** the call returns false and raises no error

### Requirement: End event
CheckThat SHALL call `fn("end", info)` once each time the open run of the current character stops being the open run, when the run's plan names the registered addon. The `info` table SHALL hold `plan` (the plan name), `digest` (the plan digest), `runId` and `reason`. The reason SHALL be `ended` when the tester ends the run or clears the plan, `replaced` when another run takes its place, and `deleted` when the run is deleted while open. CheckThat SHALL NOT call `end` for a run that was already ended or was not the open run. A `/reload` SHALL NOT fire `end`.

#### Scenario: Tester ends the run
- **WHEN** the tester ends the open run of a KeepThat plan
- **THEN** the KeepThat callback receives `"end"` with reason `ended`

#### Scenario: Another run replaces it
- **WHEN** the tester starts or opens a different unfinished run
- **THEN** the callback of the first run's addon receives `"end"` with reason `replaced`

#### Scenario: Deleted while open
- **WHEN** the tester deletes the open run
- **THEN** the callback receives `"end"` with reason `deleted`

#### Scenario: Reload
- **WHEN** the game reloads with a run open
- **THEN** no `end` call is made

### Requirement: Start event
CheckThat SHALL call `fn("start", info)` when a run of a plan that names the registered addon becomes the open run of the current character: a new start, or a resume of an unfinished run. When an addon registers while such a run is already open, CheckThat SHALL call `start` for it once at registration. `start` MAY fire again for the same run after a reload. The callback of a replaced run SHALL receive `end` before the new run's `start`.

#### Scenario: New run
- **WHEN** the tester starts a plan for KeepThat
- **THEN** the KeepThat callback receives `"start"` with the plan name and digest

#### Scenario: Late registration
- **WHEN** a KeepThat run is open and KeepThat registers after login
- **THEN** the callback receives `"start"` once, at registration

#### Scenario: Other addon
- **WHEN** a run's plan names another addon
- **THEN** the callback is not called

### Requirement: Safe delivery
CheckThat SHALL call the callback with `pcall`, after it has saved the run state. A raised error SHALL be written to the debug log, and to the error list while a run is open, and SHALL NOT change the run or stop the other callbacks. CheckThat SHALL pass `info` as a copy that the addon can change without effect.

#### Scenario: Callback throws on end
- **WHEN** the callback raises an error on `end`
- **THEN** the run is still ended and the error is in the debug log

#### Scenario: Callback throws on start
- **WHEN** the callback raises an error on `start`
- **THEN** the run stays open and the error is in the error list

### Requirement: Read the open run
CheckThat SHALL expose `CheckThat.ActiveRun(addonName)`. It SHALL return the plan name of the current character's open run when that run's plan names the addon, and nil otherwise. It SHALL never raise an error.

#### Scenario: No run open
- **WHEN** no run is open for the addon
- **THEN** the call returns nil

### Requirement: A reload marks the character's open run
After a reload the runner SHALL mark the open attempt of the character's open run as reloaded and SHALL print the resume lines for that run. It SHALL NOT mark or report a run that is only shown on the card, such as an ended run opened from Past runs.

#### Scenario: Past run on the card
- **WHEN** the card shows an ended run while another run has an open attempt, and the player reloads
- **THEN** the open run's attempt is marked as reloaded, chat names the open run, and the ended run is not reported as resumed

#### Scenario: No open run
- **WHEN** the character has no open run after a reload
- **THEN** no resume line is printed and no attempt is marked

<<<<<<< HEAD

### Requirement: Pruned runs are named in chat
When starting a run deletes runs beyond Runs to keep, CheckThat SHALL say in chat which runs it deleted, whether or not they were exported.

#### Scenario: Over the limit
- **WHEN** a sixth run starts with Runs to keep at 5
- **THEN** chat says "Deleted the oldest run (<plan>) to keep 5."
=======

### Requirement: An unknown client is not guessed
CheckThat SHALL name the client `classic-era` for an interface number from 11000 to 11999 and `forever-camelot` from 16000 to 16999, and SHALL leave it unknown otherwise. With an unknown client only the steps without `clients` SHALL run.

#### Scenario: Another client
- **WHEN** the interface number is 20505
- **THEN** the client is unknown and a step tagged `classic-era` does not run

### Requirement: Open lists in the run record
Readers of a run SHALL accept a value they do not know in `by`, `evidence` and `at` on an attempt and in `kind`, `scope` and `since` on an outcome. A new value in `verdict` or `result` SHALL need a new major.

#### Scenario: A newer evidence kind
- **WHEN** a run has an outcome with `kind: sound`
- **THEN** `ct.py report` reads it and shows the value
>>>>>>> main

### Requirement: Background steps arm at start and settle on any tick
`Run.New` and `Run.JudgeAtStart` SHALL arm all `background: true` steps at run start. On each `AutoSettle` tick, the runner SHALL judge every open background step in any order without moving the current foreground step. At run end, any still-open background step SHALL finalize (`pass` if its run-scoped absence check holds, else `unverified`).

#### Scenario: Background step settles mid-run
- **WHEN** a background step's log line appears while the tester is on a different foreground step
- **THEN** the background step records `pass` and the foreground step stays active

#### Scenario: Unmet background step at run end
- **WHEN** the run ends while a background step's positive log line never appeared
- **THEN** the background step records `unverified`

### Requirement: Screenshot steps log deterministic attempt markers
When a step with `screenshot: true` opens or records a result, CheckThat SHALL write a deterministic `[ct] screenshot-marker <stepId> <attempt>` line to its debug log so `ct collect` can correlate screenshots.

#### Scenario: Screenshot step opens
- **WHEN** a step with `screenshot: true` opens attempt 1
- **THEN** the debug log records `[ct] screenshot-marker <stepId> 1`

### Requirement: SelfCheck evaluates assertions through Evidence
`App.SelfCheck` SHALL evaluate checks through `Evidence.Evaluate` so it supports the full assertion set and records structured evidence outcomes.

#### Scenario: SelfCheck evaluates fact assertion
- **WHEN** `App.SelfCheck` runs a registered fact or probe check
- **THEN** it evaluates it with `Evidence.Evaluate` and returns structured outcomes
