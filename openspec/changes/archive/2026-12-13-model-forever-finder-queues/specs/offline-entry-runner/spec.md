## ADDED Requirements

### Requirement: Forever dungeon and raid finder state

Level 9 on Forever SHALL track selection, active queues, selected roles, role checks and dungeon details against the shared catalog while retaining single-queue fixtures.

#### Scenario: Multiple active categories

- **WHEN** a character leaves the dungeon queue while a raid queue remains active
- **THEN** only the raid queue remains visible in queue queries

#### Scenario: Joining a locked dungeon

- **WHEN** a locked dungeon is selected for a queue
- **THEN** the simulation excludes it from active membership

#### Scenario: Distinct role checks

- **WHEN** a new role check replaces an active check and is then removed
- **THEN** the runner delivers show, update and hide events in that order

#### Scenario: Dungeon rewards and encounters

- **WHEN** a dungeon has shortage items and completed encounters
- **THEN** its shortage links use the selected item indices and completed encounters count toward progress
