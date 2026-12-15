## ADDED Requirements

### Requirement: Reload and viewport calibration evidence
The verifier SHALL require each H3 and H5 session to agree with the recorded reload contract and W6 to match the simulated viewport fields for the selected client.

#### Scenario: Earlier sessions agree but one later session differs
- **WHEN** a dependent addon reads a previous counter inconsistent with the current session
- **THEN** verification fails for that client

#### Scenario: Multiple groups fail on one build
- **WHEN** an incomplete reload sample and a divergent viewport occur together
- **THEN** the verifier names both groups on standard error without printing session keys
