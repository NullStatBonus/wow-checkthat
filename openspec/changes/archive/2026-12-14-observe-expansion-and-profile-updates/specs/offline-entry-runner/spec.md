## ADDED Requirements

### Requirement: Profile and expansion snapshot changes
Level 9 SHALL expose committed profile and expansion data during their callbacks.

#### Scenario: A profile finishes loading
- **WHEN** a profile snapshot moves from explicitly unloaded to loaded
- **THEN** listeners see the new rows once and repeated settings writes do not signal a load

#### Scenario: Expansion trial upgrade
- **WHEN** consecutive player expansion snapshots increase the account level and explicitly end the trial
- **THEN** listeners receive current and previous level pairs followed by true

### Requirement: Era inspection and pending team selection
Era SHALL scope inspected talent queries to the ready inspection and retain a matching arena team report selection locally.

#### Scenario: Inspection cleared
- **WHEN** a caller requests an inspected talent after clearing inspection
- **THEN** no player or pet talent row is returned
