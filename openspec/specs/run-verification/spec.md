# run-verification Specification

## Purpose
Help addon authors review saved runs against plan requirements, distinguish evidence gaps from failures and compare results across attempts.

## Requirements

### Requirement: Verify skill reads full results first
The `ct-verify` skill SHALL read saved run data collected with `tools/ct.py collect`, or an `/ct export` string read with `import-results`, as the full result of a run. It SHALL treat a pasted `/ct log` report as partial evidence and SHALL name the steps it cannot judge from it. It SHALL cite run ID, revision, step, attempt and assertion index.

#### Scenario: Pasted report only
- **WHEN** the author gives only a pasted `/ct log` report
- **THEN** the skill reports the steps it can judge and lists the steps it cannot

### Requirement: Verify skill reports verdict and evidence separately
For each step the skill SHALL report the effective verdict, the claimed verdict, who set it and the recorded evidence apart. It SHALL mark a step contradicted only when a hand pass or partial meets a required assertion that recorded fail. A diagnostic assertion SHALL NOT contradict. A hand pass with a required log line missing SHALL read unverified. It SHALL quote a log line only when the data holds it.

#### Scenario: Hand pass, forbidden line present
- **WHEN** a player passed a step whose forbidden line appeared
- **THEN** the report marks the step contradicted and cites the line

#### Scenario: Hand pass, line missing
- **WHEN** a player passed a step whose required log line is absent
- **THEN** the report marks the step unverified

### Requirement: Verify skill binds runs to their plans
The skill SHALL obtain each role's plan from its compiled plan file or from the copied plan store and SHALL check the run's plan digest against it. If it cannot establish the exact plan it SHALL say so before it reads any assertion or reviewer text. It SHALL resolve each reviewer reference as a role file and a step ID, and SHALL use the latest revision of each run ID.

#### Scenario: Exact plan unknown
- **WHEN** a run was exported and its plan copy is not available
- **THEN** the skill says it cannot establish the plan and does not read assertion indices

### Requirement: Verify skill pairs partner runs
The skill SHALL require the partner runs to come from distinct characters. When more than one eligible assignment of runs to roles remains it SHALL list them and ask the author for run IDs. A unique assignment SHALL proceed without a question. A role with no collected run SHALL read unverified, never pass. It SHALL support any number of roles.

#### Scenario: Two runs for one role
- **WHEN** two runs of the same plan exist for one role
- **THEN** the skill lists both and asks which to use

#### Scenario: Unique assignment
- **WHEN** each role has exactly one eligible run
- **THEN** the skill pairs them without asking

#### Scenario: Partner run missing
- **WHEN** one role's run is collected and the other's is not
- **THEN** the cross-character check reads unverified and names the missing role

### Requirement: Verify skill only reports
The skill SHALL NOT edit a plan, SHALL NOT run the game and SHALL NOT put raw saved variables in Git. It SHALL write collected evidence outside the installed skill.

#### Scenario: Plan needs a new assertion
- **WHEN** the report suggests an assertion
- **THEN** the skill leaves the plan unchanged

### Requirement: Installed bundle can decode saved variables
The installed bundle SHALL hold every file that `collect` needs, and `collect` SHALL report a decode failure when it extracts no runs from a file that held a run.

#### Scenario: Collect from a sibling directory
- **WHEN** `collect` runs from a sibling directory on a saved variables file with one run
- **THEN** it extracts that run's revision and steps

### Requirement: Runs and reports carry categories
A run SHALL record its categories in plan order, the category of each step and the picked set. A run saved without them SHALL read as every category picked. The report SHALL show a line per category with its state and counts, and SHALL list deselected steps apart from skipped and unverified ones. The results string SHALL stay version 1.

#### Scenario: Report rollup
- **WHEN** a run has one failed category and one green category
- **THEN** the report shows the first as red with its failed steps and the second as green

#### Scenario: Old run
- **WHEN** a run saved before categories is opened
- **THEN** it reads as one pick of every section, with no errors

