## ADDED Requirements

### Requirement: Calibrate measured frame parents
Candidate verification SHALL require one complete W13 capture per census build and compare its eligible roots and named parents with the level 9 parent map.

#### Scenario: Partial scans disagree
- **WHEN** partial scans disagree about a parent
- **THEN** the complete reading takes precedence and the generator omits the disputed parent if no complete reading resolves it

#### Scenario: Missing complete scan
- **WHEN** only partial W13 scans exist for a client
- **THEN** the verifier withholds calibration credit for that client
