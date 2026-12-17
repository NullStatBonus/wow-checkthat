## ADDED Requirements

### Requirement: Simulated battle and challenge snapshots
Level 9 SHALL distinguish repeated snapshots from new pet battle phases and match Forever challenge results to the active run.

#### Scenario: Same pet round
- **WHEN** the fixture repeats the same active pet and playback round
- **THEN** the listener receives no new opening, pet change or playback event

#### Scenario: Unrelated challenge result
- **WHEN** the completion map or supplied level differs from the prior active run
- **THEN** the listener receives no challenge completion
