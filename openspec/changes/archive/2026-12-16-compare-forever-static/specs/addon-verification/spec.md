## ADDED Requirements

### Requirement: Frozen observations constrain Forever static previews

The Forever 71427 batch preview SHALL leave a group unresolved if its complete item data or overlapping talent evidence contradicts the frozen 71427 observations. Agreement alone SHALL NOT confer independent calibration credit.

#### Scenario: Self-consistent change in a measured value

- **WHEN** a valid recorded price, talent mapping, ordered node list or hash changes and the provider replays the changed input
- **THEN** the batch reports the affected group as unresolved

#### Scenario: Another class

- **WHEN** a different class supplies a distinct tree and specialization
- **THEN** the Rogue fixture does not invalidate it
