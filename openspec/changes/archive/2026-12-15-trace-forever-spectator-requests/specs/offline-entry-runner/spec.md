## ADDED Requirements

### Requirement: Trace Forever spectator intent separately from target snapshots
Level 9 SHALL use explicit Forever PvP spectator state for target and quality reads. Start, change and leave requests SHALL preserve the supplied target and game mode until a new snapshot arrives.

#### Scenario: Cycle backwards
- **WHEN** an active spectator requests a change with false
- **THEN** the recorded direction is previous and the target stays unchanged

#### Scenario: Read slot zero
- **WHEN** the target has a quality of zero for slot zero
- **THEN** the quality query returns zero
