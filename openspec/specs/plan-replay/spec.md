# plan-replay Specification

## Purpose
Judge a plan's checks offline against a saved-variables fixture, so a plan edit or a log text change fails a build before a tester runs the plan.

## Requirements

### Requirement: Replay judges checks against a fixture
`ct.py replay <plan> --sv <dir>` SHALL judge each step's log and fact assertions against the decoded saved variables in the fixture, using the whole log as the window. It SHALL print JUnit and exit non-zero when a required check is contradicted.

#### Scenario: Typo in a log check
- **WHEN** a plan's `contains` text matches no line in the fixture
- **THEN** the step fails and the exit code is non-zero

#### Scenario: Corrected plan
- **WHEN** the typo is fixed
- **THEN** the step passes and the exit code is zero

#### Scenario: Forbidden line present
- **WHEN** a required `absent` check names a line the fixture holds
- **THEN** the step fails

### Requirement: Checks that need a window never pass offline
A check that needs a step window (`exactly`, `max`, `absent` on an attempt scope) or a state probe the fixture lacks SHALL report "not judged offline". It SHALL NOT count as a pass.

#### Scenario: State probe without data
- **WHEN** a step needs a state value the fixture does not hold
- **THEN** the report marks it not judged offline and the build does not count it as passed

### Requirement: Report names the fixture's age
The report SHALL print the fixture's age and the plan digest it was recorded with, and SHALL warn when the digest differs from the plan being replayed.

#### Scenario: Stale fixture
- **WHEN** the fixture was recorded for another plan digest
- **THEN** the report prints a stale-fixture warning

### Requirement: Flow replay works for any addon's plan
`ct.py replay-flow <plan>` SHALL play every step of the plan in the fake client and exit non-zero on a problem. For a log source that is not CheckThat's own, it SHALL write the lines the step's checks look for into that source, derived from literal lines, patterns and sequences. It SHALL print that the evidence is assumed, and SHALL report a check it cannot derive instead of guessing.

#### Scenario: Plan for another addon replays without hooks
- **WHEN** a plan for another addon asserts log patterns in that addon's saved variable
- **THEN** the replay settles each automatic step and prints "evidence assumed"

#### Scenario: Pattern with no sample
- **WHEN** a check's pattern has a back-reference
- **THEN** the replay warns "evidence not derived" and the step does not settle

### Requirement: Flow replay names steps whose window sits near the cap
`ct replay-flow` and `tests/replay_plan.lua` SHALL warn `fragile log window`, naming the step, the position key and the check, for each attempt- or run-scoped absence or upper-count log check whose source has a `cap` when the step's window was not exact, or was exact only because the log held fewer lines than its cap with fewer than the margin to spare. The margin SHALL be 10% of the cap or 10 lines, whichever is larger. Exit codes and unaffected plans’ output SHALL stay unchanged.

#### Scenario: Absence check near the cap
- **WHEN** a step's absence check reads a log with cap 12 that holds 9 repeated lines
- **THEN** the replay warns that the step's window is fragile, with 3 lines to spare against a margin of 10

#### Scenario: Log far below its cap
- **WHEN** the same plan's log has cap 300
- **THEN** the replay prints no fragile warning

### Requirement: Bundle runs replay and offline without a checkout
The installed skill SHALL run `validate`, `compile`, `replay-flow` and `offline` from a folder that has no CheckThat checkout beside it.

#### Scenario: Run from another folder
- **WHEN** the skill is installed and `replay-flow` and `offline` run with another folder as the working folder
- **THEN** both succeed and write nothing to that folder

### Requirement: Asserted lines are checked against the addon source
`ct.py lines <plan> --addon-src <folder>` SHALL list each asserted log line and fact key that no Lua file of the addon contains, and exit non-zero only with `--strict`.

#### Scenario: Line missing from the source
- **WHEN** a plan asserts a line the addon source lacks
- **THEN** the command names the step and the line

### Requirement: Lines built from format strings are found
`ct.py lines` SHALL count an asserted line as found when a format string in the addon source can produce it (a conversion is any text) and the source proves enough of it: at least 8 characters, and half the line, of the format string's literal text; or a line of 8+ characters with 3+ literal characters where every other character is the whole text of a `%s` or `%q` that equals a quoted string (3+ characters) in the same file.

