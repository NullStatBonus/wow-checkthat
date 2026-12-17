## ADDED Requirements

### Requirement: Pet action slot simulation
Level 9 SHALL resolve usable pet actions independently from player action slots and maintain a distinct pet cast and target.

#### Scenario: Mapped autocast
- **WHEN** a scenario toggles an eligible pet slot
- **THEN** both the pet slot and a regular action mapped to it reflect the same autocast state

#### Scenario: Pet target persists
- **WHEN** the pet selects a hostile focus and the player changes focus
- **THEN** the pet retains its selected unit until its order changes

#### Scenario: Pet cooldown and replacement
- **WHEN** a timed pet spell becomes available and the pet is replaced during its cast
- **THEN** the replacement has no inherited cast and player casting remains independent
