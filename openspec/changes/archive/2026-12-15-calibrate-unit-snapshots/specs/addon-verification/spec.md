## ADDED Requirements

### Requirement: Player and instance snapshot calibration
Candidate verification SHALL replay U1 through U4, U11, U13 and U14 against matching builds for both clients and preserve secret markers and return counts.

#### Scenario: Missing successful health snapshot
- **WHEN** the Forever U4 capture contains only a failed secret number read
- **THEN** verification reports missing evidence

#### Scenario: Idle difficulty
- **WHEN** the Era U11 probe reads idle legacy raid difficulty
- **THEN** the replay expects one nil result
