# Spec Delta

## ADDED Requirements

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
