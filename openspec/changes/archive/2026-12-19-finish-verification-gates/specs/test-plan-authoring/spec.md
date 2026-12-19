## MODIFIED Requirements

### Requirement: Author handoff verifies instrumented behavior

The skills and CI SHALL require a repeatable per-client check of the compiled import, underlying behavior and remaining player observations before handing off new or revised plans. Foundation plans SHALL exercise instrumented addon capabilities in stateful tests with negative controls. The check SHALL preserve existing verification standards.

#### Scenario: Rehearsal hides an addon fault
- **WHEN** replay injects matching evidence but the addon emits a wrong fact
- **THEN** the check blocks handoff and identifies the affected card

#### Scenario: Invalid or incomplete proof
- **WHEN** the import is stale, a required check is missing, or a client was skipped
- **THEN** no ready verdict is issued

#### Scenario: Real player observation
- **WHEN** a step also needs a visual judgment
- **THEN** the report distinguishes the exercised behavior from what remains to see

#### Scenario: Diagnostic context for a player verdict
- **WHEN** a player check has only diagnostic assertions and no automatic verdict or addon entry
- **THEN** review SHALL keep the diagnostics in replay and the player import, require a live observation and grant no offline credit for the judgment
- **AND** a supplied scenario mapping still has to pass, while every required assertion still needs an instrumented scenario
