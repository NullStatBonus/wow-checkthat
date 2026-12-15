## ADDED Requirements

### Requirement: Profile-specific calibration
The verifier SHALL reproduce reputation row types without retaining faction identities and SHALL resolve the sampled starter class. The probe SHALL permit recovery from an incomplete startup or loot reading.

#### Scenario: Reputation content exceeds the viewport
- **WHEN** the sampled list contains more rows than fit at the initial scroll position
- **THEN** the offline frame count matches the visible range and the full list determines scroll extent

#### Scenario: Loot readings disagree
- **WHEN** an existing event sequence disagrees with the saved ready or opened snapshot
- **THEN** the next complete window replaces that observation and an incomplete window leaves it intact
