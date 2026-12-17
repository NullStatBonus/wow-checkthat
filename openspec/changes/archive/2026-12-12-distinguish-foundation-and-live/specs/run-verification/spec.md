## ADDED Requirements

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
