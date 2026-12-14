## ADDED Requirements
### Requirement: Client-specific honor and context
Level 9 SHALL expose inspect honor records separately from personal honor and answer achievement readiness, zone and local time from fixtures.

#### Scenario: Inspect another character
- **WHEN** an addon reads an inspect record
- **THEN** Era returns twelve fields and Forever returns nine including the next honor threshold

#### Scenario: Advance local time
- **WHEN** the simulated clock advances one minute
- **THEN** the local time query follows the simulated date
