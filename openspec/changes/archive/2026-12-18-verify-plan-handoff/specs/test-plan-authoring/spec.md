## ADDED Requirements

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

### Requirement: Plans minimize avoidable player work

The author SHALL review routes per client and selected scope, retain dependencies, and group actions by character, location and window.

#### Scenario: Independent return
- **WHEN** two independent bank checks surround a merchant check
- **THEN** review flags the return until the checks share one visit or the author documents why the return is necessary

#### Scenario: Required return
- **WHEN** the merchant supplies an item for the second bank step
- **THEN** the prerequisite precedes the return and the report explains why

#### Scenario: Background completion and retry
- **WHEN** a check finishes before focus or only one check needs retry
- **THEN** the guide avoids unnecessary travel and preserves earlier applicable results
