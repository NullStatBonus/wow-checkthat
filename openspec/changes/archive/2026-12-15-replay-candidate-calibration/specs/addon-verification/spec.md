## ADDED Requirements

### Requirement: Replay calibration on the candidate tree
Private candidate verification SHALL require successful calibration tests consuming every required sample group on both clients.

#### Scenario: One client missing
- **WHEN** the suite succeeds but never reads a required Forever measurement
- **THEN** the candidate emits no verified summary

#### Scenario: Panel layout regression
- **WHEN** the candidate diverges from the recorded W24 panel anchor after hiding
- **THEN** calibration fails before private evidence is used
