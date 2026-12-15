## ADDED Requirements

### Requirement: Recorded gossip option identity
I13 SHALL retain and compare integer option IDs for the first six options or all options when fewer are present.

#### Scenario: Index substituted for ID
- **WHEN** the first recorded option has ID 95408 and the simulator returns 1
- **THEN** calibration fails