#### Scenario: Asserted text spans placeholders
- **WHEN** the source has `("trigger %s%s%s (bags=%s free)"):format(...)` and the plan asserts `trigger go sell (bags=`
- **THEN** `ct lines` reports the line as found

#### Scenario: One placeholder takes the rest
- **WHEN** the source has `("trigger %s (boxes=%s"):format(...)` and the plan asserts `trigger go sell (bags=`
- **THEN** `ct lines` reports it as not found, because only 8 of its 22 characters come from the format string

#### Scenario: Placeholders alone
- **WHEN** the source has `("%s %s"):format(a, b)` and the plan asserts a line no other source text contains
- **THEN** `ct lines` still reports it as not found

#### Scenario: A short prefix with a quoted value
- **WHEN** a file has `Log("popup: %s", kind)` and `answer("cancel")`, and the plan asserts `popup: cancel`
- **THEN** `ct lines` reports the line as found, because all 13 of its characters are proven

#### Scenario: A value quoted elsewhere
- **WHEN** a file has `Log("popup: %s", kind)`, `"allow"` is quoted only in another file, and the plan asserts `popup: allow`
- **THEN** `ct lines` reports it as not found

#### Scenario: A value next to free placeholder text
- **WHEN** a file has `("%s %s"):format(a, b)` and `"flagged"`, and the plan asserts `popup: flagged`
- **THEN** `ct lines` reports it as not found, because `popup:` is not proven

#### Scenario: A value for a number
- **WHEN** a file has `Log("count: %d", n)` and `"cancel"`, and the plan asserts `count: cancel`
- **THEN** `ct lines` reports it as not found

### Requirement: Comments are not source
`ct.py lines` SHALL NOT count text after `--` outside a quoted string as source, on a line of its own or after code.

#### Scenario: A value in a trailing comment
- **WHEN** a file has `Log("popup: %s", kind) -- kind is "cancel"` and no other `"cancel"`, and the plan asserts `popup: cancel`
- **THEN** `ct lines` reports it as not found

### Requirement: Replay judges a plan against a collected run
`ct.py replay <plan> --run <run id>` SHALL judge the plan's log and fact checks against the saved variables collected with that run's newest stored revision, by the same rules as `--sv`. Exactly one of `--sv` and `--run` SHALL be given; `--dest` names the evidence folder and defaults to `evidence`. The command SHALL print each saved-variables copy it used.

#### Scenario: Revised plan against the failing run
- **WHEN** the author runs `ct replay plans/x.yaml --run <id>` after a run was collected
- **THEN** the checks are judged against that run's collected copies and the JUnit result is printed, with no fixture folder made by hand

#### Scenario: Unknown run
- **WHEN** no run with that id is stored under the evidence folder
- **THEN** the command exits 2 and names the run id

### Requirement: Replay picks the copies of the run's own collect
For `--run`, the CheckThat copy SHALL be the newest collected copy of `CheckThat.lua` that holds the run at its newest stored revision. The other copies SHALL come from the same client folder and account as that copy: each account-wide addon file, and each addon file of the run's own character folder, never another character's.
#### Scenario: Two characters share a log global
- **WHEN** the run's character and another character both have a collected `ClosestVendor.lua` with the same per-character global
- **THEN** only the run's character's copy is used

#### Scenario: Several collects
- **WHEN** a character's addon file was collected three times, once before, once with and once after the chosen CheckThat copy
- **THEN** the copy collected with it is used

#### Scenario: Unchanged file
- **WHEN** an account-wide addon file did not change since an earlier collect, so its only copy is older than the CheckThat copy
- **THEN** that older copy is used and no warning is printed

### Requirement: Replay uses one collect's copies
For `--run`, of the copies of one file the newest one collected no later than the CheckThat copy (with one minute of slack) SHALL be used: `collect` stores each content once, so a file that did not change keeps the copy of its first collect. When every copy of a file is later, the earliest SHALL be used and named in a warning. When no CheckThat copy holds the run at its newest stored revision, the command SHALL exit 2 and say to collect again.

