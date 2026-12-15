## ADDED Requirements

### Requirement: Character catalog and Eclipse snapshot notifications
Level 9 SHALL deliver changed random dungeon lists on both clients and explicit Eclipse direction changes on Era.

#### Scenario: Disabled dungeon finder
- **WHEN** known random dungeon IDs change order on Era
- **THEN** LFG_UPDATE_RANDOM_INFO has no arguments and listeners read the new order while the finder stays disabled

#### Scenario: Known direction changes
- **WHEN** Era changes between distinct sun, moon or none values
- **THEN** ECLIPSE_DIRECTION_CHANGE carries the new direction exactly once
