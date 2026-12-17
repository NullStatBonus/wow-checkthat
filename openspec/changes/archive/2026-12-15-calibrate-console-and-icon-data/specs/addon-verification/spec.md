## ADDED Requirements

### Requirement: Console, picker and sound file replay
Candidate verification SHALL require matching C1, C2, C3, C4 and P7 observations on both clients. It SHALL compare command metadata by name, picker entries in order, CVar flags and result counts, bitfield reads and sound file response shapes.

#### Scenario: Summary without a complete list
- **WHEN** a client supplies only counts and examples for its commands or icons
- **THEN** the verifier rejects that client's calibration input

#### Scenario: Listed CVar without a result
- **WHEN** a measured CVar reports zero results for its information query
- **THEN** the simulator returns zero values and the replay distinguishes that response from one nil