#### Scenario: Deselected is not unverified
- **WHEN** a category was not picked
- **THEN** its steps appear as deselected and do not count toward unverified evidence

### Requirement: Diff two finished runs
`ct.py diff <A> <B>` SHALL judge both runs as `report` does and label each step `regressed`, `fixed`, `newly-unverified`, `still-failing`, `not-comparable`, `added` or `removed`. Its header SHALL show client, build, character, plan digest and writer version of each run, and "plan changed" when the digests differ. `--strict` SHALL exit 1 when a step regressed, and the command SHALL exit 2 for an unknown run, a run left out or an unfinished run (without `--include-open`).

#### Scenario: No comparable verdict
- **WHEN** a step is pending, skipped, deselected, inapplicable to the client or reopened in either run
- **THEN** the comparison SHALL mark it `not-comparable`

#### Scenario: Pass to fail
- **WHEN** a step passed in A and failed in B
- **THEN** it is `regressed`, and `--strict` exits 1

#### Scenario: Contradicted pass
- **WHEN** B records pass but a required check failed
- **THEN** B counts the step as fail

#### Scenario: Plan edited
- **WHEN** the plan digests differ
- **THEN** the header says "plan changed" and steps only one run has are `added` or `removed`

#### Scenario: Unknown run
- **WHEN** a run name matches no run
- **THEN** the command exits 2

### Requirement: Never guess across a plan edit
When two runs have different plan digests, a step SHALL be compared only when both stored plans name it and its fingerprints match. A changed step, or a plan missing from the collected saved variables, SHALL give `not-comparable`. A missing plan SHALL print a warning.

#### Scenario: Step edited
- **WHEN** the step differs in the two stored plans
- **THEN** it is `not-comparable`

#### Scenario: Plan not collected
- **WHEN** a digest has no stored plan
- **THEN** a warning names the digest and no step is guessed comparable

### Requirement: Trend over many runs
`ct.py trend` SHALL print, for each addon and plan title, one row for each step and one column for each finished run, oldest first, and SHALL mark a step flaky when comparable runs both passed and failed or went unverified. `--addon`, `--title`, `--by`, `--last` and `--include-open` SHALL narrow or extend the runs. A run in a newer format SHALL be left out and listed in a warning.

#### Scenario: Flaky step
- **WHEN** a step passed, failed and passed in three runs
- **THEN** it is marked flaky

#### Scenario: Open run
- **WHEN** a run has not ended
- **THEN** it is left out unless `--include-open` is given

### Requirement: Compare runs by the version of the addon under test
`ct.py diff` SHALL show the `targetVersion` of each run in its header, and "?" for a run that has none. `ct.py trend --by target` SHALL name each column by it. `--by version` SHALL keep naming the CheckThat version.

#### Scenario: Header
- **WHEN** a run with `targetVersion` is diffed against one without
- **THEN** the header shows the version for the first and "?" for the second

#### Scenario: Trend by target
- **WHEN** `trend --by target` reads runs of two addon versions
- **THEN** each column is labelled with its run's `targetVersion`

### Requirement: Report warns about the build a run used
`ct.py report` SHALL warn, with `--expect-version` and `--plan`, about a run whose tested addon version differs from the expected one, whose CheckThat writer version differs from the tools' version, or whose plan digest differs from the plan file's. A run with no record of a field SHALL draw no warning for it.

#### Scenario: Plan edited since the run
- **WHEN** the plan file compiles to another digest than the run's
- **THEN** the report warns that edits since the run are untested

### Requirement: Saved variables before more steps
`ct-verify` SHALL collect and read saved variables before it asks the author for more in-game steps.

#### Scenario: Author has not collected yet
- **WHEN** the author asks what to test next and no evidence is collected
- **THEN** the skill collects and reads the saved variables first

