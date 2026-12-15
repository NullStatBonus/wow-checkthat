## ADDED Requirements

### Requirement: Preserve failed loads and observed frame order at Level 9
Level 9 SHALL keep missing items uncached and preserve the observed callback sequence on each target.

#### Scenario: Request information and data for an invalid item
- **WHEN** an addon queries and requests the same out-of-range unrecorded item before advancing
- **THEN** the load failure precedes the information failure and no successful refresh occurs

#### Scenario: Schedule a zero-delay timer in an update handler
- **WHEN** the newer Forever handler schedules the timer before the older frame counter runs
- **THEN** the timer observes one counter increment

#### Scenario: Show the reputation panel
- **WHEN** the panel initializes at its stock size
- **THEN** the scroll viewport height is 354 on Era and 409 on Forever
