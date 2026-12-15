## ADDED Requirements

### Requirement: Explicit Era finder preferences
Level 9 SHALL support supplied checkbox and collapse maps on Era without enabling queue access.

#### Scenario: Local preferences change
- **WHEN** a test enables a known dungeon and collapses its group
- **THEN** getters refill independent output tables with the selected dungeon and matching header members while queues remain unchanged

#### Scenario: Missing preference data
- **WHEN** an Era fixture omits one of the maps
- **THEN** its matching getter and setter retain unresolved reporting