### Requirement: Report's expected version defaults to the addon's TOC
`ct.py report` SHALL accept `--addon-src <folder>`. When `--expect-version` is not given and the addon's TOC is known, from `--addon-src` or from the `offline.toc` of the `--plan` file when that file exists under the addons folder, the report SHALL use the TOC's `## Version:` as the expected version and SHALL say which TOC it came from. An explicit `--expect-version` SHALL win. Without either, the report SHALL behave as before.

#### Scenario: Run of an older build
- **WHEN** the TOC says 1.13.1, the run tested 1.13.0, and the author runs `ct report --addon-src <folder>`
- **THEN** the report prints the version source and warns that the run tested 1.13.0, not the expected 1.13.1

#### Scenario: Explicit version
- **WHEN** `--expect-version 1.13.0` and `--addon-src` are both given
- **THEN** 1.13.0 is the expected version

### Requirement: ct.py JSON names its format
Every JSON output of `tools/ct.py` (`--format json` or `--json`) and every JSON file it writes for a reader SHALL carry `"format"`, a whole number starting at `1` that rises for additive report extensions while preserving existing keys' meanings so readers can ignore unknown keys. `docs/tools-guide.md` SHALL list the stable commands. The help of a maintainer tool SHALL say that its output may change.

#### Scenario: Report as JSON
- **WHEN** a tool runs `ct.py report --format json`
- **THEN** the document has `"format": 1`

#### Scenario: Maintainer tool
- **WHEN** the author reads `ct.py --help`
- **THEN** maintainer tools such as `census` say "maintainer tool, output may change"

### Requirement: Doctor compares the installed version
`ct.py doctor` SHALL, for each client folder it reports, compare the `## Version:` of the installed CheckThat with the checkout's. It SHALL print a warning naming both versions when they differ and SHALL treat a missing install as a note. It SHALL NOT change its exit code for a mismatch.

#### Scenario: Older install
- **WHEN** the era client has CheckThat 0.16.0 installed and the checkout is 0.21.0
- **THEN** doctor prints "warning: installed CheckThat 0.16.0, checkout 0.21.0"

#### Scenario: Same version
- **WHEN** the installed version equals the checkout's
- **THEN** doctor prints no warning

### Requirement: Tools say where a check looked
`ct.py report` and `ct.py browse` SHALL label a check's source "whole log" for `scope: session` and "since the run started" for `since: run`, and SHALL mark excerpt lines only for checks whose positions count from the attempt's first new line. They SHALL show an outcome's `unchecked` count, and `ct.py report --format json` and `--format junit` SHALL keep it. Reading a run SHALL refuse an `unchecked` that is not a whole number of at least 1.

#### Scenario: Run-scoped check in the viewer
- **WHEN** `ct.py browse` shows a failed `scope: run` check whose hit is at position 1
- **THEN** its source reads "since the run started" and line 1 of the excerpt carries no marker

#### Scenario: Unchecked lines
- **WHEN** an unverified outcome has `unchecked: 2`
- **THEN** the report says "2 not checked (they took too long)" and the JSON report has `"unchecked": 2`

### Requirement: Separate foundation and live results
The skills SHALL distinguish repeatable zero-spend foundation checks from optional live observations and preserve completed results by client, plan and build.

#### Scenario: Partial live coverage
- **WHEN** ten Era foundation checks pass and a live plan has six pending checks and two skipped mail checks
- **THEN** the reviewer reports the ten passes and outstanding observations separately without requiring another foundation run or implying Forever coverage

### Requirement: Report saved verdict counts
The report SHALL preserve legacy result counts and also expose saved verdict counts, attempt builds and run identity fields when present.

#### Scenario: Missing record
- **WHEN** an ordered step has no record
- **THEN** Markdown, failed-only Markdown and JSON classify it as unverified

### Requirement: Check skill guidance independently of versions
The tools SHALL compare both skills and their Markdown and YAML examples by content and reject stale packaged guidance before simulation.

#### Scenario: Equal versions
- **WHEN** a skill guide changes without a toolkit version change
- **THEN** the comparison identifies the changed file
