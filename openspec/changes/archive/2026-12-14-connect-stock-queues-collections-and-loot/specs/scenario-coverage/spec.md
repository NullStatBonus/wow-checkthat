## ADDED Requirements

### Requirement: Observe group lock and reward changes
The observer SHALL distinguish deferred lock replies, world loot updates, faction unlocks and renown level changes.

#### Scenario: Reputation rows change order
- **WHEN** a Forever fixture reorders major factions without changing their state
- **THEN** the observer receives no unlock or renown level change
