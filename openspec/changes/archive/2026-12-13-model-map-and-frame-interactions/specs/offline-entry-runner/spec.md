## ADDED Requirements

### Requirement: Map and frame interactions use local state

Level 9 SHALL model supported group map, raid manager, dropdown and preview interactions on both clients.

#### Scenario: Cancel an effect

- **WHEN** the controller cancels a started effect
- **THEN** the scene releases its actor and removes the controller

#### Scenario: Wait for an effect behavior

- **WHEN** the actor finishes before its behavior
- **THEN** the finish callback runs and resolution waits for the behavior
