## ADDED Requirements

### Requirement: Observe loot history changes
The event probe SHALL exercise level 9 loot history transitions through fixture updates and record addon callbacks.

#### Scenario: Resolve an Era player roll
- **WHEN** an existing player's roll changes and the history row completes
- **THEN** the listener receives the history and player indices and a completion notification

#### Scenario: Update and clear a Forever encounter
- **WHEN** the test changes one drop in an existing encounter and then clears history
- **THEN** the listener receives the encounter ID and drop key followed by a clear notification
