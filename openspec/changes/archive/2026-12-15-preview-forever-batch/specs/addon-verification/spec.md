## ADDED Requirements

### Requirement: Private calibration batch accounting

The Forever batch diagnostic SHALL assign every required group to exactly one of direct match, static round trip or unresolved. Only direct matches for all groups SHALL permit a successful exit.

#### Scenario: Two comparisons consume the same observation

- **WHEN** one comparison fails and another succeeds
- **THEN** the group cannot be a direct match

#### Scenario: One file contains independent comparisons

- **WHEN** one group fails and another completes successfully
- **THEN** the diagnostic preserves each group's result independently
