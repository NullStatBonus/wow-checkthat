## ADDED Requirements

### Requirement: Controlling seat power snapshots
Level 9 SHALL expose configured finite vehicle aim power in the controlling seat and record scalar aim requests separately.

#### Scenario: Power request preserves the snapshot
- **WHEN** the controlling seat requests a different power
- **THEN** the recorded request contains the new value and the getter still reports the configured value
