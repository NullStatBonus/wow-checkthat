## ADDED Requirements

### Requirement: Observe both research paths
The event probe SHALL observe map opening, survey outcomes and research closure on each build.

#### Scenario: Client-specific research closure
- **WHEN** the probe closes research
- **THEN** it changes the explicit open state on Era and calls CloseResearch on Forever
