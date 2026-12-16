## ADDED Requirements

### Requirement: Friendly reaction direction
A new friendly U6 observation SHALL include the target-to-player reaction alongside the player-to-target reaction. Replay SHALL validate the inputs independently of the measured selection color.

#### Scenario: Different reactions
- **WHEN** a friendly target has different reactions in the two directions
- **THEN** replay applies each reaction to its corresponding destination and compares selection type and color

#### Scenario: Legacy observation
- **WHEN** a saved friendly observation lacks a reverse reaction
- **THEN** replay keeps the original player default and compares every previously recorded field
