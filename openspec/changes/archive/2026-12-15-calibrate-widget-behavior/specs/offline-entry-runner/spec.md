## ADDED Requirements

### Requirement: Calibrate Level 9 against pinned observations
Calibration SHALL compare each target with its own uniquely matched build observation and fail on missing or stale evidence.

#### Scenario: Exercise an unresolved item and deferred callbacks
- **WHEN** a calibration run replays T2, W9, W16 and M16
- **THEN** it checks item tooltip return shapes, animation callback order, popup state and load event frame counts
- **AND** it leaves exact popup geometry and elapsed real time unverified
