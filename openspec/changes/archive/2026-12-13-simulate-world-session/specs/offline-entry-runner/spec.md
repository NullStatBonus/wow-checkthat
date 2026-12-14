## ADDED Requirements

### Requirement: Level 9 world and session state

The level 9 runner SHALL distinguish login from world entry and expose session duration in virtual seconds.

#### Scenario: A player travels

- **WHEN** a group logs in, enters the world, leaves and enters again
- **THEN** IsPlayerInWorld is false at login and departure and true during both entry handlers

#### Scenario: Elapsed time survives reload

- **WHEN** the UI reloads after three virtual seconds
- **THEN** GetSessionTime returns three during the new load and continues advancing
- **AND** the next independent group starts at zero