#### Scenario: Run not in any copy
- **WHEN** the run's newest stored revision is 5 and no collected `CheckThat.lua` holds revision 5
- **THEN** the command exits 2 and says to collect again

### Requirement: Flow replay covers async and inapplicable steps
`ct replay-flow` and `tests/replay_plan.lua` SHALL settle an async step at run start when its fixture lines exist before the first step, and SHALL report a step with an `unmet: inapplicable` requirement as inapplicable when the hooks file marks the requirement unmet.

#### Scenario: Async version step
- **WHEN** the fixture holds the version fact before the run starts
- **THEN** the replay records the step passed at start and never shows it

### Requirement: Every literal run of a pattern is checked
For a pattern with two or more literal runs, `ct.py lines` SHALL also look for one source line that holds every run in order, a format conversion standing for the wildcards between and inside runs. A pattern whose longest run is found but whose runs are not SHALL be printed as `partly found` and SHALL stay found, so the summary and exit code do not change. With `--all-runs` it SHALL be counted as not found. A pattern with one literal run SHALL give the same result either way.

#### Scenario: Second half only in another file
- **WHEN** one file has `Log("items: vendor " .. name)`, another has `" -> flagged"`, and the plan asserts `^items: vendor .* %-> flagged$`
- **THEN** `ct lines` prints the line as `partly found` and exits 0 with `--strict`
- **AND** with `--all-runs --strict` it reports the line as not found and exits 1

#### Scenario: Runs across format placeholders
- **WHEN** a file has `("vendor learned: %s (npc %d)"):format(n, id)` and the plan asserts `^vendor learned: .- %(npc (%d+)%)`
- **THEN** `ct lines --all-runs` reports the line as found

#### Scenario: A run only inside a placeholder
- **WHEN** the only source is `("items: vendor %s"):format(x)` and the plan asserts `^items: vendor .* %-> flagged$`
- **THEN** `ct lines --all-runs` reports it as not found, because a run needs at least one character, and half of it, from the line's own text or a value quoted in the same file

#### Scenario: A tagged pattern
- **WHEN** a file has `Log("toast", ("shown %d times"):format(n))` and the plan asserts `^%[toast%] shown %d+ times$`
- **THEN** `ct lines --all-runs` reports the line as found, because the tag is quoted in that file

### Requirement: An alternation group gets a hint
For an asserted pattern that is not found and holds a `(a|b)` group, `ct.py lines` SHALL print that Lua patterns have no alternation, and SHALL NOT expand the group.

#### Scenario: A pattern with an alternation group
- **WHEN** the plan asserts `^popup: (cancel|allow)$` and no source holds `cancel|allow`
- **THEN** `ct lines` reports it as not found and says that Lua patterns have no alternation

### Requirement: Isolate a recorded numeric fact
Replay SHALL support an explicit step and fact key on a finished collected run or a one-fact fixture. Extraction SHALL use the matching final attempt and require an independently reproduced assertion failure.

#### Scenario: Failed scroll measurement
- **WHEN** the latest matching finished attempt records an offset below the allowed range
- **THEN** the selected comparison fails with one JUnit case and an optional new fixture contains only the fact and plan digest

#### Scenario: Clipped label at a valid offset
- **WHEN** a player fails the visual card and the position measurement passes
- **THEN** extraction refuses the case and writes no fixture

#### Scenario: Stale or ambiguous source
- **WHEN** client build, version or digest differs or the recorded hit is ambiguous
- **THEN** extraction refuses the case without overwriting evidence

### Requirement: Attribute failed facts to selected steps
Numeric failure extraction SHALL reject a step that conflicts with the recorded selection, category or order before generating a fixture.

#### Scenario: Excluded or duplicated step
- **WHEN** a failed numeric assertion belongs to a step omitted from or repeated in the recorded order, assigned to another category or excluded by the selection
- **THEN** extraction rejects the evidence

#### Scenario: Legacy selection metadata
- **WHEN** a matching finished failure lacks optional category, selection and order fields
- **THEN** the original fact replay checks still apply
