## ADDED Requirements

### Requirement: Drive input and state callbacks
Level 9 SHALL expose changed state to global mouse, control effect, overlay, restriction, summon, skill, loot and marker handlers.

#### Scenario: Mouse handler fails
- **WHEN** a simulated mouse down handler throws
- **THEN** the temporary held button is cleared

#### Scenario: Control effect reindex
- **WHEN** a preceding effect disappears
- **THEN** the surviving effect does not trigger an addition

#### Scenario: Skill abandonment
- **WHEN** a player abandons an eligible skill using the client identifier
- **THEN** the skill and matching profession update before notification
