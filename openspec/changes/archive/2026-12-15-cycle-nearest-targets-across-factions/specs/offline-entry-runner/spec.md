## ADDED Requirements

### Requirement: Cycle eligible targets across factions
Level 9 SHALL use the existing nearest-unit order without a hostility filter for TargetNearest on both clients.

#### Scenario: Reverse from the nearest target
- **WHEN** the first eligible unit is selected and TargetNearest(true) runs
- **THEN** the last eligible unit becomes the target
