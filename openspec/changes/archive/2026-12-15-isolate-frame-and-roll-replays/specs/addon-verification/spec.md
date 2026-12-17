## ADDED Requirements

### Requirement: Build-specific frame replay and roll input
The frame parent generator SHALL require one complete current scan. An older Forever scan SHALL supply no parents to this scan. System chat calibration SHALL replay standard roll shapes with the simulated roll API and compare the full masked line.

#### Scenario: Two generations of frame evidence
- **WHEN** a complete older Forever scan accompanies a complete current scan
- **THEN** the current tree supplies parents and the archived scan causes no duplicate error

#### Scenario: Ambiguous current evidence
- **WHEN** two complete current frame scans exist
- **THEN** generation and replay both reject the ambiguity

#### Scenario: Standard system roll
- **WHEN** the recorded system line has the standard roll layout
- **THEN** replay uses a deterministic roll and verifies its punctuation and numeric fields
