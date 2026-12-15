## ADDED Requirements

### Requirement: Exercise Era queue and trait callbacks without panel activation
The observer SHALL use explicit queue state on Era and existing purchase and commit actions for trait callbacks.

#### Scenario: Disabled finder
- **WHEN** the Era observer exercises queue and proposal callbacks
- **THEN** it supplies queue state without joining a dungeon

#### Scenario: Trait commit retry
- **WHEN** a configured Era commit fails and a second draft succeeds
- **THEN** the observer records both failure and configuration update callbacks
