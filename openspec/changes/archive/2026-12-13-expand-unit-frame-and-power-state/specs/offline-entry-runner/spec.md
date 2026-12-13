## ADDED Requirements

### Requirement: Level 9 unit resources and frame state
The level 9 runner SHALL distinguish primary and alternate unit power, update frame state for the affected unit and preserve the identity of a ready check initiator on each client.

#### Scenario: Alternate power changes
- **WHEN** a unit has power by type and a matching alternate power event arrives
- **THEN** its alternate frame reflects the selected power and maximum while the primary value remains independent

#### Scenario: Group member initiates a check
- **WHEN** the initiator matches the grouped player by name and realm
- **THEN** the player receives no duplicate ready prompt and unit indicators reflect the response state

#### Scenario: Unit changes
- **WHEN** an addon retargets a unit frame
- **THEN** health, mana and threat state follow the selected unit
